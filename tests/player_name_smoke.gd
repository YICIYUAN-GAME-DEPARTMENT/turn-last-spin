extends SceneTree
## 昵称是显示信息；客户端场景与服务端房间成员共用约束。
const PlayerName = preload("res://scripts/core/player_name.gd")
const RoomManager = preload("res://scripts/server/room_manager.gd")
const ClientScene = preload("res://scenes/main.tscn")
const Rules = preload("res://scripts/core/game_rules.gd")

var _failed := false
var _error_for := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("TURN_NAME_FAIL: " + label)

func _run() -> void:
	_check(PlayerName.normalize("  冰霓  ") == "冰霓", "trim and Unicode")
	_check(PlayerName.normalize("x".repeat(21)).is_empty(), "length limit")
	_check(PlayerName.normalize("a\nb").is_empty(), "reject control characters")
	_check(PlayerName.normalize(123).is_empty(), "reject non-string")
	var rooms := RoomManager.new()
	root.add_child(rooms)
	rooms.room_event.connect(func(id: int, kind: String, _payload: Dictionary):
		if kind == "error":
			_error_for = id)
	rooms.handle_command(1, "create_room", {"name": "  冰霓  "})
	var room = rooms._player_rooms[1]
	var code: String = room.code
	rooms.handle_command(2, "join_room", {"code": code, "name": "冰霓"})
	_check(room.members[1]["name"] == "冰霓" and room.members[2]["name"] == "冰霓", "duplicate names allowed")
	_check(room.members[1]["id"] != room.members[2]["id"], "identity independent of name")
	rooms.handle_command(3, "join_room", {"code": code, "name": "x".repeat(21)})
	_check(_error_for == 3 and not room.members.has(3), "invalid request rejected before room mutation")
	rooms.handle_command(3, "join_room", {"code": code})
	_check(room.members[3]["name"] == "a", "legacy client fallback")
	rooms.player_disconnected(2)
	rooms.player_reconnected(2)
	_check(room.members[2]["name"] == "冰霓" and room.members[2]["online"], "resume preserves name")

	# 不写入真实用户的本地配置，只验证单机场景消费昵称。
	var scene := ClientScene.instantiate()
	root.add_child(scene)
	var game = scene.get_node("Session")
	game.nickname = "自定义玩家"
	game.start_local_test(3, 5, Rules.Mode.CLASSIC)
	_check(game.name_for(1) == "自定义玩家", "local roster uses nickname")
	_check(scene.get_node("ModeMenu/Stage/NicknameInput") is LineEdit, "native nickname control exists")
	# 核验实际轮盘席位和绘制函数消费的文字，而不只验证名册。
	var wheel = scene.get_node("MatchView/Table/Wheel")
	var own_index: int = wheel.seats.find_custom(func(seat: Dictionary) -> bool: return seat["id"] == game.local_id())
	_check(own_index >= 0, "local seat reaches wheel")
	if own_index >= 0:
		var own_seat: Dictionary = wheel.seats[own_index]
		_check(own_seat["name"] == "自定义玩家", "wheel receives real nickname")
		_check(wheel._local_rim_caption(own_seat, false) == "♦ 自定义玩家（你）  ·  HP 5", "local rim renders nickname and HP")
		_check(wheel._local_rim_caption(own_seat, true).ends_with("命中!"), "hit caption retains status")
		var long_name := "名".repeat(PlayerName.MAX_LENGTH)
		_check(wheel._local_rim_caption({"name": long_name}, false) == "♦ %s（你）" % long_name, "long name and greed caption are preserved")
	rooms.queue_free()
	scene.queue_free()
	if not _failed:
		print("TURN_PLAYER_NAME_OK")
	quit(2 if _failed else 0)

extends SceneTree
## 专服永久退出、重连窗口和规则层退场回归。
const Rules = preload("res://scripts/core/game_rules.gd")
const Economy = preload("res://scripts/core/economy.gd")
const RoomManager = preload("res://scripts/server/room_manager.gd")
const Commit = preload("res://scripts/network/action_commit.gd")

var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("TURN_EXIT_FAIL: " + label)

func _run() -> void:
	_test_room_exit()
	_test_greed_pool()
	_test_no_survivor()
	if not _failed:
		print("TURN_PERMANENT_EXIT_OK")
	quit(2 if _failed else 0)

func _test_room_exit() -> void:
	var rooms := RoomManager.new()
	root.add_child(rooms)
	rooms.handle_command(1, "create_room", {})
	var room = rooms._player_rooms[1]
	var code: String = room.code
	for id in [2, 3]:
		rooms.handle_command(id, "join_room", {"code": code})
	rooms.handle_command(1, "initial_lives", {"code": code, "lives": 5})
	for id in [1, 2, 3]:
		rooms.handle_command(id, "ready", {"code": code, "ready": true})
	rooms.handle_command(1, "start", {"code": code})
	var match_session = room.match_session
	match_session._on_timer()
	var state: Dictionary = match_session._state
	_check(state["phase"] == "choosing", "first round dealt")
	rooms.player_disconnected(2)
	_check(state["alive"].has(2) and match_session._pending_forfeits.is_empty(), "transient disconnect preserves seat")
	rooms.player_reconnected(2)
	_check(not match_session._offline.has(2), "reconnect restores seat")

	var card: Dictionary = state["hands"][2][0]
	var action := {"type": "play", "card_id": card["id"], "sign": 1}
	var nonce: String = Commit.create_nonce()
	var payload := {"match_id": match_session._match_id, "round": state["round"], "action": action,
		"nonce": nonce, "hash": Commit.compute(match_session._match_id, state["round"], 2, action, nonce)}
	state["special_cards"][2] = {"defense": 2, "super": 1}
	state["balances"][2] = 150
	match_session.submit_commit(2, payload)
	_check(match_session._commits.has(2), "action locked before departure")
	rooms.handle_command(2, "leave", {"code": code})
	_check(not rooms._player_rooms.has(2) and not room.members[2]["can_resume"], "explicit leave revokes room membership")
	rooms.player_reconnected(2)
	rooms.handle_command(2, "join_room", {"code": code})
	_check(not rooms._player_rooms.has(2) and match_session._offline.has(2), "cannot resume or rejoin active match")
	_check(state["alive"].has(2), "current round retains frozen wheel until settlement")
	match_session._on_timer()
	match_session._on_timer()
	var result: Dictionary = match_session._last_result
	_check(result.get("delta") == card["value"], "locked action survives permanent departure")
	_check(result.get("forfeited", []).has(2), "result identifies departed seat")
	_check(state["alive"] == [1, 3] and state["lives"][2] == 0, "classic death and seat removal")
	_check(state["hands"][2].is_empty() and not state["special_cards"].has(2), "all held cards destroyed")
	_check(Economy.wallet(state, 2)["balance"] == 0, "classic balance zero")
	_check(Rules.stats_hold(state), "card statistics conserved")
	match_session._on_timer()
	match_session._on_timer()
	_check(state["round"] == 2 and state["hands"][2].is_empty() and not Rules.public_state(state)["hands"].has(2), "next round never deals to departed player")
	rooms.player_disconnected(3)
	rooms.player_expired(3)
	_check(match_session.is_finished() and match_session._last_result.get("winner") == 1, "expiry leaves last player as winner without another deal")
	_check(state["round"] == 2 and match_session._timer.is_stopped(), "no timer or extra round after terminal leave")
	_check(not rooms._player_rooms.has(3) and state["lives"][3] == 0, "expired seat cannot resume")
	rooms.queue_free()

func _test_greed_pool() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var state: Dictionary = Rules.make_state([1, 2, 3, 4], 1, {}, Rules.Mode.GREED)
	Rules.begin_round(state, rng)
	state["initial_index"] = 3
	state["balances"][2] = 123
	state["special_cards"][2] = {"defense": 1}
	var result: Dictionary = Rules.finish_round(state, {}, [], [2])
	_check(result["stats_valid"] and state["alive"] == [1, 3, 4], "greed permanent departure")
	_check(state["balances"][2] == 0 and state["greed_pool"] == 123, "departed chips transferred to pool exactly once")
	_check(not state["special_cards"].has(2) and state["hands"][2].is_empty(), "greed cards destroyed")
	_check(Rules.retire_players(state, [2]).is_empty() and state["greed_pool"] == 123, "duplicate departure has no economic effect")
	Rules.begin_round(state, rng)
	state["initial_index"] = 0
	state["special_cards"][1]["change"] = 1
	result = Rules.finish_round(state, {1: {"type": "change", "value": 1, "sign": 1}})
	_check(result["stats_valid"] and state["greed_pool"] == 0, "pool distributed through normal eligible recipients")
	_check(state["balances"][1] == 233, "50 starting + 10 play + 50 inheritance + 123 forfeit pool")

func _test_no_survivor() -> void:
	var state: Dictionary = Rules.make_state([1, 2], 1)
	var result: Dictionary = Rules.retire_between_rounds(state, [1, 2])
	_check(state["phase"] == "ended" and result["winner"] == 0 and result["stats_valid"], "all seats gone ends safely without fabricated winner")

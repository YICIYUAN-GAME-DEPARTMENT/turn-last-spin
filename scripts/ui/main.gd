extends Control
const Rules = preload("res://scripts/core/game_rules.gd")
const NetBridge = preload("res://scripts/network/net_bridge.gd")
const MemberRowScript = preload("res://scripts/ui/lobby_member_row.gd")
const TutorialProgress = preload("res://scripts/core/tutorial_progress.gd")
const TutorialPrompt = preload("res://scripts/ui/tutorial_prompt.gd")
## 启动菜单、联机场景（连线 / 建房加房 / 房间大厅）、独立房间设置页与对局界面。

@export_group("本地测试")
@export var local_test: bool = false
@export_range(2, 12) var local_player_count: int = 4
@export_range(1, 5) var local_initial_lives: int = 1
@export var local_game_mode: Rules.Mode = Rules.Mode.CLASSIC

@onready var game = $Session
@onready var paper_bg = $Background
@onready var mode_menu = $ModeMenu
@onready var online_menu: Control = %OnlineMenu
@onready var online_backdrop = %OnlineBackdrop
@onready var online_top_utility: Control = $OnlineMenu/TopUtility
@onready var online_white_header: Control = $OnlineMenu/WhiteHeader
@onready var online_title: Label = %OnlineTitle
@onready var stage_badge: Label = %StageBadge
@onready var peer_meta: Label = %PeerMeta
@onready var menu_button: Button = %MenuButton
@onready var leave_room_button: Button = %LeaveRoom
@onready var lobby_code_bar: Control = %LobbyCodeBar
@onready var room_code_display: Label = %RoomCodeDisplay
@onready var copy_code_button: Button = %CopyCodeButton
@onready var seat_counter: Label = %SeatCounter
@onready var lobby_protocol_line: Label = %LobbyProtocolLine
@onready var message_label: Label = %Message
@onready var connect_stage: Control = %ConnectStage
@onready var connect_zone_tag: Label = $OnlineMenu/DarkZone/ConnectStage/ZoneTag
@onready var dispatch_stage: Control = %DispatchStage
@onready var lobby_stage: Control = %LobbyStage
@onready var address_input: LineEdit = %AddressInput
@onready var port_input: LineEdit = %PortInput
@onready var connection_row: HBoxContainer = %ConnectionRow
@onready var network_hint: Label = %NetworkHint
@onready var host_button = %HostButton
@onready var create_room_button = %CreateRoomButton
@onready var join_button = %JoinButton
@onready var room_code_input: LineEdit = %RoomCodeInput
@onready var roster_label: Label = %Roster
@onready var member_list: VBoxContainer = %MemberList
@onready var ready_button = %ReadyButton
@onready var start_button = %StartButton
@onready var room_settings_button = %RoomSettingsButton
@onready var start_hint: Label = %StartHint
@onready var room_settings_page: Control = %RoomSettingsPage
@onready var settings_room_code: Label = %SettingsRoomCode
@onready var settings_notice: Label = %SettingsNotice
@onready var settings_classic_btn = %SettingsClassicBtn
@onready var settings_greed_btn = %SettingsGreedBtn
@onready var lives_strip = %LivesStrip
@onready var member_strip = %MemberStrip
@onready var admin_buttons: Control = %AdminButtons
@onready var transfer_owner_btn = %TransferOwner
@onready var remove_member_btn = %RemoveMember
@onready var admin_empty_hint: Label = %AdminEmptyHint
@onready var match_view = $MatchView
@onready var transition_wipe = %OnlineTransition

var mode_selected: bool = false
var _room_settings_open: bool = false
var _was_online_visible: bool = false
var _was_in_match: bool = false
var _active_online_stage: String = ""
var _auto_connect_pending: bool = false
var _online_anim: Tween
var _settings_anim: Tween
var auto_smoke: bool = false
var auto_ready_sent: bool = false
var auto_start_sent: bool = false
var auto_finished: bool = false
var auto_expected_players: int = 2
var auto_initial_lives: int = 1
var auto_silent: bool = false
var _copy_reset_timer: Timer
var _tutorial_prompt: TutorialPrompt
var _tutorial_test_btn: Button

func _ready() -> void:
	address_input.text = str(ProjectSettings.get_setting("turn/network/server_address", "127.0.0.1"))
	port_input.text = str(ProjectSettings.get_setting("turn/network/server_port", NetBridge.DEFAULT_PORT))
	room_code_input.text_changed.connect(_on_room_code_edited)
	_copy_reset_timer = Timer.new()
	_copy_reset_timer.one_shot = true
	_copy_reset_timer.timeout.connect(func() -> void: copy_code_button.text = "复制暗码")
	add_child(_copy_reset_timer)

	match_view.game = game
	mode_menu.match_view = match_view
	match_view.allow_menu = not local_test
	match_view.menu_requested.connect(_on_match_menu)
	match_view.restart_requested.connect(_on_return)
	match_view.player_count_changed.connect(_on_local_player_count_changed)
	match_view.initial_lives_changed.connect(_on_local_initial_lives_changed)
	game.changed.connect(_refresh)

	mode_menu.online_selected.connect(_on_online_game)
	mode_menu.classic_selected.connect(_start_local_mode.bind(Rules.Mode.CLASSIC))
	mode_menu.greed_selected.connect(_start_local_mode.bind(Rules.Mode.GREED))

	# 临时测试入口：方便随时重进新手教程（后续将移入设置界面）
	_tutorial_test_btn = Button.new()
	_tutorial_test_btn.text = "新手教程（测试）"
	_tutorial_test_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tutorial_test_btn.anchor_left = 0.0
	_tutorial_test_btn.anchor_top = 1.0
	_tutorial_test_btn.anchor_right = 0.0
	_tutorial_test_btn.anchor_bottom = 1.0
	_tutorial_test_btn.offset_left = 28.0
	_tutorial_test_btn.offset_top = -60.0
	_tutorial_test_btn.offset_right = 188.0
	_tutorial_test_btn.offset_bottom = -22.0
	_tutorial_test_btn.z_index = 20
	_tutorial_test_btn.pressed.connect(_on_tutorial_accepted)
	add_child(_tutorial_test_btn)

	if local_test:
		_start_local_mode(local_game_mode)
		return

	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--turn-smoke-players="):
			auto_expected_players = clampi(int(arg.get_slice("=", 1)), 2, 12)
		if arg.begins_with("--turn-smoke-lives="):
			auto_initial_lives = clampi(int(arg.get_slice("=", 1)), 1, 5)
	auto_silent = args.has("--turn-smoke-silent")
	var smoke_host: bool = args.has("--turn-smoke-host")
	var smoke_join: bool = args.has("--turn-smoke-join")
	auto_smoke = smoke_host or smoke_join
	mode_selected = auto_smoke
	_refresh()
	if auto_smoke:
		game.connect_server("127.0.0.1", 24680)
	elif TutorialProgress.should_prompt():
		_show_tutorial_prompt()

func _show_tutorial_prompt() -> void:
	if _tutorial_prompt == null:
		_tutorial_prompt = TutorialPrompt.new()
		_tutorial_prompt.accepted.connect(_on_tutorial_accepted)
		_tutorial_prompt.skipped.connect(_on_tutorial_skipped)
		add_child(_tutorial_prompt)
	_tutorial_prompt.open_prompt()

func _on_tutorial_accepted() -> void:
	TutorialProgress.mark_prompted()
	if transition_wipe != null and not transition_wipe.is_busy():
		transition_wipe.play_cut(_start_tutorial_match, Vector2(-0.885, 0.465))
	else:
		_start_tutorial_match()

func _on_tutorial_skipped() -> void:
	TutorialProgress.mark_prompted()
	if is_instance_valid(mode_menu) and mode_menu.visible:
		mode_menu._focus_default()

func _start_tutorial_match() -> void:
	mode_selected = true
	match_view.set_entry_blend(1.0)
	game.start_tutorial()

func _unhandled_input(event: InputEvent) -> void:
	if _room_settings_open and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_on_close_room_settings()
			get_viewport().set_input_as_handled()

func _on_online_game() -> void:
	mode_selected = true
	_start_auto_connect()
	_refresh()

func _start_auto_connect() -> void:
	if game.phase != "offline":
		return
	_auto_connect_pending = true
	game.connect_server(address_input.text.strip_edges(), _port())
	if game.phase != "connecting":
		_auto_connect_pending = false

func _start_local_mode(mode: Rules.Mode) -> void:
	local_game_mode = mode
	mode_selected = true
	game.start_local_test(local_player_count, local_initial_lives, local_game_mode)

func _on_local_player_count_changed(count: int) -> void:
	local_player_count = count
	_on_return()

func _on_local_initial_lives_changed(lives: int) -> void:
	local_initial_lives = lives
	_on_return()

func _on_menu() -> void:
	# 从联机菜单返回主菜单：用同款斜向墨带平滑切回 ModeMenu，无需生硬重载场景
	if auto_smoke or transition_wipe == null:
		_return_to_mode_menu()
		return
	if transition_wipe.is_busy():
		return
	transition_wipe.play_cut(_return_to_mode_menu, Vector2(0.885, -0.465))

func _return_to_mode_menu() -> void:
	_room_settings_open = false
	_auto_connect_pending = false
	mode_selected = false
	if game.role == "client" and game.phase != "offline":
		game.disconnect_server()
	else:
		_refresh()

func _on_match_menu() -> void:
	_room_settings_open = false
	if auto_smoke or transition_wipe == null:
		_reload_to_menu()
		return
	if transition_wipe.is_busy():
		return
	transition_wipe.play_cover_only(_reload_to_menu, Vector2(0.885, -0.465))

func _reload_to_menu() -> void:
	if game.role == "client" and game.phase != "offline":
		game.disconnect_server()
	get_tree().reload_current_scene()

func _on_connect_submitted(_text: String) -> void:
	_on_host()

func _on_host() -> void:
	if game.phase == "offline":
		game.connect_server(address_input.text.strip_edges(), _port())
	elif game.phase == "connected":
		game.create_room()

func _on_create_room() -> void:
	if game.phase == "connected":
		game.create_room()

func _on_join_submitted(_text: String) -> void:
	_on_join()

func _on_join() -> void:
	if game.phase == "connected":
		var code := room_code_input.text.strip_edges().to_upper()
		if code.is_empty():
			message_label.text = "请先输入 6 位房间暗码。"
			room_code_input.grab_focus()
			return
		game.join_room(code)

func _on_disconnect() -> void:
	_room_settings_open = false
	game.disconnect_server()

func _on_open_room_settings() -> void:
	if game.phase != "lobby":
		return
	if auto_smoke or transition_wipe == null:
		_room_settings_open = true
		_refresh()
		return
	if transition_wipe.is_busy():
		return
	transition_wipe.play_cut(func() -> void:
		if game.phase == "lobby":
			_room_settings_open = true
			_refresh()
			_play_settings_enter(),
		Vector2(-0.885, 0.465))

func _on_close_room_settings() -> void:
	if not _room_settings_open:
		return
	if auto_smoke or transition_wipe == null:
		_room_settings_open = false
		_refresh()
		return
	if transition_wipe.is_busy():
		return
	transition_wipe.play_cut(func() -> void:
		_room_settings_open = false
		_refresh(),
		Vector2(0.885, -0.465))

func _on_room_code_edited(new_text: String) -> void:
	var upper := new_text.to_upper()
	if upper != new_text:
		var col := room_code_input.caret_column
		room_code_input.text = upper
		room_code_input.caret_column = mini(col, upper.length())

func _on_copy_room_code() -> void:
	if game.room_code.is_empty():
		return
	DisplayServer.clipboard_set(game.room_code)
	copy_code_button.text = "已复制 ✓"
	_copy_reset_timer.start(1.6)

func _port() -> int:
	return clampi(int(port_input.text), 1, 65535)

func _on_select_classic_mode() -> void:
	game.set_game_mode(Rules.Mode.CLASSIC)

func _on_select_greed_mode() -> void:
	game.set_game_mode(Rules.Mode.GREED)

func _on_lives_changed(value: int) -> void:
	game.set_initial_lives(value)

func _on_transfer_owner() -> void:
	var target: int = member_strip.get_selected_id()
	if target > 0:
		game.manage_member("transfer_owner", target)

func _on_remove_member() -> void:
	var target: int = member_strip.get_selected_id()
	if target > 0:
		game.manage_member("remove_member", target)

func _on_leave_room() -> void:
	_room_settings_open = false
	game.leave_room()

func _on_ready() -> void:
	game.set_ready(not game.is_ready())

func _on_start() -> void:
	game.request_start()

func _on_return() -> void:
	if game.is_tutorial():
		game.start_tutorial()
	elif game.role == "local":
		game.start_local_test(local_player_count, local_initial_lives, local_game_mode)
	else:
		game.request_return_lobby()

func _refresh() -> void:
	if game.phase != "connecting":
		_auto_connect_pending = false
	var disconnected: bool = game.role == "none" and game.phase == "offline"
	var in_match: bool = game.phase in ["round_intro", "choosing", "round_preview", "super_window", "result", "ended", "aborted"]
	var in_lobby: bool = game.phase == "lobby"
	if not in_lobby:
		_room_settings_open = false

	var show_mode_menu: bool = not mode_selected and disconnected
	var show_settings_page: bool = in_lobby and _room_settings_open
	var show_online_menu: bool = not show_mode_menu and not in_match and not show_settings_page

	var prev_online_visible: bool = _was_online_visible
	var prev_in_match: bool = _was_in_match
	var prev_stage: String = _active_online_stage

	mode_menu.visible = show_mode_menu
	online_menu.visible = show_online_menu
	room_settings_page.visible = show_settings_page
	if is_instance_valid(_tutorial_test_btn):
		_tutorial_test_btn.visible = show_mode_menu and not auto_smoke

	# 联机场景满幅插画自带右侧黑块，关闭纸底角标避免右下角冲突；进入独立设置页或主菜单时恢复角标
	var want_corners: bool = not show_online_menu
	if paper_bg.show_card_corners != want_corners:
		paper_bg.show_card_corners = want_corners
		paper_bg.queue_redraw()

	# 顶部信息与白纸版头
	lobby_code_bar.visible = in_lobby
	lobby_protocol_line.visible = in_lobby
	leave_room_button.visible = in_lobby and not auto_smoke
	menu_button.visible = not auto_smoke and game.phase in ["offline", "connected", "reconnecting"]

	match game.phase:
		"offline":
			online_title.text = "专服接线台"
			stage_badge.text = "♦  ONLINE TERMINAL"
			peer_meta.text = "离线"
		"connecting":
			online_title.text = "正在拨通专线"
			stage_badge.text = "♦  DIALING SERVER..."
			peer_meta.text = "CONNECTING..."
		"reconnecting":
			online_title.text = "席位恢复中"
			stage_badge.text = "♦  RECONNECTING..."
			peer_meta.text = "RECONNECTING..."
		"connected":
			online_title.text = "圆桌席位调度"
			stage_badge.text = "♦  HOST OR JOIN"
			peer_meta.text = "已接入专服  ·  ID #%d" % game.local_id()
		"lobby":
			online_title.text = "圆桌会议室"
			stage_badge.text = "♦  CONFERENCE LOBBY"
			peer_meta.text = "代表 ID #%d" % game.local_id()
		_:
			peer_meta.text = "ID #%d" % game.local_id()

	message_label.text = game.status

	# 选择联机模式后自动拨号：连接期间隐藏地址表单，仅在失败后回退到手动连接。
	var auto_connecting: bool = _auto_connect_pending and game.phase == "connecting"
	var show_connect: bool = game.phase in ["offline", "connecting", "reconnecting"]
	connect_stage.visible = show_connect
	dispatch_stage.visible = game.phase == "connected"
	lobby_stage.visible = in_lobby
	connection_row.visible = not auto_connecting
	host_button.visible = not auto_connecting
	network_hint.visible = true
	if auto_connecting:
		connect_zone_tag.text = "♦  AUTO DIAL  //  自动拨号"
		network_hint.text = "正在自动接入 %s，无需填写地址；失败后可手动修改。" % address_input.text
	else:
		connect_zone_tag.text = "♦  LINE PARAMETERS  //  拨号参数"
		network_hint.text = "公网使用 wss:// 域名或证书地址；本机测试填 127.0.0.1。"

	var next_stage: String = "lobby" if in_lobby else ("dispatch" if game.phase == "connected" else ("connect" if show_connect else ""))

	var busy: bool = game.phase in ["connecting", "reconnecting"]
	online_backdrop.active_pulse = show_online_menu and busy
	if show_connect:
		address_input.editable = not busy
		port_input.editable = not busy
		host_button.disabled = busy
		if game.phase == "connecting":
			host_button.title_text = "正在接线…"
			host_button.english_tag = "DIALING"
		elif game.phase == "reconnecting":
			host_button.title_text = "正在恢复席位…"
			host_button.english_tag = "RESUMING"
		else:
			host_button.title_text = "连接专服"
			host_button.english_tag = "DIAL SERVER"

	if in_lobby:
		_refresh_lobby()

	# 联机菜单动态转场：入场铺开 / 黑底三阶段切换 / 联机大厅进入对局揭幕
	if not auto_smoke:
		if show_online_menu and not prev_online_visible:
			_play_online_enter(_stage_control(next_stage))
		elif show_online_menu and prev_online_visible and next_stage != prev_stage:
			_play_online_stage_switch(_stage_control(next_stage), next_stage == "lobby")
		elif in_match and not prev_in_match and game.role == "client" and transition_wipe != null:
			transition_wipe.play_reveal(Vector2(-0.885, 0.465))

	_was_online_visible = show_online_menu
	_was_in_match = in_match
	_active_online_stage = next_stage if show_online_menu else ""

	if match_view.visible and not in_match:
		match_view.reset()
	match_view.visible = in_match
	if in_match:
		match_view.present()

	if auto_smoke and not auto_finished and game.phase in ["ended", "aborted"]:
		auto_finished = true
		var final_phase: String = game.phase
		print("TURN_SMOKE_FINAL peer=%d phase=%s" % [game.local_id(), final_phase])
		get_tree().create_timer(0.8).timeout.connect(func() -> void: get_tree().quit(0 if final_phase == "ended" else 5))

func _stage_control(stage_name: String) -> Control:
	match stage_name:
		"dispatch":
			return dispatch_stage
		"lobby":
			return lobby_stage
		_:
			return connect_stage

func _reset_online_offsets() -> void:
	var controls: Array[Control] = [
		online_top_utility, online_white_header, connect_stage, dispatch_stage, lobby_stage
	]
	for ctrl: Control in controls:
		if is_instance_valid(ctrl):
			ctrl.offset_left = 0.0
			ctrl.offset_right = 0.0
			ctrl.offset_top = 0.0
			ctrl.offset_bottom = 0.0
			ctrl.modulate.a = 1.0

func _play_online_enter(active_stage: Control) -> void:
	if _online_anim != null and _online_anim.is_valid():
		_online_anim.kill()
	_reset_online_offsets()
	online_backdrop.play_enter()

	online_top_utility.offset_top = -14.0
	online_top_utility.offset_bottom = -14.0
	online_top_utility.modulate.a = 0.0

	online_white_header.offset_left = -24.0
	online_white_header.offset_right = -24.0
	online_white_header.modulate.a = 0.0

	if is_instance_valid(active_stage):
		active_stage.offset_left = 34.0
		active_stage.offset_right = 34.0
		active_stage.modulate.a = 0.0

	_online_anim = create_tween()
	_online_anim.set_parallel(true)
	_online_anim.tween_property(online_top_utility, "offset_top", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.06)
	_online_anim.tween_property(online_top_utility, "offset_bottom", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.06)
	_online_anim.tween_property(online_top_utility, "modulate:a", 1.0, 0.20).set_delay(0.06)

	_online_anim.tween_property(online_white_header, "offset_left", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.04)
	_online_anim.tween_property(online_white_header, "offset_right", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.04)
	_online_anim.tween_property(online_white_header, "modulate:a", 1.0, 0.22).set_delay(0.04)

	if is_instance_valid(active_stage):
		_online_anim.tween_property(active_stage, "offset_left", 0.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.09)
		_online_anim.tween_property(active_stage, "offset_right", 0.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.09)
		_online_anim.tween_property(active_stage, "modulate:a", 1.0, 0.22).set_delay(0.09)

func _play_online_stage_switch(active_stage: Control, entering_lobby: bool) -> void:
	if _online_anim != null and _online_anim.is_valid():
		_online_anim.kill()
	_reset_online_offsets()
	online_backdrop.play_slash()

	online_white_header.offset_left = -12.0
	online_white_header.offset_right = -12.0
	online_white_header.modulate.a = 0.65

	if is_instance_valid(active_stage):
		active_stage.offset_left = 30.0
		active_stage.offset_right = 30.0
		active_stage.modulate.a = 0.0

	_online_anim = create_tween()
	_online_anim.set_parallel(true)
	_online_anim.tween_property(online_white_header, "offset_left", 0.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_online_anim.tween_property(online_white_header, "offset_right", 0.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_online_anim.tween_property(online_white_header, "modulate:a", 1.0, 0.16)

	if is_instance_valid(active_stage):
		_online_anim.tween_property(active_stage, "offset_left", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.03)
		_online_anim.tween_property(active_stage, "offset_right", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.03)
		_online_anim.tween_property(active_stage, "modulate:a", 1.0, 0.18).set_delay(0.03)

	if entering_lobby:
		lobby_code_bar.modulate.a = 0.0
		_online_anim.tween_property(lobby_code_bar, "modulate:a", 1.0, 0.22).set_delay(0.06)

func _play_settings_enter() -> void:
	if _settings_anim != null and _settings_anim.is_valid():
		_settings_anim.kill()
	room_settings_page.modulate.a = 0.0
	_settings_anim = create_tween()
	_settings_anim.tween_property(room_settings_page, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.04)

func _refresh_lobby() -> void:
	var code_str: String = game.room_code if not game.room_code.is_empty() else "------"
	room_code_display.text = code_str
	settings_room_code.text = "[ ROOM %s ]" % code_str
	seat_counter.text = "%d / %d 席" % [game.members.size(), Rules.MAX_PLAYERS]

	if game.game_mode == Rules.Mode.GREED:
		lobby_protocol_line.text = "当前议程：贪婪模式 · 攒满 1000r 退席"
	else:
		lobby_protocol_line.text = "当前议程：经典模式 · 初始生命 %d" % int(game.initial_lives)

	# 重建暗底成员行
	for child in member_list.get_children():
		member_list.remove_child(child)
		child.queue_free()

	var lines: Array[String] = ["房间码：%s  |  最多 12 人" % game.room_code]
	for idx in range(game.members.size()):
		var member: Dictionary = game.members[idx]
		var row = MemberRowScript.new()
		member_list.add_child(row)
		row.setup(idx + 1, member, game.local_id(), game.owner_id, true)
		lines.append("%s%s    %s%s" % [
			str(member["name"]), " (YOU)" if int(member["id"]) == game.local_id() else "",
			"已准备" if bool(member["ready"]) else "未准备",
			"" if bool(member["online"]) else " (离线)"
		])
	roster_label.text = "\n".join(lines)

	# 黑底操作按钮更新（无框反白）
	var local_ready: bool = game.is_ready()
	ready_button.title_text = "取消准备" if local_ready else "盖章准备"
	ready_button.english_tag = "UNREADY" if local_ready else "READY UP"

	var is_host: bool = game.am_host()
	var can_start: bool = is_host and game.all_ready()
	start_button.visible = is_host
	start_button.disabled = not can_start

	room_settings_button.visible = true
	room_settings_button.index_code = "03" if is_host else "02"
	room_settings_button.title_text = "房间设置" if is_host else "查看房间议程"
	room_settings_button.english_tag = "ROOM SETTINGS" if is_host else "VIEW PROTOCOL"
	room_settings_button.stamp_tag = "房主" if is_host else "只读"

	if game.members.size() < 2:
		start_hint.text = "至少需要 2 位代表入席才能开启会议。"
	elif not game.all_ready():
		start_hint.text = "等待所有在线代表盖章就绪。"
	elif is_host:
		start_hint.text = "全员已就绪，可以宣布开局。"
	else:
		start_hint.text = "全员已就绪，等待房主宣布开局。"

	# 独立房间设置页内容同步（统一手裁纸条与选项条控件）
	settings_notice.text = "房主修改规则或调度席位后，将实时同步给所有同桌代表" if is_host else "仅房主可修改房间议程与席位，当前为只读视图"
	settings_classic_btn.selected = game.game_mode == Rules.Mode.CLASSIC
	settings_classic_btn.disabled = not is_host
	settings_greed_btn.selected = game.game_mode == Rules.Mode.GREED
	settings_greed_btn.disabled = not is_host

	lives_strip.visible = game.game_mode == Rules.Mode.CLASSIC
	lives_strip.set_value_no_signal(int(game.initial_lives))
	lives_strip.editable = is_host

	var selected_member: int = member_strip.get_selected_id()
	member_strip.clear_items()
	for member_var in game.members:
		var member: Dictionary = member_var
		var id: int = int(member["id"])
		if id != game.local_id() and bool(member.get("online", true)):
			member_strip.add_item(str(member["name"]), id)
	if selected_member > 0:
		member_strip.select_by_id(selected_member)

	var has_target: bool = member_strip.get_item_count() > 0
	var can_admin: bool = is_host and has_target
	member_strip.editable = can_admin
	transfer_owner_btn.disabled = not can_admin
	remove_member_btn.disabled = not can_admin
	admin_empty_hint.visible = not can_admin
	admin_empty_hint.text = "当前房间内没有其他可调度的在线成员。" if is_host else "仅房主可执行转交房主或移出成员操作。"

func _process(_delta: float) -> void:
	if not auto_smoke or auto_finished:
		return
	if game.phase == "connected" and not auto_start_sent:
		if OS.get_cmdline_user_args().has("--turn-smoke-host"):
			game.create_room()
		elif OS.get_cmdline_user_args().has("--turn-smoke-join"):
			var target_code: String = ""
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--turn-room="):
					target_code = arg.get_slice("=", 1)
			if not target_code.is_empty():
				game.join_room(target_code)
		auto_start_sent = true
	if game.phase == "lobby":
		if not auto_ready_sent and game.local_id() > 0:
			auto_ready_sent = true
			game.set_ready(true)
		if game.am_host() and game.all_ready() and game.members.size() >= auto_expected_players and not auto_finished:
			game.request_start()
	elif game.phase == "choosing" and game.can_act() and not auto_silent:
		var action: Dictionary = {"type": "pass"}
		if game.am_host() and int(game.public.get("round", 0)) == 1:
			var my_hand: Array = game.public.get("hands", {}).get(game.local_id(), [])
			if not my_hand.is_empty():
				action = {"type": "play", "card_id": int(my_hand[0]["id"]), "sign": int(my_hand[0]["value"])}
		game.submit_action(action)

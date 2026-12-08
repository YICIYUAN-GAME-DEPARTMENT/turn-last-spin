extends Control
const Rules = preload("res://scripts/core/game_rules.gd")
const NetBridge = preload("res://scripts/network/net_bridge.gd")
const MemberRowScript = preload("res://scripts/ui/lobby_member_row.gd")
const TutorialProgress = preload("res://scripts/core/tutorial_progress.gd")
const TutorialPrompt = preload("res://scripts/ui/tutorial_prompt.gd")
const LocalSetupPage = preload("res://scripts/ui/local_setup_page.gd")
const GameSettingsPage = preload("res://scripts/ui/game_settings_page.gd")
const StartupSplash = preload("res://scripts/ui/startup_splash.gd")
const AvatarArt = preload("res://scripts/ui/avatar_art.gd")
## 启动菜单、联机场景（连线 / 建房加房 / 房间大厅）、独立房间设置页与对局界面。

@export_group("本地测试")
@export var local_test: bool = false
@export_range(2, 12) var local_player_count: int = 4
@export_range(1, 5) var local_initial_lives: int = 1
@export var local_game_mode: Rules.Mode = Rules.Mode.CLASSIC

@onready var game = $Session
@onready var paper_bg = $Background
@onready var mode_menu = $ModeMenu
@onready var nickname_input: LineEdit = $ModeMenu/Stage/SignatureSheet/NicknameInput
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
var _local_setup_open: bool = false
var _game_settings_open: bool = false
var _was_online_visible: bool = false
var _was_in_match: bool = false
var _was_in_lobby: bool = false
var _prev_lobby_member_count: int = 0
var _prev_status_msg: String = ""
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
var _local_setup_page: LocalSetupPage
var _game_settings_page: Control
var _leaving := false

func _ready() -> void:
	get_tree().auto_accept_quit = false
	nickname_input.text = game.nickname
	nickname_input.focus_exited.connect(_save_nickname)
	nickname_input.text_submitted.connect(func(_value: String): _save_nickname())
	address_input.text = str(ProjectSettings.get_setting("turn/network/server_address", "127.0.0.1"))
	port_input.text = str(ProjectSettings.get_setting("turn/network/server_port", NetBridge.DEFAULT_PORT))
	room_code_input.text_changed.connect(_on_room_code_edited)
	_copy_reset_timer = Timer.new()
	_copy_reset_timer.one_shot = true
	_copy_reset_timer.timeout.connect(func() -> void: copy_code_button.text = "复制暗码")
	add_child(_copy_reset_timer)

	match_view.game = game
	mode_menu.match_view = match_view
	mode_menu.online_backdrop = online_backdrop
	online_backdrop.dialed.connect(_on_dial_action)
	_bind_dial_option(host_button, &"connect")
	_bind_dial_option(create_room_button, &"create")
	_bind_dial_option(join_button, &"join")
	_bind_dial_option(%DisconnectButton, &"disconnect")
	_bind_dial_option(ready_button, &"ready")
	ready_button.set_meta(&"audio_custom", true)
	_bind_dial_option(start_button, &"start")
	_bind_dial_option(room_settings_button, &"settings")
	match_view.allow_menu = not local_test
	match_view.menu_requested.connect(_on_match_menu)
	match_view.restart_requested.connect(_on_return)
	match_view.player_count_changed.connect(_on_local_player_count_changed)
	match_view.initial_lives_changed.connect(_on_local_initial_lives_changed)
	game.changed.connect(_refresh)

	mode_menu.online_selected.connect(_on_online_game)
	mode_menu.local_selected.connect(func() -> void: _on_open_local_setup(local_game_mode))
	mode_menu.classic_selected.connect(_on_open_local_setup.bind(Rules.Mode.CLASSIC))
	mode_menu.greed_selected.connect(_on_open_local_setup.bind(Rules.Mode.GREED))
	mode_menu.settings_requested.connect(_on_open_game_settings)

	var mono_font: Font = settings_classic_btn.mono_font
	var badge_node: Label = room_settings_page.get_node("Content/Layout/Masthead/SubtitleRow/SettingsBadge")
	var subtitle_font: Font = badge_node.get_theme_font("font") if badge_node != null else null
	var input_normal: StyleBox = address_input.get_theme_stylebox("normal")
	var input_focus: StyleBox = address_input.get_theme_stylebox("focus")

	_local_setup_page = LocalSetupPage.new()
	_local_setup_page.name = "LocalSetupPage"
	add_child(_local_setup_page)
	move_child(_local_setup_page, match_view.get_index())
	_local_setup_page.setup(mono_font, subtitle_font)
	mode_menu.setup_dial = _local_setup_page.dial
	_local_setup_page.start_requested.connect(_on_local_setup_start)
	_local_setup_page.back_requested.connect(_on_close_local_setup)

	_game_settings_page = GameSettingsPage.new()
	_game_settings_page.name = "GameSettingsPage"
	add_child(_game_settings_page)
	move_child(_game_settings_page, match_view.get_index())
	_game_settings_page.setup(mono_font, subtitle_font, input_normal, input_focus)
	_game_settings_page.tutorial_requested.connect(_on_settings_tutorial)
	_game_settings_page.nickname_changed.connect(_on_settings_nickname_changed)
	_game_settings_page.back_requested.connect(_on_close_game_settings)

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
	else:
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.play_bgm(&"lobby", 0.9)
		if DisplayServer.get_name() != "headless":
			var splash := StartupSplash.new()
			add_child(splash)
			if TutorialProgress.should_prompt():
				splash.finished.connect(_show_tutorial_prompt)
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
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _room_settings_open:
			_on_close_room_settings()
			get_viewport().set_input_as_handled()
		elif _local_setup_open:
			_on_close_local_setup()
			get_viewport().set_input_as_handled()
		elif _game_settings_open:
			_on_close_game_settings()
			get_viewport().set_input_as_handled()

func _save_nickname() -> void:
	if game.set_nickname(nickname_input.text):
		nickname_input.text = game.nickname
		if is_instance_valid(_game_settings_page):
			_game_settings_page.sync_state(game.nickname)
	else:
		nickname_input.text = game.nickname
		nickname_input.placeholder_text = "昵称无效，请输入 1～20 个字符"

func _on_settings_nickname_changed(raw_name: String) -> void:
	if game.set_nickname(raw_name):
		nickname_input.text = game.nickname
		if is_instance_valid(_game_settings_page):
			_game_settings_page.sync_state(game.nickname)
			_game_settings_page.show_nickname_error("昵称已保存，联机建房或入房时自动同步。")
	else:
		if is_instance_valid(_game_settings_page):
			_game_settings_page.sync_state(game.nickname)
			_game_settings_page.show_nickname_error("昵称无效，请输入 1～20 个可显示字符。")

func _on_open_local_setup(mode: Rules.Mode) -> void:
	_save_nickname()
	local_game_mode = mode
	_game_settings_open = false
	_local_setup_open = true
	if is_instance_valid(_local_setup_page):
		_local_setup_page.configure(local_player_count, local_initial_lives, local_game_mode)
	_refresh()
	if is_instance_valid(_local_setup_page):
		_local_setup_page.play_enter()

func _on_close_local_setup() -> void:
	if not _local_setup_open or mode_menu.is_switching():
		return
	if auto_smoke or transition_wipe == null:
		_return_from_local_setup()
		return
	if transition_wipe.is_busy():
		return
	mode_menu.play_setup_exit(_local_setup_page.back_socket(), _return_from_local_setup, false)

func _return_from_local_setup() -> void:
	mode_menu.reset_to_title()
	_local_setup_open = false
	_refresh()

func _on_local_setup_start(player_count: int, initial_lives: int, mode: int) -> void:
	if not _local_setup_open or mode_menu.is_switching():
		return
	if transition_wipe != null and transition_wipe.is_busy():
		return
	local_player_count = clampi(player_count, 2, Rules.MAX_PLAYERS)
	local_initial_lives = clampi(initial_lives, 1, Rules.MAX_INITIAL_LIVES)
	local_game_mode = mode as Rules.Mode
	var begin_match := func() -> void:
		_local_setup_open = false
		mode_selected = true
		game.start_local_test(local_player_count, local_initial_lives, local_game_mode)
	if auto_smoke or transition_wipe == null:
		match_view.set_entry_blend(1.0)
		begin_match.call()
		return
	mode_menu.play_setup_exit(_local_setup_page.start_socket(), begin_match, true)

func _on_open_game_settings() -> void:
	_save_nickname()
	_local_setup_open = false
	if is_instance_valid(_game_settings_page):
		_game_settings_page.sync_state(game.nickname)
	var show_page := func() -> void:
		_game_settings_open = true
		_refresh()
		if is_instance_valid(_game_settings_page):
			_game_settings_page.play_enter()
	if auto_smoke or transition_wipe == null:
		show_page.call()
		return
	if transition_wipe.is_busy():
		return
	transition_wipe.play_cut(show_page, Vector2(-0.885, 0.465))

func _on_close_game_settings() -> void:
	if not _game_settings_open:
		return
	if auto_smoke or transition_wipe == null:
		_game_settings_open = false
		_refresh()
		return
	if transition_wipe.is_busy():
		return
	transition_wipe.play_cut(func() -> void:
		_game_settings_open = false
		_refresh(),
		Vector2(0.885, -0.465))

func _on_settings_tutorial() -> void:
	_game_settings_open = false
	_on_tutorial_accepted()

func _on_online_game() -> void:
	_save_nickname()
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
	_save_nickname()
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
		await game.disconnect_server()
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
	if _leaving:
		return
	_leaving = true
	if game.role == "client" and game.phase != "offline":
		await game.disconnect_server()
	get_tree().reload_current_scene()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not _leaving:
		_leaving = true
		if mode_menu.visible:
			_save_nickname()
		if game.role == "client":
			await game.disconnect_server()
		get_tree().quit()

func _on_connect_submitted(_text: String) -> void:
	online_backdrop.dial(&"connect")

func _bind_dial_option(button: Button, action: StringName) -> void:
	button.pressed.connect(online_backdrop.dial.bind(action))
	button.mouse_entered.connect(online_backdrop.preview.bind(action, true))
	button.focus_entered.connect(online_backdrop.preview.bind(action, true))
	button.mouse_exited.connect(func() -> void:
		if not button.has_focus():
			online_backdrop.preview(action, false))
	button.focus_exited.connect(func() -> void:
		if not button.is_hovered():
			online_backdrop.preview(action, false))

func _on_dial_action(action: StringName) -> void:
	match action:
		&"connect":
			_on_host()
		&"create":
			_on_create_room()
		&"join":
			_on_join()
		&"disconnect":
			_on_disconnect()
		&"ready":
			_on_ready()
		&"start":
			_on_start()
		&"settings":
			_on_open_room_settings()

func _on_host() -> void:
	if game.phase == "offline":
		game.connect_server(address_input.text.strip_edges(), _port())
	elif game.phase == "connected":
		game.create_room()

func _on_create_room() -> void:
	if game.phase == "connected":
		game.create_room()

func _on_join_submitted(_text: String) -> void:
	online_backdrop.dial(&"join")

func _on_join() -> void:
	if game.phase == "connected":
		var code := room_code_input.text.strip_edges().to_upper()
		if code.is_empty():
			message_label.text = "请先输入 6 位房间暗码。"
			var audio := get_node_or_null("/root/AudioManager")
			if audio != null:
				audio.play_sfx(&"ui_error")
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
	var next_ready: bool = not game.is_ready()
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.play_sfx(&"lobby_ready" if next_ready else &"lobby_unready")
	game.set_ready(next_ready)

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

	var show_local_setup: bool = _local_setup_open and disconnected and not mode_selected
	var show_game_settings: bool = _game_settings_open and disconnected and not mode_selected
	var show_mode_menu: bool = not mode_selected and disconnected and not show_local_setup and not show_game_settings
	var show_settings_page: bool = in_lobby and _room_settings_open
	var show_online_menu: bool = not show_mode_menu and not show_local_setup and not show_game_settings and not in_match and not show_settings_page

	var prev_online_visible: bool = _was_online_visible
	var prev_in_match: bool = _was_in_match
	var prev_stage: String = _active_online_stage

	mode_menu.visible = show_mode_menu
	online_menu.visible = show_online_menu
	room_settings_page.visible = show_settings_page
	if is_instance_valid(_local_setup_page):
		_local_setup_page.visible = show_local_setup
	if is_instance_valid(_game_settings_page):
		_game_settings_page.visible = show_game_settings
	if is_instance_valid(_tutorial_prompt) and not show_mode_menu:
		_tutorial_prompt.visible = false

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
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		if game.status != _prev_status_msg:
			_prev_status_msg = game.status
			if not game.status.is_empty():
				for err_kw in ["失败", "错误", "断开", "无法", "已满", "无效", "拒绝", "超时", "未找到"]:
					if game.status.contains(err_kw):
						audio.play_sfx(&"ui_error")
						break
		if not in_match:
			audio.set_bgm_muffled(false, 0.4)
			audio.set_bgm_duck(false, 0.0, 0.4)
			if not auto_smoke:
				audio.play_bgm(&"lobby", 1.1)
		if in_lobby and not _was_in_lobby:
			if prev_in_match:
				audio.play_sfx(&"ui_return_lobby")
			else:
				audio.play_sfx(&"lobby_room_create")
		elif in_lobby and _was_in_lobby and game.members.size() > _prev_lobby_member_count:
			audio.play_sfx(&"lobby_player_join")
	_was_in_lobby = in_lobby
	_prev_lobby_member_count = game.members.size() if in_lobby else 0

	# 选择联机模式后自动连接服务器；不再显示手动地址输入框，离线时直接提供「连接服务器」按钮。
	var auto_connecting: bool = _auto_connect_pending and game.phase == "connecting"
	var show_connect: bool = game.phase in ["offline", "connecting", "reconnecting"]
	connect_stage.visible = show_connect
	dispatch_stage.visible = game.phase == "connected"
	lobby_stage.visible = in_lobby
	connection_row.visible = false
	host_button.visible = not auto_connecting
	network_hint.visible = true
	if auto_connecting:
		connect_zone_tag.text = "♦  AUTO DIAL  //  自动连接"
		network_hint.text = "正在自动连接服务器，请稍候…"
	else:
		connect_zone_tag.text = "♦  SERVER LINK  //  连接服务器"
		network_hint.text = "拨 01 接通专服，再选择创建房间或凭暗码入席。"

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
			host_button.title_text = "连接服务器"
			host_button.english_tag = "CONNECT SERVER"

	if in_lobby:
		_refresh_lobby()
	_sync_online_dial(show_online_menu)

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

func _sync_online_dial(show_online_menu: bool) -> void:
	var actions: Array[StringName] = []
	if show_online_menu:
		match game.phase:
			"offline":
				actions = [&"connect"]
			"connected":
				actions = [&"create", &"join", &"disconnect"]
			"lobby":
				var ready_action := &"" if ready_button.disabled else &"ready"
				if game.am_host():
					var start_action := &"" if start_button.disabled else &"start"
					actions = [ready_action, start_action, &"settings"]
				else:
					actions = [ready_action, &"settings"]
	online_backdrop.set_dial_actions(actions)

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

	var member_ids: Array[int] = []
	for member in game.members:
		member_ids.append(int(member.get("id", 0)))
	AvatarArt.sync_room_members(game.room_code, member_ids)

	var lines: Array[String] = ["房间码：%s  |  最多 12 人" % game.room_code]
	for idx in range(game.members.size()):
		var member: Dictionary = game.members[idx]
		var row = MemberRowScript.new()
		member_list.add_child(row)
		var avatar_idx: int = AvatarArt.avatar_index_for(int(member.get("id", 0)))
		row.setup(idx + 1, member, game.local_id(), game.owner_id, true, avatar_idx)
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

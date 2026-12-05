extends Control
## 局内冷战讽刺漫画风「逐点聚焦 + 贴身旁白」新手演练浮层：
## - 先用压暗聚光框高亮目标元素，再在目标紧邻位置弹出短句漫画旁白卡（带手绘引线）
## - 讲解拍（EXPLAIN）支持点击任意处 / 空格 / 回车 / 按钮推进；操作拍（ACTION）精准放行目标控件
## - 转盘定针、翻牌结算、筹码飞入动画期间自动隐去遮罩，不遮挡观演

signal next_round_requested
signal return_menu_requested
signal step_changed

const Ink = preload("res://scripts/ui/editorial_ink.gd")
const CutRibbonButton = preload("res://scripts/ui/cut_ribbon_button.gd")
const TutorialProgress = preload("res://scripts/core/tutorial_progress.gd")
const CJK_SANS = preload("res://ui/fonts/cjk_sans.tres")
const CJK_SERIF = preload("res://ui/fonts/cjk_serif.tres")

enum OverlayMode {
	HIDDEN,
	EXPLAIN,        ## 讲解拍：周边压暗聚光 + 贴身旁白卡 + 点击继续
	ACTION,         ## 操作拍：不阻挡点击 + 目标呼吸框 + 贴身动作卡
	COMPLETE_MODAL  ## 终局结业弹窗 + 聚焦右上角主菜单
}

enum AnchorSide {
	RIGHT,
	LEFT,
	ABOVE,
	BELOW
}

var _mono_font: SystemFont
var _serif_font: SystemFont
var _ui_font: Font

var _mode: OverlayMode = OverlayMode.HIDDEN
var _stage_key: String = ""
var _sub_step: int = 0
var _beat_id: String = ""
var _stage_advances_round: bool = false

var _eyebrow: String = ""
var _title: String = ""
var _body: String = ""
var _cta_text: String = ""
var _stamp_text: String = ""
var _preferred_sides: Array[AnchorSide] = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.ABOVE, AnchorSide.BELOW]

var _target_control: Control
var _target_rect_custom := Rect2()
var _use_custom_rect: bool = false
var _target_pad: float = 8.0
var _target_badge: String = ""

var _vis_target_rect := Rect2()
var _has_vis_rect: bool = false
var _card_rect_cache := Rect2()
var _card_alpha: float = 1.0
var _pulse_time: float = 0.0
var _completed_marked: bool = false

var _continue_btn: Button
var _menu_btn: Button
var _modal_blocker: Control

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 120
	visible = false

	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(["Courier New", "Cascadia Mono", "Consolas", "monospace"])
	_mono_font.font_weight = 700
	_mono_font.fallbacks = Array([CJK_SANS], TYPE_OBJECT, &"Font", null)

	_serif_font = SystemFont.new()
	_serif_font.font_names = PackedStringArray(["Georgia", "Bodoni MT", "Times New Roman", "serif"])
	_serif_font.font_weight = 700
	_serif_font.fallbacks = Array([CJK_SERIF], TYPE_OBJECT, &"Font", null)

	_ui_font = get_theme_default_font()

	_modal_blocker = Control.new()
	_modal_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_blocker.visible = false
	add_child(_modal_blocker)

	_continue_btn = CutRibbonButton.new()
	_continue_btn.cut_style = CutRibbonButton.CutStyle.SLANT_RECT
	_continue_btn.title_text = "继续"
	_continue_btn.english_tag = "NEXT"
	_continue_btn.selected = true
	_continue_btn.mono_font = _mono_font
	_continue_btn.visible = false
	_continue_btn.pressed.connect(_advance_explain_beat)
	add_child(_continue_btn)

	_menu_btn = CutRibbonButton.new()
	_menu_btn.cut_style = CutRibbonButton.CutStyle.POINT_RIGHT
	_menu_btn.title_text = "返回主菜单"
	_menu_btn.english_tag = "MAIN MENU"
	_menu_btn.detail = "结束模拟演练，返回大厅开启正式圆桌对局"
	_menu_btn.selected = true
	_menu_btn.mono_font = _mono_font
	_menu_btn.visible = false
	_menu_btn.pressed.connect(func() -> void: return_menu_requested.emit())
	add_child(_menu_btn)

	resized.connect(_layout_controls)

func reset_state() -> void:
	_mode = OverlayMode.HIDDEN
	_stage_key = ""
	_sub_step = 0
	_beat_id = ""
	_stage_advances_round = false
	_target_control = null
	_use_custom_rect = false
	_has_vis_rect = false
	_completed_marked = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_btn.visible = false
	_menu_btn.visible = false
	_modal_blocker.visible = false
	visible = false
	set_process(false)

func is_explaining() -> bool:
	return visible and _mode == OverlayMode.EXPLAIN

func _gui_input(event: InputEvent) -> void:
	if _mode != OverlayMode.EXPLAIN:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_advance_explain_beat()

func _input(event: InputEvent) -> void:
	if not visible or _mode != OverlayMode.EXPLAIN:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
			_advance_explain_beat()

func _advance_explain_beat() -> void:
	if _mode != OverlayMode.EXPLAIN:
		return
	if _stage_advances_round:
		_stage_advances_round = false
		next_round_requested.emit()
		return
	_sub_step += 1
	step_changed.emit()

func sync_from_match(match_view: Control, game: Node) -> void:
	if game == null or not game.is_tutorial():
		if visible:
			reset_state()
		return

	visible = true
	set_process(true)

	var phase: String = str(game.phase)
	var round_num: int = int(game.public.get("round", 0))
	var spinning: bool = bool(match_view.get("_initial_spin"))
	var presenting: bool = bool(match_view.get("_presenting_result"))
	var reward_node: Control = match_view.get("reward")
	var payouts: Array = match_view.get("_payouts")
	var reward_busy: bool = (reward_node != null and reward_node.visible) or not payouts.is_empty()
	var shop_node: Control = match_view.get("shop")
	var shop_open: bool = shop_node != null and bool(shop_node.get("is_open"))
	var action_overlay: Control = match_view.get("action_overlay")
	var action_open: bool = action_overlay != null and action_overlay.visible
	var owns_defense: bool = game.special_card_count("defense") > 0

	# 动画演播期间隐藏引导遮罩与卡片，让玩家无遮挡观看定针、翻牌、淘汰与发筹码
	if phase == "round_intro" or (phase == "choosing" and spinning) or presenting or reward_busy:
		_set_hidden_keep_stage()
		return

	var next_stage: String = "%d:%s" % [round_num, phase]
	if next_stage != _stage_key:
		_stage_key = next_stage
		_sub_step = 0

	var prev_beat_id: String = _beat_id
	_stage_advances_round = false
	_target_control = null
	_use_custom_rect = false
	_target_rect_custom = Rect2()
	_target_pad = 8.0
	_target_badge = ""
	_stamp_text = ""
	_cta_text = ""
	_continue_btn.visible = false
	_menu_btn.visible = false
	_modal_blocker.visible = false

	# ==================== 第 1 回合 ====================
	if round_num == 1 and phase == "choosing":
		if _sub_step == 0:
			_mode = OverlayMode.EXPLAIN
			_beat_id = "r1_pointer"
			_eyebrow = "第 1 课  ·  01 / 03"
			_title = "这根朱红指针决定生死"
			_body = "每回合开始，指针先停在一名「初始席位」（本轮指向代表·丙）。全员翻牌结算后，最终被指针指中的代表扣除 1 点生命。"
			_cta_text = "继续"
			_set_custom_target(_wheel_dial_rect(match_view, 0.88))
			_preferred_sides = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW, AnchorSide.ABOVE]
		elif _sub_step == 1:
			_mode = OverlayMode.EXPLAIN
			_beat_id = "r1_hand"
			_eyebrow = "第 1 课  ·  02 / 03"
			_title = "手牌的 + / − 决定指针走向"
			_body = "每轮都会发 +1 和 −1 两张手牌（未出的牌回合末自动作废）。全场打出牌面相加，正数顺时针走，负数逆时针走！"
			_cta_text = "知道了"
			_target_control = match_view.get("hand_panel")
			_target_pad = 4.0
			_preferred_sides = [AnchorSide.ABOVE, AnchorSide.LEFT, AnchorSide.RIGHT, AnchorSide.BELOW]
		else:
			_mode = OverlayMode.ACTION
			_beat_id = "r1_play_plus"
			_eyebrow = "第 1 课  ·  03 / 03"
			_title = "打出一张「+1」试试"
			_body = "点击下方手牌中的「+1」，让指针顺时针推进一格，看看其他代表怎么出牌！"
			_target_control = _find_hand_card(match_view, "play", 1)
			_target_badge = "点击打出 +1"
			_preferred_sides = [AnchorSide.ABOVE, AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW]

	elif round_num == 1 and phase == "result":
		if _sub_step == 0:
			_mode = OverlayMode.EXPLAIN
			_beat_id = "r1_settle"
			_eyebrow = "结算复盘  ·  01 / 02"
			_title = "总和 +2，顺时针淘汰代表·甲！"
			_body = "初始指针在代表·丙，你与代表·甲各出 +1（合计 +2），指针顺时针挪两格，直接将代表·甲送离圆桌。"
			_cta_text = "看筹码规则"
			_stamp_text = "淘汰一席"
			_set_custom_target(_wheel_dial_rect(match_view, 1.18))
			_preferred_sides = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW, AnchorSide.ABOVE]
		else:
			_mode = OverlayMode.EXPLAIN
			_beat_id = "r1_chips"
			_eyebrow = "结算复盘  ·  02 / 02"
			_title = "筹码来源：出牌奖 + 遗产继承"
			_body = "指针每走 1 格，所有出牌者各得 10r（本轮 +20r）；被淘汰者身上的 70r 还归存活出牌者瓜分——你一口气涨到 140r！"
			_cta_text = "进入第二回合"
			_stamp_text = "+90r"
			_stage_advances_round = true
			_target_control = match_view.get("wallet_frame")
			_target_badge = "140r 已到账"
			_preferred_sides = [AnchorSide.ABOVE, AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW]

	# ==================== 第 2 回合 ====================
	elif round_num == 2 and phase == "choosing":
		if _sub_step == 0:
			_mode = OverlayMode.EXPLAIN
			_beat_id = "r2_pointer"
			_eyebrow = "第 2 课  ·  01 / 02"
			_title = "指针正对着你？先别急着出牌"
			_body = "不是每轮都非出牌不可。对手大概率会出牌推针——如果按兵不动，就能借对手的手把指针挪走（代价是本轮不拿筹码）。"
			_cta_text = "明白了"
			_set_custom_target(_wheel_dial_rect(match_view, 0.92))
			_preferred_sides = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.ABOVE, AnchorSide.BELOW]
		else:
			_mode = OverlayMode.ACTION
			_beat_id = "r2_pass"
			_eyebrow = "第 2 课  ·  02 / 02"
			_title = "本轮点击「不出牌」"
			_body = "点击右下角「不出牌 / PASS」，不增加位移，坐看对手自己动手！"
			_target_control = match_view.get("primary_button")
			_target_badge = "点击不出牌"
			_preferred_sides = [AnchorSide.ABOVE, AnchorSide.LEFT, AnchorSide.RIGHT, AnchorSide.BELOW]

	elif round_num == 2 and phase == "result":
		_mode = OverlayMode.EXPLAIN
		_beat_id = "r2_recap"
		_eyebrow = "结算复盘"
		_title = "以静制动，再退一席！"
		_body = "你按兵不动，代表·乙却忍不住出了 +1，正好把指针从你头上推到自己头上！你毫发无损，140r 筹码完好留存。"
		_cta_text = "进入第三回合"
		_stamp_text = "安全过关"
		_stage_advances_round = true
		_set_custom_target(_wheel_dial_rect(match_view, 1.15))
		_preferred_sides = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW, AnchorSide.ABOVE]

	# ==================== 第 3 回合 ====================
	elif round_num == 3 and phase == "choosing":
		if not owns_defense and not shop_open:
			if _sub_step == 0:
				_mode = OverlayMode.EXPLAIN
				_beat_id = "r3_danger"
				_eyebrow = "第 3 课  ·  01 / 03"
				_title = "两人对峙，危险逼近！"
				_body = "现在只剩你和代表·丙，指针停在对面——一旦对面出牌，指针就有可能会落到你头上！好在你有 140r，可以去暗市买张保命牌。"
				_cta_text = "去看看暗市"
				_set_custom_target(_wheel_dial_rect(match_view, 0.92))
				_preferred_sides = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW, AnchorSide.ABOVE]
			else:
				_mode = OverlayMode.ACTION
				_beat_id = "r3_open_shop"
				_eyebrow = "第 3 课  ·  02 / 03"
				_title = "打开「暗市商店」"
				_body = "点击左下角公文包入口，用刚刚攒下的筹码购入一张私密道具牌。"
				_target_control = shop_node.get("entry") if shop_node != null else null
				_target_badge = "打开暗市商店"
				_preferred_sides = [AnchorSide.ABOVE, AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW]
		elif not owns_defense and shop_open:
			_mode = OverlayMode.ACTION
			_beat_id = "r3_buy_defense"
			_eyebrow = "暗市补给  ·  私密道具"
			_title = "花 100r 买下「防御卡」"
			_body = "暗市道具对手看不到牌种：防御卡阻挡一次淘汰，变化卡可以自选点数，超级卡停盘微调。点击「购买 · 100r」入手防御卡！"
			var buy_btns: Array = shop_node.get("pickup_buttons") if shop_node != null else []
			_target_control = buy_btns[0] if buy_btns.size() > 0 else null
			_target_badge = "点击购买防御卡"
			_preferred_sides = [AnchorSide.BELOW, AnchorSide.RIGHT, AnchorSide.ABOVE, AnchorSide.LEFT]
		elif owns_defense and shop_open:
			_mode = OverlayMode.ACTION
			_beat_id = "r3_close_shop"
			_eyebrow = "已入私密库存"
			_title = "带上防御卡返回牌桌"
			_body = "防御卡已悄悄塞进手牌，余额还剩 40r。点击「← 返回牌桌」回到圆桌！"
			_target_control = shop_node.get("back") if shop_node != null else null
			_target_badge = "返回牌桌"
			_preferred_sides = [AnchorSide.ABOVE, AnchorSide.LEFT, AnchorSide.BELOW, AnchorSide.RIGHT]
		elif owns_defense and not action_open:
			_mode = OverlayMode.ACTION
			_beat_id = "r3_play_defense"
			_eyebrow = "第 3 课  ·  03 / 03"
			_title = "打出「防御卡」防淘汰"
			_body = "防御卡可抵消本轮淘汰。点击下方黑色的「防御卡」！"
			_target_control = _find_hand_card(match_view, "defense", 0)
			_target_badge = "点击防御卡"
			_preferred_sides = [AnchorSide.ABOVE, AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW]
		else:
			_mode = OverlayMode.ACTION
			_beat_id = "r3_confirm_defense"
			_eyebrow = "盖章确认"
			_title = "确认打出防御卡"
			_body = "点击「♦ 使用防御卡」扣牌就位，迎接对手出招！"
			var menu_node: Control = match_view.get("action_menu")
			_target_control = menu_node.get("confirm_button") if menu_node != null else null
			_target_badge = "点击确认"
			_preferred_sides = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.ABOVE, AnchorSide.BELOW]

	elif round_num == 3 and phase == "result":
		_mode = OverlayMode.EXPLAIN
		_beat_id = "r3_recap"
		_eyebrow = "防御生效！"
		_title = "外交豁免权把死神挡在门外"
		_body = "代表·丙的 +1 果然把指针推向了你，但防御卡当场拦截了这次淘汰！ "
		_cta_text = "进入最终回合"
		_stamp_text = "已防御"
		_stage_advances_round = true
		_set_custom_target(_wheel_dial_rect(match_view, 1.15))
		_preferred_sides = [AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW, AnchorSide.ABOVE]

	# ==================== 第 4 回合 ====================
	elif round_num == 4 and phase == "choosing":
		_mode = OverlayMode.ACTION
		_beat_id = "r4_free"
		_eyebrow = "第 4 课  ·  最终决断"
		_title = "最后一手，全由你决定！"
		_body = "最后一位对手就在对面。打出「+1」、「−1」，或者点击右下角「不出牌 (0)」——放手落下你的决胜一招吧！"
		_target_control = match_view.get("hand_panel")
		_target_pad = 4.0
		_target_badge = "自由选择 +1 / −1 或不出牌"
		_preferred_sides = [AnchorSide.ABOVE, AnchorSide.RIGHT, AnchorSide.LEFT, AnchorSide.BELOW]

	# ==================== 终局结业弹窗 ====================
	elif phase == "ended":
		if not _completed_marked:
			_completed_marked = true
			TutorialProgress.mark_completed()
		_mode = OverlayMode.COMPLETE_MODAL
		_beat_id = "complete_modal"
		_eyebrow = "BRIEFING COMPLETE  //  DIPLOMATIC CLEARANCE"
		_title = "演练大获全胜！准予正式入席"
		_body = "最后一位对手已体面离席，你成为了圆桌最终赢家！请点击右上角「主菜单」或下方按钮返回大厅，开启正式对局。"
		_stamp_text = "演练通过"
		_menu_btn.visible = true
		_modal_blocker.visible = true
		_target_control = match_view.get("menu_button")
		_target_badge = "点击返回主菜单 ↗"
	else:
		_set_hidden_keep_stage()
		return

	mouse_filter = Control.MOUSE_FILTER_STOP if _mode == OverlayMode.EXPLAIN else Control.MOUSE_FILTER_IGNORE
	if _mode == OverlayMode.EXPLAIN:
		_continue_btn.visible = true
		_continue_btn.title_text = _cta_text if not _cta_text.is_empty() else "继续"
		_continue_btn.english_tag = "TURN" if _stage_advances_round else "NEXT"

	if _beat_id != prev_beat_id:
		_card_alpha = 0.0

	_layout_controls()
	queue_redraw()

func _set_hidden_keep_stage() -> void:
	_mode = OverlayMode.HIDDEN
	_beat_id = ""
	_target_control = null
	_use_custom_rect = false
	_has_vis_rect = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_btn.visible = false
	_menu_btn.visible = false
	_modal_blocker.visible = false
	queue_redraw()

func apply_input_gating(match_view: Control, game: Node) -> void:
	if game == null or not game.is_tutorial():
		var shop_plain: Control = match_view.get("shop")
		if shop_plain != null:
			shop_plain.set("tutorial_block_entry", false)
			shop_plain.set("tutorial_allowed_slot", -1)
			shop_plain.set("tutorial_block_buy", false)
		return

	var phase: String = str(game.phase)
	var round_num: int = int(game.public.get("round", 0))
	var spinning: bool = bool(match_view.get("_initial_spin"))
	var presenting: bool = bool(match_view.get("_presenting_result"))
	var can_act: bool = game.can_act() and not spinning and not presenting
	var owns_defense: bool = game.special_card_count("defense") > 0

	var hand_fan: Control = match_view.get("hand_fan")
	var primary_button: Button = match_view.get("primary_button")
	var shop_node: Control = match_view.get("shop")
	var count_picker: Control = match_view.get("count_picker")
	var lives_picker: Control = match_view.get("lives_picker")
	var restart_button: Control = match_view.get("restart_button")
	var menu_button: Control = match_view.get("menu_button")
	var mode_badge: Label = match_view.get("mode_badge")

	if count_picker != null:
		count_picker.visible = false
	if lives_picker != null:
		lives_picker.visible = false
	if restart_button != null:
		restart_button.visible = false
	if menu_button != null:
		menu_button.visible = true
	if mode_badge != null:
		mode_badge.text = "♦ 演练模式"

	# 处于讲解拍（尚未切到操作拍）时，暂时锁定出牌与商店，防止误触
	var explain_lock: bool = is_explaining()

	if shop_node != null:
		var allow_shop_entry: bool = (not explain_lock) and phase == "choosing" and can_act and round_num == 3 and not owns_defense
		shop_node.set("tutorial_block_entry", not allow_shop_entry)
		shop_node.set("tutorial_allowed_slot", 0 if (round_num == 3 and not owns_defense) else -1)
		shop_node.set("tutorial_block_buy", not (round_num == 3 and not owns_defense))
		shop_node.call("_refresh_controls")
		shop_node.queue_redraw()

	if phase in ["ended", "aborted"] and primary_button != null:
		primary_button.text = "演练已完成"
		primary_button.disabled = true
		return

	if phase != "choosing" or not can_act:
		return

	if hand_fan != null:
		for child in hand_fan.get_children():
			if child is Button:
				var btn: Button = child
				var kind: String = str(btn.get("kind"))
				var val: int = int(btn.get("value"))
				var allow_card: bool = false
				if not explain_lock:
					match round_num:
						1:
							allow_card = kind == "play" and val == 1
						2:
							allow_card = false
						3:
							allow_card = owns_defense and kind == "defense"
						4:
							allow_card = kind == "play"
				btn.disabled = not allow_card

	if primary_button != null:
		var allow_pass: bool = (not explain_lock) and ((round_num == 2) or (round_num == 4))
		primary_button.disabled = not allow_pass

func _find_hand_card(match_view: Control, wanted_kind: String, wanted_value: int) -> Control:
	var hand_fan: Control = match_view.get("hand_fan")
	if hand_fan == null:
		return null
	for child in hand_fan.get_children():
		if child is Button:
			var kind: String = str(child.get("kind"))
			if kind != wanted_kind:
				continue
			if wanted_kind == "play" and int(child.get("value")) != wanted_value:
				continue
			return child
	return null

func _set_custom_target(rect: Rect2) -> void:
	_use_custom_rect = true
	_target_rect_custom = rect

func _wheel_dial_rect(match_view: Control, radius_mult: float) -> Rect2:
	var wheel: Control = match_view.get("wheel")
	if wheel == null:
		var v: Vector2 = _view_size()
		return Rect2(v * 0.5 - Vector2(140.0, 140.0), Vector2(280.0, 280.0))
	var center_local: Vector2 = wheel.call("table_center")
	var rad: float = float(wheel.call("table_radius")) * radius_mult
	var g_tl: Vector2 = wheel.get_global_transform_with_canvas() * (center_local - Vector2(rad, rad))
	var g_br: Vector2 = wheel.get_global_transform_with_canvas() * (center_local + Vector2(rad, rad))
	var inv: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var tl: Vector2 = inv * g_tl
	var br: Vector2 = inv * g_br
	return Rect2(tl, br - tl)

func _resolve_target_rect() -> Rect2:
	if _use_custom_rect and _target_rect_custom.size.x > 4.0:
		return _target_rect_custom
	if is_instance_valid(_target_control) and _target_control.is_visible_in_tree():
		var g_rect: Rect2 = _target_control.get_global_rect()
		if g_rect.size.x > 4.0 and g_rect.size.y > 4.0:
			var inv: Transform2D = get_global_transform_with_canvas().affine_inverse()
			var tl: Vector2 = inv * g_rect.position
			var br: Vector2 = inv * g_rect.end
			return Rect2(tl, br - tl)
	return Rect2()

func _view_size() -> Vector2:
	return size if (size.x > 100.0 and size.y > 100.0) else get_viewport_rect().size

func _process(delta: float) -> void:
	if not visible or _mode == OverlayMode.HIDDEN:
		return
	_pulse_time += delta
	_card_alpha = minf(1.0, _card_alpha + delta * 6.5)

	var desired: Rect2 = _resolve_target_rect()
	if desired.size.x > 4.0:
		if not _has_vis_rect:
			_vis_target_rect = desired
			_has_vis_rect = true
		else:
			var t: float = 1.0 - exp(-14.0 * delta)
			_vis_target_rect = Rect2(
				_vis_target_rect.position.lerp(desired.position, t),
				_vis_target_rect.size.lerp(desired.size, t)
			)
	else:
		_has_vis_rect = false

	_layout_controls()
	queue_redraw()

func _measure_body_height(text_str: String, width: float, font_size: int) -> float:
	if _ui_font == null:
		return 48.0
	var para := TextParagraph.new()
	para.width = maxf(80.0, width)
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.add_string(text_str, _ui_font, font_size)
	return para.get_size().y

func _compute_callout_size() -> Vector2:
	var view: Vector2 = _view_size()
	var w: float = clampf(view.x * 0.26, 286.0, 344.0)
	var body_h: float = _measure_body_height(_body, w - 34.0, 14)
	var bottom_pad: float = 64.0 if _mode == OverlayMode.EXPLAIN else 18.0
	var h: float = clampf(80.0 + body_h + bottom_pad, 128.0, 260.0)
	return Vector2(w, h)

func _compute_adjacent_card_rect(target: Rect2) -> Rect2:
	var view: Vector2 = _view_size()
	var cs: Vector2 = _compute_callout_size()
	var margin: float = 18.0
	var gap: float = 28.0
	if target.size.x < 4.0:
		return Rect2(Vector2(margin, 86.0), cs)

	var safe_bounds := Rect2(Vector2(margin, margin), view - Vector2(margin * 2.0, margin * 2.0))
	var focus_rect: Rect2 = target.grow(_target_pad + 4.0)

	for side: AnchorSide in _preferred_sides:
		var pos := Vector2.ZERO
		match side:
			AnchorSide.RIGHT:
				pos = Vector2(
					focus_rect.end.x + gap,
					clampf(focus_rect.get_center().y - cs.y * 0.5, safe_bounds.position.y, safe_bounds.end.y - cs.y)
				)
			AnchorSide.LEFT:
				pos = Vector2(
					focus_rect.position.x - cs.x - gap,
					clampf(focus_rect.get_center().y - cs.y * 0.5, safe_bounds.position.y, safe_bounds.end.y - cs.y)
				)
			AnchorSide.ABOVE:
				pos = Vector2(
					clampf(focus_rect.get_center().x - cs.x * 0.5, safe_bounds.position.x, safe_bounds.end.x - cs.x),
					focus_rect.position.y - cs.y - gap
				)
			AnchorSide.BELOW:
				pos = Vector2(
					clampf(focus_rect.get_center().x - cs.x * 0.5, safe_bounds.position.x, safe_bounds.end.x - cs.x),
					focus_rect.end.y + gap
				)
		var cand := Rect2(pos, cs)
		if safe_bounds.encloses(cand) and not cand.intersects(focus_rect):
			return cand

	# 窄屏兜底：自动夹在视口安全区内，尽量远离目标中心
	var fallback_x: float = safe_bounds.position.x if focus_rect.get_center().x > view.x * 0.5 else (safe_bounds.end.x - cs.x)
	var fallback_y: float = safe_bounds.position.y + 66.0 if focus_rect.get_center().y > view.y * 0.5 else (safe_bounds.end.y - cs.y)
	return Rect2(Vector2(fallback_x, fallback_y), cs)

func _compute_modal_rect() -> Rect2:
	var view: Vector2 = _view_size()
	var w: float = clampf(view.x - 56.0, 380.0, 592.0)
	var h: float = clampf(view.y - 120.0, 340.0, 424.0)
	return Rect2(Vector2((view.x - w) * 0.5, (view.y - h) * 0.5 + 16.0), Vector2(w, h))

func _layout_controls() -> void:
	if _ui_font == null:
		_ui_font = get_theme_default_font()

	if _mode == OverlayMode.COMPLETE_MODAL:
		_card_rect_cache = _compute_modal_rect()
		_modal_blocker.position = _card_rect_cache.position
		_modal_blocker.size = _card_rect_cache.size
		var bw: float = minf(360.0, _card_rect_cache.size.x - 56.0)
		_menu_btn.position = Vector2(_card_rect_cache.get_center().x - bw * 0.5, _card_rect_cache.end.y - 102.0)
		_menu_btn.size = Vector2(bw, 82.0)
	elif _mode in [OverlayMode.EXPLAIN, OverlayMode.ACTION]:
		var t_rect: Rect2 = _vis_target_rect if _has_vis_rect else _resolve_target_rect()
		_card_rect_cache = _compute_adjacent_card_rect(t_rect)
		if _continue_btn.visible:
			var btn_w: float = clampf(_card_rect_cache.size.x * 0.58, 150.0, 210.0)
			_continue_btn.position = Vector2(_card_rect_cache.end.x - btn_w - 14.0, _card_rect_cache.end.y - 50.0)
			_continue_btn.size = Vector2(btn_w, 38.0)
			_continue_btn.modulate.a = _card_alpha

func _draw() -> void:
	if not visible or _mode == OverlayMode.HIDDEN:
		return
	if _ui_font == null:
		_ui_font = get_theme_default_font()
	if _ui_font == null:
		return

	var view: Vector2 = _view_size()
	var t_rect: Rect2 = _vis_target_rect if _has_vis_rect else _resolve_target_rect()

	if _mode == OverlayMode.COMPLETE_MODAL:
		_draw_complete_modal(_card_rect_cache, view)
		if t_rect.size.x > 4.0:
			_draw_spotlight_frame(t_rect, _target_badge)
		return

	# 1. 讲解拍：四边镂空压暗，只把目标区域高亮留在视野中央
	if _mode == OverlayMode.EXPLAIN:
		if t_rect.size.x > 4.0:
			_draw_cutout_scrim(view, t_rect.grow(_target_pad + 3.0), Color(Ink.INK, 0.44 * _card_alpha))
		else:
			draw_rect(Rect2(Vector2.ZERO, view), Color(Ink.INK, 0.34 * _card_alpha), true)

	# 2. 目标高亮框 + 贴身旁白卡 + 手绘引线
	if t_rect.size.x > 4.0:
		_draw_spotlight_frame(t_rect, _target_badge)
		_draw_leader_line(_card_rect_cache, t_rect.grow(_target_pad + 3.0))

	_draw_callout_card(_card_rect_cache)

func _draw_cutout_scrim(view: Vector2, hole: Rect2, col: Color) -> void:
	var h := hole.intersection(Rect2(Vector2.ZERO, view))
	if h.size.x <= 1.0 or h.size.y <= 1.0:
		draw_rect(Rect2(Vector2.ZERO, view), col, true)
		return
	# 上 / 下 / 左 / 右 4 块拼接，精准镂空目标区域
	draw_rect(Rect2(0.0, 0.0, view.x, h.position.y), col, true)
	draw_rect(Rect2(0.0, h.end.y, view.x, view.y - h.end.y), col, true)
	draw_rect(Rect2(0.0, h.position.y, h.position.x, h.size.y), col, true)
	draw_rect(Rect2(h.end.x, h.position.y, view.x - h.end.x, h.size.y), col, true)

func _draw_leader_line(card: Rect2, focus: Rect2) -> void:
	var c_center: Vector2 = card.get_center()
	var f_center: Vector2 = focus.get_center()
	var start: Vector2 = _rect_edge_point(card, f_center)
	var finish: Vector2 = _rect_edge_point(focus, c_center)
	if start.distance_to(finish) < 6.0:
		return
	var a: float = _card_alpha
	Ink.draw_pen_line(self, start, finish, Color(Ink.INK, 0.85 * a), 2.2, 601, 0.7, 0.0)
	Ink.draw_pen_line(self, start, finish, Color(Ink.CRIMSON, a), 1.4, 607, 0.35, 0.0)
	Ink.draw_diamond(self, finish, 5.5, 5.5, Color(Ink.CRIMSON, a), true)
	Ink.draw_diamond(self, finish, 2.2, 2.2, Color(Ink.PAPER_CARD, a), true)
	draw_circle(start, 3.2, Color(Ink.INK, a))

func _rect_edge_point(rect: Rect2, toward: Vector2) -> Vector2:
	var c: Vector2 = rect.get_center()
	var d: Vector2 = toward - c
	if d.length_squared() < 0.001:
		return c
	var half: Vector2 = rect.size * 0.5
	var sx: float = absf(d.x) / maxf(1.0, half.x)
	var sy: float = absf(d.y) / maxf(1.0, half.y)
	var scale: float = maxf(sx, sy)
	return c + d / maxf(0.001, scale)

func _draw_callout_card(card: Rect2) -> void:
	var a: float = _card_alpha
	var lift: float = (1.0 - a) * 8.0
	var r := Rect2(card.position + Vector2(0.0, lift), card.size)

	Ink.draw_hatch_shadow(self, r, Vector2(6.0, 7.0), Color(Ink.INK, 0.32 * a), 4.6)
	Ink.draw_pen_rect(self, r, Color(Ink.PAPER_CARD, 0.98 * a), Color(Ink.INK, a), 2.2, 613, 0.75, 1.8, true)

	# 顶部精简黑墨条 + 朱红细边
	var strip := PackedVector2Array([
		r.position + Vector2(5.0, 5.0),
		Vector2(r.end.x - 5.0, r.position.y + 5.0),
		Vector2(r.end.x - 5.0, r.position.y + 27.0),
		r.position + Vector2(5.0, 30.0)
	])
	draw_colored_polygon(strip, Color(Ink.INK, a))
	draw_line(
		r.position + Vector2(5.0, 32.5),
		Vector2(r.end.x - 5.0, r.position.y + 29.5),
		Color(Ink.CRIMSON, a), 2.0, true
	)
	draw_string(_mono_font, r.position + Vector2(14.0, 21.0), _eyebrow,
		HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28.0, 10, Color(Ink.PAPER_CARD, a))

	# 标题
	draw_string(_ui_font, r.position + Vector2(16.0, 56.0), _title,
		HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 32.0, 17, Color(Ink.INK, a))

	# 正文
	var para := TextParagraph.new()
	para.width = r.size.x - 32.0
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.add_string(_body, _ui_font, 14)
	para.draw(get_canvas_item(), r.position + Vector2(16.0, 66.0), Color(Ink.INK_SOFT, a))

	# 讲解拍左下角提示
	if _mode == OverlayMode.EXPLAIN:
		draw_string(_mono_font, Vector2(r.position.x + 16.0, r.end.y - 24.0), "点击任意处继续",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Ink.INK_SOFT, 0.72 * a))

	# 印章（放在卡片右上角条外侧，不压正文）
	if not _stamp_text.is_empty():
		Ink.draw_rubber_stamp(self, Vector2(r.end.x - 48.0, r.position.y + 18.0),
			_stamp_text, _ui_font, 11, Color(Ink.CRIMSON, 0.94 * a), -9.0, 631, Color(Ink.PAPER_CARD, 0.96 * a))

func _draw_spotlight_frame(rect: Rect2, badge_text: String) -> void:
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 5.0)
	var expand: float = _target_pad + pulse * 4.0
	var r: Rect2 = rect.grow(expand)

	draw_rect(r, Color(Ink.CRIMSON, 0.06 + 0.04 * pulse), true)
	draw_rect(r, Color(Ink.CRIMSON, 0.70 + 0.30 * pulse), false, 2.2)

	var arm: float = minf(18.0, minf(r.size.x, r.size.y) * 0.30)
	var corners: Array[PackedVector2Array] = [
		PackedVector2Array([r.position + Vector2(0.0, arm), r.position, r.position + Vector2(arm, 0.0)]),
		PackedVector2Array([Vector2(r.end.x - arm, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + arm)]),
		PackedVector2Array([Vector2(r.end.x, r.end.y - arm), r.end, Vector2(r.end.x - arm, r.end.y)]),
		PackedVector2Array([Vector2(r.position.x + arm, r.end.y), Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.end.y - arm)])
	]
	for corner: PackedVector2Array in corners:
		draw_polyline(corner, Ink.CRIMSON, 3.6, true)

	if badge_text.is_empty():
		return

	var view_w: float = _view_size().x
	var font_sz: int = 12
	var label_w: float = _ui_font.get_string_size(badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x + 20.0
	var label_h: float = 26.0
	var bounce: float = sin(_pulse_time * 5.0) * 3.5
	var place_below: bool = r.position.y < 86.0
	# 如果卡片就在目标上方，把小标签放到目标下方避免撞车
	if _mode != OverlayMode.COMPLETE_MODAL and _card_rect_cache.end.y <= r.position.y + 8.0:
		place_below = true
	if r.end.y + label_h + 18.0 > _view_size().y:
		place_below = false

	var tag_x: float = clampf(r.get_center().x - label_w * 0.5, 16.0, view_w - label_w - 16.0)
	var tag_y: float = (r.end.y + 12.0 + bounce) if place_below else (r.position.y - label_h - 12.0 - bounce)
	var tag_rect := Rect2(Vector2(tag_x, tag_y), Vector2(label_w, label_h))
	if _mode != OverlayMode.COMPLETE_MODAL and tag_rect.intersects(_card_rect_cache):
		return

	draw_rect(Rect2(tag_rect.position + Vector2(3.0, 3.0), tag_rect.size), Ink.INK, true)
	draw_rect(tag_rect, Ink.CRIMSON, true)
	draw_rect(tag_rect, Ink.INK, false, 1.6)
	Ink.draw_centered_text(self, _ui_font, badge_text, tag_rect.get_center(), font_sz, Ink.PAPER_CARD)

func _draw_complete_modal(card: Rect2, view: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, view), Color(Ink.INK, 0.38), true)

	Ink.draw_hatch_shadow(self, card, Vector2(10.0, 12.0), Color(Ink.INK, 0.42), 5.2)
	Ink.draw_pen_rect(self, card, Ink.PAPER_CARD, Ink.INK, 2.5, 563, 0.9, 2.2, true)

	var band := PackedVector2Array([
		card.position + Vector2(6.0, 6.0),
		Vector2(card.end.x - 6.0, card.position.y + 6.0),
		Vector2(card.end.x - 6.0, card.position.y + 42.0),
		card.position + Vector2(6.0, 48.0)
	])
	draw_colored_polygon(band, Ink.INK)
	draw_line(
		card.position + Vector2(6.0, 51.0),
		Vector2(card.end.x - 6.0, card.position.y + 45.0),
		Ink.CRIMSON, 2.4, true
	)
	draw_string(_mono_font, card.position + Vector2(22.0, 30.0), _eyebrow,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Ink.PAPER_CARD)

	draw_string(_ui_font, card.position + Vector2(28.0, 92.0), _title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Ink.INK)

	Ink.draw_rubber_stamp(self, Vector2(card.end.x - 78.0, card.position.y + 84.0),
		_stamp_text, _ui_font, 15, Ink.CRIMSON, -11.0, 571, Color(Ink.PAPER_CARD, 0.96))

	Ink.draw_pen_line(self,
		card.position + Vector2(26.0, 108.0),
		Vector2(card.end.x - 26.0, card.position.y + 108.0),
		Ink.RULE, 1.1, 577, 0.5, 0.0)

	var takeaways: Array[String] = [
		"出牌与位移：每轮可出 +1 / −1 或不出牌，全场牌面总和决定指针移动格数。",
		"轮盘淘汰：经典模式下指针落点扣减 1 点生命，归零离席，留到最后者胜。",
		"筹码来源：出牌可按步数获利（10r/格），并瓜分被淘汰对手留下的全部筹码。",
		"暗市翻盘：随时可用筹码购入防御卡、变化卡或超级卡，私密藏牌扭转危局。"
	]
	var y_cursor: float = card.position.y + 132.0
	for line_text: String in takeaways:
		Ink.draw_diamond(self, Vector2(card.position.x + 34.0, y_cursor - 4.0), 4.0, 4.0, Ink.CRIMSON, true)
		draw_string(_ui_font, Vector2(card.position.x + 48.0, y_cursor), line_text,
			HORIZONTAL_ALIGNMENT_LEFT, card.size.x - 74.0, 13, Ink.INK)
		y_cursor += 28.0

	Ink.draw_pen_line(self,
		Vector2(card.position.x + 26.0, y_cursor + 4.0),
		Vector2(card.end.x - 26.0, y_cursor + 4.0),
		Ink.RULE, 1.0, 587, 0.4, 0.0)

	var para := TextParagraph.new()
	para.width = card.size.x - 56.0
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.add_string(_body, _ui_font, 14)
	para.draw(get_canvas_item(), Vector2(card.position.x + 28.0, y_cursor + 16.0), Ink.INK_SOFT)

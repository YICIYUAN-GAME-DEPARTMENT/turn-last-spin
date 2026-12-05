extends Control
## 每台电脑首次启动时弹出的冷战讽刺漫画风“新任代表入职演练”询问弹窗

signal accepted
signal skipped

const Ink = preload("res://scripts/ui/editorial_ink.gd")
const CutRibbonButton = preload("res://scripts/ui/cut_ribbon_button.gd")
const CJK_SANS = preload("res://ui/fonts/cjk_sans.tres")
const CJK_SERIF = preload("res://ui/fonts/cjk_serif.tres")

const CARD_SIZE := Vector2(660.0, 444.0)

var _mono_font: SystemFont
var _serif_font: SystemFont
var _italic_serif: SystemFont
var _ui_font: Font
var _accept_btn: Button
var _skip_btn: Button
var _open_progress: float = 0.0:
	set(v):
		_open_progress = v
		_layout_buttons()
		queue_redraw()
var _anim: Tween
var _closing: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 45
	visible = false

	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(["Courier New", "Cascadia Mono", "Consolas", "monospace"])
	_mono_font.font_weight = 700
	_mono_font.fallbacks = Array([CJK_SANS], TYPE_OBJECT, &"Font", null)

	_serif_font = SystemFont.new()
	_serif_font.font_names = PackedStringArray(["Georgia", "Bodoni MT", "Times New Roman", "serif"])
	_serif_font.font_weight = 700
	_serif_font.fallbacks = Array([CJK_SERIF], TYPE_OBJECT, &"Font", null)

	_italic_serif = SystemFont.new()
	_italic_serif.font_names = PackedStringArray(["Georgia", "Cambria", "serif"])
	_italic_serif.font_weight = 700
	_italic_serif.font_italic = true
	_italic_serif.fallbacks = Array([CJK_SERIF], TYPE_OBJECT, &"Font", null)

	_ui_font = get_theme_default_font()

	_accept_btn = CutRibbonButton.new()
	_accept_btn.cut_style = CutRibbonButton.CutStyle.POINT_RIGHT
	_accept_btn.title_text = "参加机密演练"
	_accept_btn.english_tag = "BRIEFING"
	_accept_btn.detail = "4 回合实战带练，手把手学会出牌、赚筹码与防淘汰"
	_accept_btn.selected = true
	_accept_btn.mono_font = _mono_font
	_accept_btn.pressed.connect(_on_accept)
	add_child(_accept_btn)

	_skip_btn = CutRibbonButton.new()
	_skip_btn.cut_style = CutRibbonButton.CutStyle.POINT_LEFT
	_skip_btn.title_text = "直接入席"
	_skip_btn.english_tag = "SKIP"
	_skip_btn.detail = "我已熟读外交议程，直接进入主菜单"
	_skip_btn.mono_font = _mono_font
	_skip_btn.pressed.connect(_on_skip)
	add_child(_skip_btn)

	resized.connect(_layout_buttons)

func open_prompt() -> void:
	_closing = false
	visible = true
	_open_progress = 0.0
	_layout_buttons()
	if _anim != null and _anim.is_valid():
		_anim.kill()
	_anim = create_tween()
	_anim.tween_property(self, "_open_progress", 1.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_anim.finished.connect(func() -> void:
		if visible and not _closing and is_instance_valid(_accept_btn):
			_accept_btn.grab_focus())

func close_prompt(callback: Callable = Callable()) -> void:
	if _closing:
		return
	_closing = true
	if _anim != null and _anim.is_valid():
		_anim.kill()
	_anim = create_tween()
	_anim.tween_property(self, "_open_progress", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_anim.finished.connect(func() -> void:
		visible = false
		_closing = false
		if callback.is_valid():
			callback.call())

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _closing:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_on_skip()

func _on_accept() -> void:
	if _closing:
		return
	close_prompt(func() -> void: accepted.emit())

func _on_skip() -> void:
	if _closing:
		return
	close_prompt(func() -> void: skipped.emit())

func _card_rect() -> Rect2:
	var view: Vector2 = size if (size.x > 100.0 and size.y > 100.0) else get_viewport_rect().size
	var w: float = clampf(view.x - 48.0, 360.0, CARD_SIZE.x)
	var h: float = clampf(view.y - 56.0, 320.0, CARD_SIZE.y)
	var lift: float = (1.0 - _open_progress) * 24.0
	return Rect2((view - Vector2(w, h)) * 0.5 + Vector2(0.0, lift), Vector2(w, h))

func _layout_buttons() -> void:
	if not is_instance_valid(_accept_btn) or not is_instance_valid(_skip_btn):
		return
	var card: Rect2 = _card_rect()
	var alpha: float = smoothstep(0.15, 0.85, _open_progress)
	var pad_x: float = 28.0
	var gap: float = 18.0
	var btn_w: float = (card.size.x - pad_x * 2.0 - gap) * 0.5
	var btn_h: float = 96.0
	var btn_y: float = card.end.y - btn_h - 46.0

	_accept_btn.position = Vector2(card.position.x + pad_x, btn_y)
	_accept_btn.size = Vector2(btn_w, btn_h)
	_accept_btn.modulate.a = alpha

	_skip_btn.position = Vector2(card.position.x + pad_x + btn_w + gap, btn_y)
	_skip_btn.size = Vector2(btn_w, btn_h)
	_skip_btn.modulate.a = alpha

func _draw() -> void:
	if not visible or _open_progress <= 0.005:
		return
	if _ui_font == null:
		_ui_font = get_theme_default_font()
	if _ui_font == null:
		return

	var a: float = clampf(_open_progress, 0.0, 1.0)
	var view: Vector2 = size if (size.x > 100.0 and size.y > 100.0) else get_viewport_rect().size
	# 1. 报刊墨灰压暗遮罩
	draw_rect(Rect2(Vector2.ZERO, view), Color(Ink.INK, 0.56 * a), true)

	# 2. 居中的手裁机密文件卡片
	var card: Rect2 = _card_rect()
	Ink.draw_hatch_shadow(self, card, Vector2(10.0, 12.0), Color(Ink.INK, 0.42 * a), 5.2)
	Ink.draw_pen_rect(self, card, Color(Ink.PAPER_CARD, a), Color(Ink.INK, a), 2.5, 401, 0.9, 2.2, true)

	# 3. 顶部斜切黑墨报头带（呼应 ModeMenu & RoomSettingsPage）
	var band := PackedVector2Array([
		card.position + Vector2(6.0, 6.0),
		Vector2(card.end.x - 6.0, card.position.y + 6.0),
		Vector2(card.end.x - 6.0, card.position.y + 42.0),
		card.position + Vector2(6.0, 48.0)
	])
	draw_colored_polygon(band, Color(Ink.INK, a))
	draw_line(
		card.position + Vector2(6.0, 51.0),
		Vector2(card.end.x - 6.0, card.position.y + 45.0),
		Color(Ink.CRIMSON, a), 2.4, true
	)
	draw_string(_mono_font, card.position + Vector2(22.0, 31.0),
		"CONFIDENTIAL  //  DOSSIER 00  ·  NEW DELEGATE BRIEFING",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Ink.PAPER_CARD, a))

	# 4. 左侧小徽章（手绘迷你冷战轮盘 + 朱红指针）
	var badge_center := Vector2(card.position.x + 68.0, card.position.y + 118.0)
	_draw_mini_emblem(badge_center, a)

	# 5. 标题与冷战黑色幽默导语
	var text_x: float = card.position.x + 124.0
	draw_string(_ui_font, Vector2(text_x, card.position.y + 106.0),
		"新任代表，先领一份保命手册？",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(Ink.INK, a))
	draw_string(_italic_serif, Vector2(text_x, card.position.y + 132.0),
		"♦  FIRST-LAUNCH PROTOCOL  ·  四回合全受控模拟演练",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Ink.CRIMSON, a))

	Ink.draw_pen_line(self,
		Vector2(card.position.x + 26.0, card.position.y + 162.0),
		Vector2(card.end.x - 26.0, card.position.y + 162.0),
		Color(Ink.RULE, a), 1.1, 409, 0.5, 0.0)

	var body := "委员会检测到这台终端首次入席。是否花一分钟与三位「极其配合」的自动代表来一局模拟会议？"
	var para := TextParagraph.new()
	para.width = card.size.x - 58.0
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.add_string(body, _ui_font, 15)
	para.draw(get_canvas_item(), Vector2(card.position.x + 29.0, card.position.y + 178.0), Color(Ink.INK, a))

	# 6. 右上角倾斜朱红公章
	Ink.draw_rubber_stamp(self, Vector2(card.end.x - 74.0, card.position.y + 74.0),
		"首次入席", _ui_font, 14, Color(Ink.CRIMSON, 0.92 * a), -11.0, 419, Color(Ink.PAPER_CARD, 0.95 * a))

	# 7. 底部极细打字机备注
	var foot := "演练不设倒计时 · 随时可返回主菜单"
	Ink.draw_centered_text(self, _mono_font, foot,
		Vector2(card.get_center().x, card.end.y - 20.0), 11, Color(Ink.INK_SOFT, 0.85 * a))

func _draw_mini_emblem(center: Vector2, a: float) -> void:
	var r: float = 34.0
	draw_circle(center, r, Color(Ink.PAPER, a))
	draw_arc(center, r, 0.0, TAU, 36, Color(Ink.INK, a), 2.1, true)
	draw_arc(center, r - 6.0, 0.0, TAU, 32, Color(Ink.INK, 0.35 * a), 1.0, true)
	for i in range(4):
		var ang: float = -PI * 0.5 + TAU * float(i) / 4.0
		var dot_pos: Vector2 = center + Vector2.from_angle(ang) * (r - 12.0)
		var dot_col: Color = Color(Ink.CRIMSON, a) if i == 1 else Color(Ink.INK, a)
		Ink.draw_diamond(self, dot_pos, 3.6, 3.6, dot_col, true)
	var tip: Vector2 = center + Vector2.from_angle(-0.55) * (r - 5.0)
	var tail: Vector2 = center - Vector2.from_angle(-0.55) * 10.0
	var perp: Vector2 = Vector2.from_angle(-0.55 + PI * 0.5) * 3.8
	draw_colored_polygon(PackedVector2Array([tip, center + perp, tail, center - perp]), Color(Ink.CRIMSON, a))
	draw_circle(center, 4.2, Color(Ink.INK, a))
	draw_circle(center, 2.0, Color(Ink.PAPER_CARD, a))

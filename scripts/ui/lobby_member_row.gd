@tool
extends Control
## 房间大厅的单个成员档案行（支持浅色纸面与联机暗底两种反色形态）

const Ink = preload("res://scripts/ui/editorial_ink.gd")
const AvatarArt = preload("res://scripts/ui/avatar_art.gd")
const OWNER_GOLD := Color("e8bd55")
const OWNER_GOLD_LIGHT := Color("a67414")

@export var dark_surface: bool = false

var member_id: int = 1
var member_name: String = "a"
var is_local: bool = false
var is_owner: bool = false
var is_ready: bool = false
var is_online: bool = true
var seat_number: int = 1
var avatar_index: int = 0

func _ready() -> void:
	custom_minimum_size = Vector2(0, 60 if dark_surface else 66)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resized.connect(queue_redraw)

func setup(p_seat: int, data: Dictionary, local_id: int, owner_id: int, p_dark: bool = false, p_avatar_index: int = -1) -> void:
	dark_surface = p_dark
	custom_minimum_size = Vector2(0, 60 if dark_surface else 66)
	seat_number = p_seat
	member_id = int(data.get("id", 0))
	member_name = str(data.get("name", "?"))
	is_local = member_id == local_id
	is_owner = member_id == owner_id and owner_id != 0
	is_ready = bool(data.get("ready", false))
	is_online = bool(data.get("online", true))
	avatar_index = p_avatar_index if p_avatar_index >= 0 else AvatarArt.avatar_index_for(member_id)
	queue_redraw()

func _draw() -> void:
	if size.x < 100.0 or size.y < 28.0:
		return
	var font: Font = get_theme_default_font()
	if dark_surface:
		_draw_dark(font)
	else:
		_draw_light(font)

func _draw_dark(font: Font) -> void:
	var alpha: float = 0.45 if not is_online else 1.0
	var primary := Color(Ink.PAPER_CARD, alpha)
	var muted := Color("a8a094", alpha)
	var accent := Color(Ink.CRIMSON, alpha)
	var gold := Color(OWNER_GOLD, alpha)

	# 暗底档案卡片：本人/房主柔和提亮，普通席位带极浅纸面底与细框线，层次清晰
	var card_rect := Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
	var fill_col := Color(Ink.PAPER_CARD, 0.045)
	var border_col := Color(Ink.PAPER_CARD, 0.12)
	if is_local:
		fill_col = Color(Ink.PAPER_CARD, 0.115)
		border_col = Color(Ink.PAPER_CARD, 0.22)
	elif is_owner and is_online:
		fill_col = Color(OWNER_GOLD, 0.08)
		border_col = Color(OWNER_GOLD, 0.24)
	draw_rect(card_rect, fill_col, true)
	draw_rect(card_rect, border_col, false, 1.0)
	if is_local:
		draw_rect(Rect2(Vector2(1.0, 1.0), Vector2(3.5, size.y - 2.0)), accent, true)
	elif is_owner and is_online:
		draw_rect(Rect2(Vector2(1.0, 1.0), Vector2(3.5, size.y - 2.0)), gold, true)

	var cy: float = size.y * 0.5
	if font != null:
		Ink.draw_centered_text(self, font, "%02d" % seat_number, Vector2(18.0, cy), 12,
			gold if (is_owner and is_online) else muted)

	# 手绘水彩头像（成员自带暗红手绘框，房主自带鎏金手绘框）
	var avatar_c := Vector2(56.0, cy)
	AvatarArt.draw_avatar(self, avatar_c, 23.0, avatar_index, is_owner, not is_online)

	if font != null:
		var text_x: float = 90.0
		var display_name: String = member_name + ("  (你)" if is_local else "")
		draw_string(font, Vector2(text_x, cy - 2.0), display_name, HORIZONTAL_ALIGNMENT_LEFT,
			maxf(60.0, size.x - 184.0), 16, primary)

		var sub_parts: Array[String] = []
		if is_owner:
			sub_parts.append("♦ 房主")
		else:
			sub_parts.append("圆桌代表")
		if not is_online:
			sub_parts.append("离线")
		draw_string(font, Vector2(text_x, cy + 16.0), " · ".join(sub_parts),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, gold if (is_owner and is_online) else muted)

		var stamp_c := Vector2(size.x - 48.0, cy)
		if not is_online:
			Ink.draw_rubber_stamp(self, stamp_c, "离 线", font, 10, Color(muted, 0.72), -4.0, member_id + 90)
		elif is_ready:
			Ink.draw_rubber_stamp(self, stamp_c, "已就绪", font, 11, Ink.CRIMSON, -5.0, member_id + 40, Color(Ink.CRIMSON, 0.18))
		else:
			Ink.draw_rubber_stamp(self, stamp_c, "未准备", font, 10, muted, 2.0, member_id + 70)

func _draw_light(font: Font) -> void:
	var rect := Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
	var bg := Ink.PAPER_TINT if not is_online else (Color("f7f2e5") if is_local else Ink.PAPER_CARD)
	var border := Color(Ink.INK, 0.35) if not is_online else Ink.INK
	Ink.draw_pen_rect(self, rect, bg, border, 1.6 if is_local else 1.25, member_id * 19 + 5, 0.75, 1.4, false)

	if font != null:
		Ink.draw_centered_text(self, font, "%02d" % seat_number, Vector2(22.0, size.y * 0.5), 13, Ink.INK_SOFT)

	AvatarArt.draw_avatar(self, Vector2(60.0, size.y * 0.5), 25.0, avatar_index, is_owner, not is_online)

	if font != null:
		var text_x: float = 96.0
		var name_color := Color(Ink.INK, 0.45) if not is_online else Ink.INK
		var display_name := member_name + ("  (你)" if is_local else "")
		var baseline_top := size.y * 0.5 - 2.0
		draw_string(font, Vector2(text_x, baseline_top), display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, name_color)

		var tags: Array[String] = ["♦ 会议主持（房主）" if is_owner else "圆桌代表"]
		if not is_online:
			tags.append("连接中断 · 离线")
		var sub_color := OWNER_GOLD_LIGHT if (is_owner and is_online) else Ink.INK_SOFT
		draw_string(font, Vector2(text_x, baseline_top + 18.0), "  ·  ".join(tags),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sub_color)

		var stamp_center := Vector2(size.x - 66.0, size.y * 0.5)
		if not is_online:
			Ink.draw_rubber_stamp(self, stamp_center, "离 线", font, 12, Color(Ink.INK_SOFT, 0.65), -4.0, member_id + 90)
		elif is_ready:
			Ink.draw_rubber_stamp(self, stamp_center, "已就绪", font, 13, Ink.CRIMSON, -5.0, member_id + 40, Color(Ink.CRIMSON, 0.06))
		else:
			Ink.draw_rubber_stamp(self, stamp_center, "未准备", font, 12, Ink.INK_SOFT, 2.0, member_id + 70)

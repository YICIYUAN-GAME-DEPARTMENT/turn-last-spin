@tool
extends Control
## 固定正俯视角的冷战构成主义圆桌轮盘：
## 贴合卡面 / Loading Logo / 游戏 Logo 的炭黑剪纸几何、暗漆红枯笔双轨折线与鎏金飞白语言，
## 并为「经典模式（冷战裁决仪）」与「贪婪模式（暗市金库盘）」提供鲜明的材质、配色与仪表区分。

signal peg_crossed(speed_ratio: float)

const Ink = preload("res://scripts/ui/editorial_ink.gd")
const CardArt = preload("res://scripts/ui/card_art.gd")
const Rules = preload("res://scripts/core/game_rules.gd")

const DECK_SIZE := Vector2(40.0, 62.0)

# 美术参考规范色板（取自卡面、Loading Logo 与 TURN LAST SPIN Logo）
const CHARCOAL := Color("363636")
const CHARCOAL_DEEP := Color("242322")
const SLATE_MID := Color("7d7c79")
const SILVER_PAPER := Color("e4e2dc")
const FACE_PAPER := Color("ece6d7")
const TABLE_FILL_A := Color("f8f5ee")
const TABLE_FILL_B := Color("eee9dc")
const OXBLOOD := Color("8b1a10")
const OXBLOOD_DEEP := Color("5e100a")
const BLADE_WHITE := Color("fbfaf7")
const GOLD_BRIGHT := Color("f2cf58")
const GOLD_MID := Color("d6a22c")
const GOLD_DEEP := Color("8f6614")

# 贪婪模式专属暗金盘面色板
const GREED_DISC_A := Color("2e2d2b")
const GREED_DISC_B := Color("393734")
const GREED_BEZEL := Color("262422")
const GREED_HIT := Color("7a1811")

var seats: Array = []
var local_player_id: int = 0
var front_index: int = 0
var start_index: int = -1
var target_index: int = -1
var center_caption: String = ""
var center_steps: String = "—"

var game_mode: int = Rules.Mode.CLASSIC:
	set(value):
		if game_mode != value:
			game_mode = value
			queue_redraw()
var greed_pool: int = 0:
	set(value):
		if greed_pool != value:
			greed_pool = value
			queue_redraw()
var greed_target: int = 1000:
	set(value):
		if greed_target != value:
			greed_target = value
			queue_redraw()

var counted_card := Vector2i(-1, -1):
	set(value):
		counted_card = value
		queue_redraw()
var countdown_seconds: int = -1:
	set(value):
		if countdown_seconds != value:
			countdown_seconds = value
			queue_redraw()
var countdown_ratio: float = 0.0:
	set(value):
		if not is_equal_approx(countdown_ratio, value):
			countdown_ratio = value
			queue_redraw()
var needle_angle: float = PI * 0.5:
	set(value):
		var delta_ang: float = value - needle_angle
		var abs_delta: float = absf(delta_ang)
		if abs_delta > 0.002 and abs_delta < 2.2:
			_spin_dir = 1.0 if delta_ang >= 0.0 else -1.0
			_spin_trail = clampf(_spin_trail + abs_delta * 2.4, 0.0, 1.0)
			if not Engine.is_editor_hint() and seats.size() >= 2:
				var step: float = TAU / float(seats.size())
				var sector: int = floori((value - PI * 0.5 + step * 0.5) / step)
				if _last_peg_sector != -99999 and sector != _last_peg_sector:
					var now_ms: int = Time.get_ticks_msec()
					var dt_s: float = maxf(0.012, float(now_ms - _last_angle_msec) / 1000.0)
					var speed_ratio: float = clampf((abs_delta / dt_s) / 9.5, 0.0, 1.0)
					peg_crossed.emit(speed_ratio)
				_last_peg_sector = sector
				_last_angle_msec = Time.get_ticks_msec()
		elif abs_delta >= 2.2:
			if seats.size() >= 2:
				var step_reset: float = TAU / float(seats.size())
				_last_peg_sector = floori((value - PI * 0.5 + step_reset * 0.5) / step_reset)
			else:
				_last_peg_sector = -99999
		needle_angle = value
		queue_redraw()
var deal_progress: float = 1.0:
	set(value):
		deal_progress = value
		queue_redraw()
var play_progress: float = 1.0:
	set(value):
		play_progress = value
		queue_redraw()
var number_scale: float = 1.0:
	set(value):
		number_scale = value
		queue_redraw()
var showing_actions: bool = false
var hit_defended: bool = false
var table_cards: Dictionary = {}:
	set(value):
		table_cards = value
		queue_redraw()
var confirmed_ids: Array = []:
	set(value):
		confirmed_ids = value
		queue_redraw()
var self_deals: Array = []:
	set(value):
		self_deals = value
		queue_redraw()

var _placements: Dictionary = {}
var _opponent_deals: Array[Dictionary] = []
var _seat_plate_rects: Dictionary = {}
var _hovered_seat_id: int = -1
var _boil_timer: float = 0.0
var _boil_frame: int = 0
var _spin_trail: float = 0.0
var _spin_dir: float = 1.0
var _last_peg_sector: int = -99999
var _last_angle_msec: int = 0
var _ui_font: Font

@export var display_font: Font
@export var mono_font: Font
@export_range(2, 12, 1) var preview_players: int = 6:
	set(number):
		preview_players = number
		if Engine.is_editor_hint() and is_node_ready():
			_editor_preview()
@export_enum("Classic:1", "Greed:2") var preview_mode: int = Rules.Mode.CLASSIC:
	set(mode_val):
		preview_mode = mode_val
		game_mode = mode_val
		if Engine.is_editor_hint() and is_node_ready():
			_editor_preview()

func _ready() -> void:
	_ui_font = get_theme_default_font()
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(queue_redraw)
	if Engine.is_editor_hint():
		_editor_preview()

func _is_greed() -> bool:
	return game_mode == Rules.Mode.GREED

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var dirty: bool = false
	if _spin_trail > 0.005:
		_spin_trail = maxf(0.0, _spin_trail - delta * 3.4)
		dirty = true
	# 克制的 3fps 漫画抖动帧，仅用于命中冷汗线 / 紧急倒计时
	if target_index >= 0 or (countdown_seconds >= 0 and countdown_seconds <= 5):
		_boil_timer += delta
		if _boil_timer >= 0.28:
			_boil_timer = 0.0
			_boil_frame = (_boil_frame + 1) % 3
			dirty = true
	if dirty:
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		var found: int = -1
		for sid in _seat_plate_rects:
			var r: Rect2 = _seat_plate_rects[sid]
			if r.has_point(pos):
				found = int(sid)
				break
		if found != _hovered_seat_id:
			_hovered_seat_id = found
			queue_redraw()

func _editor_preview() -> void:
	game_mode = preview_mode
	greed_pool = 320 if _is_greed() else 0
	seats.clear()
	for i in range(preview_players):
		var seat: Dictionary = {
			"id": i + 1,
			"name": "你" if i == 0 else "代表·%s" % String.chr(65 + i),
			"alive": true,
			"balance": 180 + i * 140,
			"cards": [
				{"id": i * 2 + 1, "value": 1, "signed": true, "face_up": true, "played": false},
				{"id": i * 2 + 2, "value": -1, "signed": true, "face_up": true, "played": false},
				{"face_up": false, "quantity": 1 if i % 2 == 0 else 0}
			].filter(func(c: Dictionary) -> bool: return c.get("face_up", false) or int(c.get("quantity", 0)) > 0)
		}
		if not _is_greed():
			seat["hp"] = 2
		seats.append(seat)
	local_player_id = 1
	front_index = 0
	start_index = 2 % preview_players
	target_index = -1
	center_caption = "初始席位"
	center_steps = "%02d" % (start_index + 1)
	countdown_seconds = 12
	countdown_ratio = 0.78
	queue_redraw()

func seat_angle(index: int) -> float:
	# 本人固定在正下方 (PI / 2)，其余席位按顺时针均分
	return PI * 0.5 + TAU * float(index - front_index) / float(maxi(1, seats.size()))

func table_center() -> Vector2:
	var top_safe: float = 96.0
	var bottom_safe: float = 176.0
	var arena_h: float = maxf(240.0, size.y - top_safe - bottom_safe)
	return Vector2(size.x * 0.5, top_safe + arena_h * 0.53)

func table_radius() -> float:
	var top_safe: float = 96.0
	var bottom_safe: float = 176.0
	var arena_h: float = maxf(240.0, size.y - top_safe - bottom_safe)
	return clampf(minf(size.x * 0.185, arena_h * 0.365), 118.0, 224.0)

func place_local_card(slot: int, from: Vector2, extent: Vector2, angle: float) -> void:
	if _placements.has(slot):
		var old_tween: Tween = _placements[slot]["tween"]
		if is_instance_valid(old_tween):
			old_tween.kill()
	var tween := create_tween()
	var placement: Dictionary = {
		"origin": from,
		"extent": extent,
		"angle": angle,
		"progress": 0.0,
		"tween": tween
	}
	_placements[slot] = placement
	tween.tween_method(func(progress: float) -> void:
		placement["progress"] = progress
		queue_redraw(), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func() -> void:
		_placements.erase(slot)
		queue_redraw())

func clear_placements() -> void:
	for placement_var in _placements.values():
		var placement: Dictionary = placement_var
		var tw: Tween = placement.get("tween")
		if is_instance_valid(tw):
			tw.kill()
	_placements.clear()
	queue_redraw()

func _draw() -> void:
	if _ui_font == null:
		_ui_font = get_theme_default_font()
	if seats.is_empty() or _ui_font == null or size.x < 240.0 or size.y < 240.0:
		return

	var center := table_center()
	var radius := table_radius()
	_opponent_deals.clear()
	_seat_plate_rects.clear()

	# 0. 圆桌落到纸面上的硬偏置投影（置于角色下方，绝不压住角色）
	_draw_table_shadow(center, radius)

	# 1. 圆桌外围的俯视冷战官僚剪影（紧贴桌沿）
	_draw_bureaucrats_ring(center, radius)

	# 2. 圆桌外环与构成主义盘面（经典裁决仪 vs 贪婪金库盘）
	_draw_table_disc(center, radius)
	_draw_sectors(center, radius)
	_draw_constructivist_watermark(center, radius)
	_draw_bezel_and_orbit(center, radius)

	# 3. 桌面出牌区（锁定牌背 / 结算翻面）
	if deal_progress >= 1.0 or showing_actions:
		_draw_table_cards(center, radius)

	# 4. 桌旁牌堆与中央轮盘指针 + 中心仪表
	_draw_deck(center, radius)
	_draw_pointer_and_hub(center, radius)

	# 5. 所有席位的高可读直立明牌档案卡
	_draw_seat_plates(center, radius)

	# 5.5 已确认行动的玩家在小人旁边打勾
	_draw_confirmation_checks(center, radius)

	# 6. 发牌飞行演出
	_draw_deal_flights(center, radius)

	# 7. 悬停放大检视浮卡
	if _hovered_seat_id > 0:
		_draw_hovered_detail(center)

# ==============================================================================
# 枯笔飞白双轨绘制基元（复刻卡面 / Loading Logo / TURN Logo 的标志性笔触）
# ==============================================================================

func _draw_dry_brush_polyline(pts: PackedVector2Array, color: Color, width: float,
		seed_val: int, double_track: bool = false, track_gap: float = 3.2) -> void:
	if pts.size() < 2:
		return
	var tracks: Array[float] = [0.0]
	if double_track:
		tracks = [-track_gap * 0.5, track_gap * 0.5]
	for ti in range(tracks.size()):
		var offset_mag: float = tracks[ti]
		var shifted := _offset_polyline(pts, offset_mag)
		# 主干枯笔线
		draw_polyline(shifted, color, width, true)
		# 两侧轻飞白刷丝，营造毛笔干刷质感
		var s1 := _offset_polyline(shifted, width * 0.55)
		var s2 := _offset_polyline(shifted, -width * 0.52)
		draw_polyline(s1, Color(color, color.a * 0.42), maxf(0.8, width * 0.36), true)
		draw_polyline(s2, Color(color, color.a * 0.30), maxf(0.7, width * 0.28), true)
		# 偶发干笔断丝高光点缀
		for i in range(shifted.size() - 1):
			var h: float = Ink._hash(seed_val * 41 + ti * 19 + i * 13)
			if absf(h) > 0.35:
				var p0: Vector2 = shifted[i].lerp(shifted[i + 1], 0.18 + maxf(0.0, h) * 0.22)
				var p1: Vector2 = shifted[i].lerp(shifted[i + 1], 0.68 + minf(0.0, h) * 0.18)
				var dir := (shifted[i + 1] - shifted[i]).normalized()
				var nrm := dir.orthogonal() * (width * 0.85 * signf(h))
				draw_line(p0 + nrm, p1 + nrm, Color(color, color.a * 0.28), 0.9, true)

func _offset_polyline(pts: PackedVector2Array, offset: float) -> PackedVector2Array:
	if absf(offset) < 0.01:
		return pts
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in range(pts.size()):
		var prev_i := maxi(0, i - 1)
		var next_i := mini(pts.size() - 1, i + 1)
		var d1 := (pts[i] - pts[prev_i]).normalized() if i > 0 else (pts[next_i] - pts[i]).normalized()
		var d2 := (pts[next_i] - pts[i]).normalized() if i < pts.size() - 1 else d1
		var avg := (d1 + d2).normalized()
		if avg.length_squared() < 0.01:
			avg = d1
		out[i] = pts[i] + avg.orthogonal() * offset
	return out

func _circle_points(center: Vector2, radius: float, begin: float = 0.0, end: float = TAU,
		segments: int = 96, wobble: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(segments + 1)
	for i in range(segments + 1):
		var angle := lerpf(begin, end, float(i) / float(segments))
		var jitter := (sin(angle * 9.0) * 0.65 + cos(angle * 17.0) * 0.35) * wobble if wobble > 0.0 else 0.0
		pts[i] = center + Vector2.from_angle(angle) * radius * (1.0 + jitter)
	return pts

# ==============================================================================
# 圆桌盘面、扇区、构成主义剪纸底纹与双轨枯笔刻度环
# ==============================================================================

func _draw_table_shadow(center: Vector2, radius: float) -> void:
	# 硬偏置构成主义月牙影（落在桌面底纸上，位于角色图层之下）
	if _is_greed():
		draw_circle(center + Vector2(9.0, 11.0), radius + 4.5, Color(OXBLOOD_DEEP, 0.92), true, -1.0, true)
		draw_circle(center + Vector2(5.0, 6.0), radius + 3.5, Color(GOLD_DEEP, 0.55), true, -1.0, true)
	else:
		draw_circle(center + Vector2(8.0, 10.0), radius + 4.0, Color(OXBLOOD, 0.88), true, -1.0, true)

func _draw_table_disc(center: Vector2, radius: float) -> void:
	var greed := _is_greed()
	# 外框重墨圈 + 金属/纸面外环
	draw_circle(center, radius + 3.5, Ink.INK, true, -1.0, true)
	if greed:
		# 贪婪模式：深暗漆红漆圈 + 炭黑刻度槽
		draw_circle(center, radius - 1.5, OXBLOOD, true, -1.0, true)
		draw_circle(center, radius * 0.962, GREED_BEZEL, true, -1.0, true)
		draw_arc(center, radius - 1.5, 0.0, TAU, 96, Color(GOLD_MID, 0.85), 1.6, true)
		draw_circle(center, radius * 0.895, GREED_DISC_A, true, -1.0, true)
	else:
		# 经典模式：厚重炭黑外圈 + 暖骨纸刻度槽（无缝承接 ModeDial）
		draw_circle(center, radius - 2.0, FACE_PAPER, true, -1.0, true)
		draw_arc(center, radius * 0.935, 0.0, TAU, 96, Color(Ink.RULE, 0.9), radius * 0.075, true)
		draw_arc(center, radius * 0.935, 0.0, TAU, 96, Color(FACE_PAPER, 0.96), radius * 0.062, true)
		draw_circle(center, radius * 0.895, TABLE_FILL_A, true, -1.0, true)

func _draw_sectors(center: Vector2, radius: float) -> void:
	var greed := _is_greed()
	var count := seats.size()
	var step := TAU / float(count)
	var disc_r := radius * 0.895
	var hub_r := radius * 0.275
	var num_font := mono_font if mono_font != null else _ui_font

	for i in range(count):
		var seat: Dictionary = seats[i]
		var mid := seat_angle(i)
		var begin := mid - step * 0.5
		var end := mid + step * 0.5
		var arc := _circle_points(center, disc_r, begin, end, 24, 0.0)
		var sector := PackedVector2Array([center]) + arc

		var is_hit := i == target_index
		var is_start := i == start_index
		var is_hover := int(seat.get("id", -1)) == _hovered_seat_id

		var fill: Color
		if greed:
			fill = GREED_DISC_A if i % 2 == 0 else GREED_DISC_B
			if is_hit:
				fill = Color("3a4245") if hit_defended else GREED_HIT
			elif is_hover:
				fill = Color("443d30")
			elif is_start:
				fill = Color("3f3629")
		else:
			fill = TABLE_FILL_A if i % 2 == 0 else TABLE_FILL_B
			if is_hit:
				fill = Color("e5eaec") if hit_defended else Color("f3d8d6")
			elif is_hover:
				fill = Color("ece3cf")
			elif is_start:
				fill = Color("f3eadc")
		draw_colored_polygon(sector, fill)

		# 命中扇区构成主义强调纹：同心枯笔弧 + 锐利斜楔
		if is_hit:
			var accent := Color(SILVER_PAPER, 0.55) if (greed and hit_defended) else (
				Color(CHARCOAL, 0.26) if hit_defended else (
					Color(GOLD_BRIGHT, 0.55) if greed else Color(OXBLOOD, 0.36)
				)
			)
			var rings: Array[float] = [0.42, 0.58, 0.74, 0.86]
			for ring_t: float in rings:
				var h_arc := _circle_points(center, disc_r * ring_t, begin + 0.035, end - 0.035, 14, 0.0)
				draw_polyline(h_arc, accent, 1.8 if greed else 1.45, true)
			# 扇区外沿枯笔飞白双轨框
			var edge_arc := _circle_points(center, disc_r * 0.96, begin + 0.02, end - 0.02, 16, 0.0)
			var edge_col := GOLD_BRIGHT if (greed and not hit_defended) else (CHARCOAL if hit_defended else OXBLOOD)
			_draw_dry_brush_polyline(edge_arc, edge_col, 2.0, i * 23 + 9, true, 3.0)

		# 外圈卡位块（直接呼应 ModeDial 外圈黑/红卡槽！）
		if is_start or is_hit:
			var span := minf(step * 0.34, 0.22)
			var block_col := GOLD_MID if (greed and is_start and not is_hit) else (
				GOLD_BRIGHT if (greed and is_hit and not hit_defended) else (
					CHARCOAL if hit_defended else OXBLOOD
				)
			)
			draw_arc(center, radius * 0.945, mid - span, mid + span, 16, block_col, radius * 0.072, true)
			# 初始指针尖锐菱形准星
			if is_start:
				var d := Vector2.from_angle(mid)
				var perp := d.orthogonal()
				var tip := center + d * (disc_r * 0.855)
				var back := center + d * (disc_r * 0.985)
				var marker := PackedVector2Array([
					tip,
					center + d * (disc_r * 0.935) + perp * 6.0,
					back,
					center + d * (disc_r * 0.935) - perp * 6.0
				])
				var marker_col := GOLD_BRIGHT if greed else OXBLOOD
				draw_colored_polygon(marker, marker_col)
				draw_polyline(marker + PackedVector2Array([tip]), Ink.INK, 1.2, true)

		# 扇区分隔射线
		var ray := Vector2.from_angle(begin)
		var ray_col := Color(GOLD_MID, 0.30) if greed else Color(CHARCOAL, 0.34)
		draw_line(center + ray * hub_r, center + ray * disc_r, ray_col, 1.15, true)

		# 外沿刻度圈上的高对比席位序号（01..12）
		var mark_pos := center + Vector2.from_angle(mid) * (radius * 0.946)
		var mark_col: Color
		if is_hit or is_start:
			mark_col = Ink.INK if (greed and is_hit and not hit_defended) else BLADE_WHITE
		else:
			mark_col = Color(GOLD_BRIGHT, 0.88) if greed else CHARCOAL
		Ink.draw_centered_text(self, num_font, "%02d" % (i + 1), mark_pos, 11, mark_col)

func _draw_constructivist_watermark(center: Vector2, radius: float) -> void:
	# 盘面下半部的构成主义剪纸山脊剪影（严格裁在圆盘内部，与美术卡面山脊语言高度呼应）
	var disc_r := radius * 0.892
	var greed := _is_greed()
	var back_col := Color(OXBLOOD, 0.22) if greed else Color(SLATE_MID, 0.11)
	var front_col := Color(CHARCOAL_DEEP, 0.42) if greed else Color(CHARCOAL, 0.085)

	_draw_clipped_ridge(center, disc_r, [
		Vector2(-0.88, 0.30), Vector2(-0.56, 0.10), Vector2(-0.24, 0.26),
		Vector2(0.06, 0.04), Vector2(0.42, 0.24), Vector2(0.66, 0.14), Vector2(0.88, 0.30)
	], back_col)
	_draw_clipped_ridge(center, disc_r, [
		Vector2(-0.82, 0.46), Vector2(-0.44, 0.26), Vector2(-0.10, 0.44),
		Vector2(0.26, 0.22), Vector2(0.58, 0.40), Vector2(0.82, 0.46)
	], front_col)

	# 贪婪模式额外叠加一道极克制的斜切白刃暗光（呼应 Loading Logo 的锐利白刃）
	if greed:
		var slash := PackedVector2Array([
			center + Vector2(-disc_r * 0.22, -disc_r * 0.94),
			center + Vector2(-disc_r * 0.06, -disc_r * 0.96),
			center + Vector2(disc_r * 0.16, disc_r * 0.95),
			center + Vector2(disc_r * 0.02, disc_r * 0.97)
		])
		draw_colored_polygon(slash, Color(BLADE_WHITE, 0.045))

func _draw_clipped_ridge(center: Vector2, disc_r: float, norm_pts: Array, col: Color) -> void:
	if norm_pts.size() < 2:
		return
	var poly := PackedVector2Array()
	var first_v: Vector2 = norm_pts[0]
	var last_v: Vector2 = norm_pts[norm_pts.size() - 1]
	# 左端点落到圆周
	var left_y := clampf(first_v.y, -0.95, 0.95)
	var left_x := -sqrt(maxf(0.0, 1.0 - left_y * left_y))
	poly.append(center + Vector2(left_x, left_y) * disc_r)
	for v_var in norm_pts:
		var v: Vector2 = v_var
		if v.length() > 0.98:
			v = v.normalized() * 0.98
		poly.append(center + v * disc_r)
	var right_y := clampf(last_v.y, -0.95, 0.95)
	var right_x := sqrt(maxf(0.0, 1.0 - right_y * right_y))
	poly.append(center + Vector2(right_x, right_y) * disc_r)

	# 沿圆盘底弧闭回到左端点
	var ang_r := atan2(right_y, right_x)
	var ang_l := atan2(left_y, left_x)
	if ang_l < ang_r:
		ang_l += TAU
	var steps := 24
	for i in range(1, steps):
		var a := lerpf(ang_r, ang_l, float(i) / float(steps))
		poly.append(center + Vector2.from_angle(a) * disc_r)
	draw_colored_polygon(poly, col)

func _draw_bezel_and_orbit(center: Vector2, radius: float) -> void:
	var greed := _is_greed()
	var disc_r := radius * 0.895

	# 1. 内盘边界线 + 精细 56 格机械游标刻度（对齐 ModeDial 56 格比例）
	draw_arc(center, disc_r, 0.0, TAU, 96, GOLD_MID if greed else Ink.INK, 2.0, true)
	for i in range(56):
		var a := TAU * float(i) / 56.0
		var d := Vector2.from_angle(a)
		var major := i % 7 == 0
		var tick_in := disc_r * (0.958 if major else 0.974)
		var tick_col := (Color(GOLD_BRIGHT, 0.72) if major else Color(GOLD_MID, 0.34)) if greed else (
			Color(Ink.INK, 0.55) if major else Color(Ink.INK, 0.24)
		)
		draw_line(center + d * tick_in, center + d * disc_r, tick_col, 1.5 if major else 1.0, true)

	# 2. 标志性枯笔飞白双轨轨道环（经典：漆红双轨；贪婪：鎏金折角双轨，致敬图二与图三！）
	var orbit_r := disc_r * 0.825
	var orbit_pts := PackedVector2Array()
	var segs := 72
	for i in range(segs + 1):
		var a := TAU * float(i) / float(segs)
		var r_mod := orbit_r
		# 在四个正交象限做构成主义折角（类似 Loading Logo 的金折线 / TURN Logo 的红折线）
		var quad := absf(sin(a * 2.0))
		if greed and quad < 0.14:
			r_mod += (0.14 - quad) * radius * 0.34
		elif not greed and quad < 0.09:
			r_mod -= (0.09 - quad) * radius * 0.20
		orbit_pts.append(center + Vector2.from_angle(a) * r_mod)

	var orbit_col := Color(GOLD_BRIGHT, 0.72) if greed else Color(OXBLOOD, 0.56)
	_draw_dry_brush_polyline(orbit_pts, orbit_col, 1.35, 311 if greed else 211, true, 3.4)

	# 3. 外圈四方位构成主义菱形铆钉（贪婪为鎏金菱形，经典为漆红菱形）
	for q in range(4):
		var qa := float(q) * PI * 0.5 + PI * 0.25
		var pos := center + Vector2.from_angle(qa) * (radius * 0.986)
		var d_col := GOLD_BRIGHT if greed else OXBLOOD
		Ink.draw_diamond(self, pos, 4.4, 4.4, Ink.INK, true)
		Ink.draw_diamond(self, pos, 2.7, 2.7, d_col, true)

# ==============================================================================
# 俯视冷战官僚剪影与确认勾标
# ==============================================================================

func _draw_bureaucrats_ring(center: Vector2, radius: float) -> void:
	var count := seats.size()
	var figure_scale := clampf(1.08 - float(count) * 0.032, 0.66, 0.96)
	for i in range(count):
		var seat: Dictionary = seats[i]
		var id: int = int(seat.get("id", i + 1))
		var angle := seat_angle(i)
		var dir := Vector2.from_angle(angle)
		var alive: bool = seat.get("alive", true)
		var is_hit := i == target_index
		var is_local := id == local_player_id

		var rim_pos := center + dir * (radius + (15.0 if not is_local else 11.0) * figure_scale)
		var shake := Vector2.ZERO
		if is_hit and not hit_defended and center_caption != "基础位移":
			shake = dir.orthogonal() * (sin(float(_boil_frame) * 2.1 + float(id)) * 2.5)
		_draw_topdown_bureaucrat(rim_pos + shake, angle, figure_scale, id, alive, is_local, is_hit)

func _draw_confirmation_checks(center: Vector2, radius: float) -> void:
	if confirmed_ids.is_empty():
		return
	var greed := _is_greed()
	var count := seats.size()
	var figure_scale := clampf(1.08 - float(count) * 0.032, 0.66, 0.96)
	for i in range(count):
		var seat: Dictionary = seats[i]
		var id: int = int(seat.get("id", i + 1))
		if id not in confirmed_ids:
			continue
		var angle := seat_angle(i)
		var dir := Vector2.from_angle(angle)
		var is_local := id == local_player_id
		var rim_pos := center + dir * (radius + (15.0 if not is_local else 11.0) * figure_scale)
		var badge := (
			rim_pos + Vector2(30.0 * figure_scale, -2.0 * figure_scale)
			if is_local
			else rim_pos + dir.orthogonal() * (25.0 * figure_scale) + dir * (4.0 * figure_scale)
		)
		var badge_r := maxf(9.0, 11.0 * figure_scale)
		draw_circle(badge + Vector2(1.5, 1.5), badge_r, Color(Ink.INK, 0.22))
		draw_circle(badge, badge_r, CHARCOAL_DEEP if greed else Ink.PAPER_CARD)
		draw_arc(badge, badge_r, 0.0, TAU, 24, GOLD_MID if greed else Ink.INK, 1.6, true)
		var s := badge_r / 10.0
		draw_polyline(PackedVector2Array([
			badge + Vector2(-4.2, 0.2) * s,
			badge + Vector2(-1.1, 3.4) * s,
			badge + Vector2(4.8, -3.8) * s
		]), GOLD_BRIGHT if greed else OXBLOOD, 2.4, true)

func _draw_topdown_bureaucrat(pos: Vector2, seat_ang: float, s: float, id: int,
		alive: bool, is_local: bool, is_hit: bool) -> void:
	var greed := _is_greed()
	var xform := Transform2D(seat_ang - PI * 0.5, pos)
	draw_set_transform_matrix(xform)

	var alpha := 1.0 if alive else 0.32
	var ink := Color(Ink.INK, alpha)
	var paper := Color(Ink.PAPER_CARD, alpha)
	var accent := Color(GOLD_BRIGHT if greed else OXBLOOD, alpha)

	var left_arm := PackedVector2Array([
		Vector2(-19.0, 2.0) * s, Vector2(-22.0, -14.0) * s,
		Vector2(-13.0, -18.0) * s, Vector2(-11.0, -3.0) * s
	])
	var right_arm := PackedVector2Array([
		Vector2(19.0, 2.0) * s, Vector2(22.0, -14.0) * s,
		Vector2(13.0, -18.0) * s, Vector2(11.0, -3.0) * s
	])
	draw_colored_polygon(left_arm, ink)
	draw_colored_polygon(right_arm, ink)

	draw_circle(Vector2(-15.5, -17.5) * s, 3.3 * s, paper)
	draw_arc(Vector2(-15.5, -17.5) * s, 3.3 * s, 0.0, TAU, 12, ink, 1.3, true)
	draw_circle(Vector2(15.5, -17.5) * s, 3.3 * s, paper)
	draw_arc(Vector2(15.5, -17.5) * s, 3.3 * s, 0.0, TAU, 12, ink, 1.3, true)

	var torso := PackedVector2Array([
		Vector2(-21.0, 10.0) * s, Vector2(-20.0, -4.0) * s,
		Vector2(-10.0, -10.0) * s, Vector2(10.0, -10.0) * s,
		Vector2(20.0, -4.0) * s, Vector2(21.0, 10.0) * s,
		Vector2(12.0, 14.0) * s, Vector2(-12.0, 14.0) * s
	])
	draw_colored_polygon(torso, ink)

	draw_line(Vector2(-16.0, -3.0) * s, Vector2(-10.0, -7.5) * s, paper, 1.6 * s, true)
	draw_line(Vector2(16.0, -3.0) * s, Vector2(10.0, -7.5) * s, paper, 1.6 * s, true)
	if is_local:
		draw_line(Vector2(-4.5, -8.5) * s, Vector2(4.5, -8.5) * s, accent, 2.6 * s, true)

	var head_r := 8.5 * s
	var head_c := Vector2(0.0, 0.0)
	draw_circle(head_c, head_r, paper)
	draw_arc(head_c, head_r, 0.0, TAU, 20, ink, 1.9, true)
	var style := posmod(id, 4)
	if is_local:
		draw_circle(head_c, head_r * 0.92, ink)
		draw_arc(head_c, head_r * 0.62, 0.0, TAU, 18, accent, 2.1 * s, true)
		draw_line(Vector2(0.0, -head_r * 0.5), Vector2(0.0, head_r * 0.5), paper, 1.4 * s, true)
	elif style == 0:
		draw_arc(head_c, head_r * 0.72, 0.25, PI - 0.25, 14, ink, 2.4 * s, true)
	elif style == 1:
		draw_circle(head_c, head_r * 0.85, ink)
		draw_line(Vector2(-3.0, -head_r * 0.75) * s, Vector2(-1.5, head_r * 0.75) * s, paper, 1.7 * s, true)
	elif style == 2:
		draw_circle(head_c, head_r * 0.95, ink)
		draw_arc(head_c, head_r * 0.60, 0.0, TAU, 16, paper, 1.2 * s, true)
	else:
		draw_line(Vector2(-4.5, -2.0) * s, Vector2(4.5, -1.5) * s, ink, 1.3 * s, true)
		draw_line(Vector2(-4.0, 1.5) * s, Vector2(4.0, 2.2) * s, ink, 1.3 * s, true)

	if is_hit:
		var burst_col := Ink.INK if hit_defended else (GOLD_BRIGHT if greed else OXBLOOD)
		var rays: Array[float] = [-1.0, 0.0, 1.0]
		for k: float in rays:
			var bx: float = k * 10.0 * s
			var by: float = 16.0 * s
			Ink.draw_pen_line(self, Vector2(bx, by), Vector2(bx + k * 5.0 * s, by + 8.0 * s),
				burst_col, 2.0, id * 31 + _boil_frame, 0.5, 0.0)

	draw_set_transform_matrix(Transform2D.IDENTITY)

# ==============================================================================
# 中央构成主义白刃指针 + 动态旋影 + 经典/贪婪双态轮心仪表
# ==============================================================================

func _draw_pointer_and_hub(center: Vector2, radius: float) -> void:
	var greed := _is_greed()
	var hub_r := radius * 0.275
	var dir := Vector2.from_angle(needle_angle)
	var perp := dir.orthogonal()

	# 1. 旋转残影弧（呼应 ModeDial 动感扫弧，贪婪模式为烫金+漆红双色扫弧）
	if _spin_trail > 0.05:
		for ti in range(3):
			var behind := _spin_dir * float(ti + 1) * 0.16
			var tr_r := radius * (0.81 - float(ti) * 0.085)
			var t_end := needle_angle - behind
			var t_start := t_end - _spin_dir * (0.48 - float(ti) * 0.07) * _spin_trail
			var tr_col := (GOLD_BRIGHT if ti == 0 else OXBLOOD) if greed else (Ink.CRIMSON if ti == 0 else OXBLOOD)
			draw_arc(center, tr_r, t_start, t_end, 18, Color(tr_col, _spin_trail * (0.68 - float(ti) * 0.16)), 4.6 - float(ti) * 1.1, true)

	# 2. 构成主义菱形棱面指针（灵感直接来自 Loading Logo：暗漆红菱面 + 炭黑侧翼 + 锐利纯白中刃）
	var tip := center + dir * (radius * 0.855)
	var shoulder := center + dir * (radius * 0.48)
	var tail := center - dir * (hub_r * 1.24)
	var wing_w := clampf(radius * 0.052, 7.5, 11.5)
	var wing_l := shoulder + perp * wing_w
	var wing_r := shoulder - perp * wing_w
	var needle := PackedVector2Array([tail, wing_l, tip, wing_r])

	# 硬偏置阴影
	var shadow := PackedVector2Array()
	shadow.resize(needle.size())
	for i in range(needle.size()):
		shadow[i] = needle[i] + Vector2(4.0, 5.5)
	draw_colored_polygon(shadow, Color(Ink.INK, 0.34 if greed else 0.22))

	# 左右双棱面填充
	var left_facet := PackedVector2Array([tail, wing_l, tip])
	var right_facet := PackedVector2Array([tail, tip, wing_r])
	if greed:
		draw_colored_polygon(left_facet, OXBLOOD)
		draw_colored_polygon(right_facet, CHARCOAL)
		# 烫金刃缘与尾翼菱饰
		var gold_spine := PackedVector2Array([
			center + dir * (hub_r * 0.92),
			center + dir * (radius * 0.62) + perp * 2.2,
			center + dir * (radius * 0.80),
			center + dir * (radius * 0.62) - perp * 1.2
		])
		draw_colored_polygon(gold_spine, BLADE_WHITE)
		draw_line(center + dir * (hub_r * 0.98) - perp * 3.0, center + dir * (radius * 0.72) - perp * 1.5, GOLD_BRIGHT, 1.8, true)
		Ink.draw_diamond(self, center - dir * (hub_r * 1.08), 4.2, 4.2, GOLD_BRIGHT, true)
	else:
		draw_colored_polygon(left_facet, Ink.CRIMSON)
		draw_colored_polygon(right_facet, OXBLOOD)
		# 纯白利刃中脊（呼应 Loading Logo 的白色锋刃）
		var white_blade := PackedVector2Array([
			center + dir * (hub_r * 0.96) + perp * 1.6,
			center + dir * (radius * 0.75),
			center + dir * (hub_r * 0.96) - perp * 1.6
		])
		draw_colored_polygon(white_blade, BLADE_WHITE)

	var outline := needle.duplicate()
	outline.append(needle[0])
	draw_polyline(outline, GOLD_MID if greed else Ink.INK, 1.8, true)

	# 3. 中央战术轮心（经典：炭黑框暖白盘；贪婪：暗漆红+炭黑金库核心）
	draw_circle(center + Vector2(3.0, 4.0), hub_r + 2.0, Color(Ink.INK, 0.26), true, -1.0, true)
	draw_circle(center, hub_r + 2.5, Ink.INK, true, -1.0, true)
	if greed:
		draw_circle(center, hub_r, CHARCOAL_DEEP, true, -1.0, true)
		draw_arc(center, hub_r, 0.0, TAU, 48, GOLD_MID, 2.2, true)
		# 内部暗漆红构成主义菱形底徽（致敬 Loading Logo！）
		var dr := hub_r * 0.78
		Ink.draw_diamond(self, center, dr * 0.76, dr * 0.92, Color(OXBLOOD, 0.55), true)
		Ink.draw_diamond(self, center, dr * 0.76, dr * 0.92, Color(GOLD_BRIGHT, 0.45), false, 1.2)
	else:
		draw_circle(center, hub_r, Ink.PAPER_CARD, true, -1.0, true)
		draw_arc(center, hub_r, 0.0, TAU, 48, Ink.INK, 2.4, true)
		# 细内圆 + 极淡构成主义菱框
		var dr := hub_r * 0.70
		Ink.draw_diamond(self, center, dr * 0.74, dr * 0.86, Color(OXBLOOD, 0.14), false, 1.2)

	# 4. 倒计时弧（经典：朱红/墨黑；贪婪：鎏金/紧急朱红）
	if countdown_seconds >= 0 and countdown_ratio > 0.0:
		var urgent := countdown_seconds <= 5
		var arc_col: Color
		if greed:
			arc_col = Ink.CRIMSON if urgent else GOLD_BRIGHT
		else:
			arc_col = Ink.CRIMSON if urgent else CHARCOAL
		var sweep := TAU * clampf(countdown_ratio, 0.0, 1.0)
		draw_arc(center, hub_r - 5.0, -PI * 0.5, -PI * 0.5 + sweep, 40, arc_col, 3.4 if urgent else 2.4, true)
	else:
		draw_arc(center, hub_r - 5.0, 0.0, TAU, 36, Color(GOLD_MID, 0.35) if greed else Color(Ink.RULE, 0.75), 1.0, true)

	# 5. 轮心顶部极小菱形模式徽标
	Ink.draw_diamond(self, center + Vector2(0.0, -hub_r * 0.66), 3.4, 4.6, GOLD_BRIGHT if greed else OXBLOOD, true)

	# 6. 中心主读数（步数 / 位移 / 初始号）+ 下方注记 / 贪婪公共奖池
	var num_font := display_font if display_font != null else _ui_font
	var reading_size := clampi(roundi(hub_r * 0.56 * number_scale), 16, 38)
	var reading_col: Color
	if greed:
		reading_col = GOLD_BRIGHT if (target_index >= 0 or center_caption == "最终位移") else BLADE_WHITE
	else:
		reading_col = OXBLOOD if (target_index >= 0 or center_caption == "最终位移") else Ink.INK
	Ink.draw_centered_text(self, num_font, center_steps, center + Vector2(0.0, -4.0), reading_size, reading_col)

	var sub_text := center_caption
	var sub_col := Color(GOLD_BRIGHT, 0.92) if greed else Ink.INK_SOFT
	if greed and greed_pool > 0 and (center_caption.is_empty() or center_caption == "初始席位"):
		sub_text = "池 %dr" % greed_pool
	if not sub_text.is_empty():
		Ink.draw_centered_text(self, _ui_font, sub_text, center + Vector2(0.0, hub_r * 0.44), 11, sub_col)

	# 贪婪模式若公共奖池 > 0 且主注记正在显示结算文字，在轮心下方紧贴外挂一枚鎏金奖池牌
	if greed and greed_pool > 0 and sub_text != "池 %dr" % greed_pool:
		var m_font := mono_font if mono_font != null else _ui_font
		var pot_txt := "♦ 奖池 %dr" % greed_pool
		var pw := m_font.get_string_size(pot_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 16.0
		var pr := Rect2(center + Vector2(-pw * 0.5, hub_r + 7.0), Vector2(pw, 20.0))
		draw_rect(pr, CHARCOAL_DEEP, true)
		draw_rect(pr, GOLD_MID, false, 1.4)
		Ink.draw_centered_text(self, m_font, pot_txt, pr.get_center(), 11, GOLD_BRIGHT)

# ==============================================================================
# 桌面出牌区与美术规范迷你卡面（完整还原图一 6 种卡面）
# ==============================================================================

func _draw_table_cards(center: Vector2, radius: float) -> void:
	var card_w := clampf(radius * 0.195, 28.0, 44.0)
	var card_size := Vector2(card_w, card_w * 1.36)
	for index in range(seats.size()):
		var id: int = int(seats[index]["id"])
		var cards: Dictionary = table_cards.get(id, {})
		if cards.is_empty():
			continue
		var angle := seat_angle(index)
		var dir := Vector2.from_angle(angle)
		var tangent := dir.orthogonal()
		for slot in range(2):
			if not cards.has(slot):
				continue
			var card: Dictionary = cards[slot]
			if bool(card.get("discard", false)) and play_progress >= 0.5:
				continue
			var side_offset := (float(slot) - 0.5) * (card_w + 8.0) if cards.size() > 1 else card_w * 0.56
			var pos := center + dir * (radius * 0.60) + tangent * side_offset
			var xform := Transform2D(angle - PI * 0.5, pos)
			var extent := card_size

			if id == local_player_id and _placements.has(slot):
				var placement: Dictionary = _placements[slot]
				var t: float = float(placement["progress"])
				var origin := get_global_transform().affine_inverse() * Vector2(placement["origin"])
				var start_xf := Transform2D(float(placement["angle"]), origin)
				xform = start_xf.interpolate_with(xform, t)
				extent = Vector2(placement["extent"]).lerp(extent, t)

			var face_up: bool = bool(card.get("face_up", false))
			if bool(card.get("flip", false)) or bool(card.get("discard", false)):
				extent.x = maxf(3.0, extent.x * absf(cos(play_progress * PI)))
				face_up = face_up and play_progress >= 0.5

			_draw_table_card(xform, extent, card, face_up, counted_card == Vector2i(id, slot))

func _draw_table_card(xform: Transform2D, extent: Vector2, card: Dictionary, face_up: bool, counted: bool = false) -> void:
	var rect := Rect2(-extent * 0.5, extent)
	var shadow_xf := xform
	shadow_xf.origin += Vector2(2.8, 3.4)
	draw_set_transform_matrix(shadow_xf)
	draw_rect(rect, Color(Ink.INK, 0.34 if _is_greed() else 0.22), true)
	draw_set_transform_matrix(xform)
	if face_up:
		_draw_card_face_mini(rect, card, true)
	else:
		_draw_card_back_mini(rect, 1)
	if counted:
		var hi := GOLD_BRIGHT if _is_greed() else Ink.CRIMSON
		draw_rect(rect.grow(3.2), hi, false, 2.6)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_card_face_mini(rect: Rect2, card: Dictionary, is_table: bool, alpha: float = 1.0) -> void:
	var played: bool = bool(card.get("played", false))
	var points := str(card.get("points", ""))
	var tex := CardArt.texture_for_table_card(card)
	if tex != null:
		var draw_r := CardArt.fitted_rect(tex, rect)
		draw_texture_rect(tex, draw_r, false, Color(1.0, 1.0, 1.0, alpha))
		if played and is_table:
			draw_rect(draw_r, Color(Ink.CRIMSON, alpha), false, 1.6)
		if not points.is_empty():
			var pill_h := clampf(draw_r.size.y * 0.32, 13.0, 18.0)
			var pill := Rect2(Vector2(draw_r.position.x + 2.0, draw_r.end.y - pill_h - 2.0),
				Vector2(draw_r.size.x - 4.0, pill_h))
			draw_rect(pill, Color(Ink.INK, 0.88 * alpha), true)
			var font := display_font if display_font != null else _ui_font
			Ink.draw_centered_text(self, font, points, pill.get_center(),
				clampi(roundi(pill_h * 0.72), 9, 13), Color(Ink.PAPER_CARD, alpha))
		return
	var fill := Color("fdeeed", alpha) if (played and is_table) else Color(Ink.PAPER_CARD, alpha)
	var ink := Color(Ink.CRIMSON, alpha) if played else Color(Ink.INK, alpha)
	draw_rect(rect, fill, true)
	draw_rect(rect, ink, false, 1.7 if is_table else 1.45)

	var mark := "%+d" % int(card["value"]) if card.get("signed", false) else str(card.get("value", ""))
	if played and card.has("caption"):
		mark = str(card["caption"])
	var f_size := clampi(roundi(rect.size.x * (0.58 if mark.length() <= 2 else 0.38)), 10, 20)
	var font := display_font if (mark.is_valid_int() and display_font != null) else _ui_font
	if points.is_empty():
		Ink.draw_centered_text(self, font, mark, rect.get_center(), f_size, ink)
	else:
		Ink.draw_centered_text(self, _ui_font, mark, rect.get_center() + Vector2(0.0, -rect.size.y * 0.16),
			clampi(roundi(rect.size.x * 0.34), 9, 13), ink)
		Ink.draw_centered_text(self, font, points, rect.get_center() + Vector2(0.0, rect.size.y * 0.18),
			clampi(roundi(rect.size.x * 0.40), 10, 15), Ink.CRIMSON)

func _draw_card_back_mini(rect: Rect2, quantity: int, alpha: float = 1.0) -> void:
	var back_tex := CardArt.texture_for_back()
	if back_tex != null:
		var draw_r := CardArt.fitted_rect(back_tex, rect)
		draw_texture_rect(back_tex, draw_r, false, Color(1.0, 1.0, 1.0, alpha))
		if quantity > 1 and draw_r.size.x >= 10.0:
			var badge_h := clampf(draw_r.size.y * 0.30, 12.0, 16.0)
			var badge := Rect2(Vector2(draw_r.position.x + 2.0, draw_r.end.y - badge_h - 2.0),
				Vector2(draw_r.size.x - 4.0, badge_h))
			draw_rect(badge, Color(Ink.CRIMSON, 0.92 * alpha), true)
			Ink.draw_centered_text(self, _ui_font, "×%d" % quantity, badge.get_center(),
				clampi(roundi(badge_h * 0.72), 9, 12), Color(Ink.PAPER_CARD, alpha))
		return
	# 实心黑墨暗牌背 + 象牙菱形纹（无贴图回退）
	draw_rect(rect, Color(Ink.INK, alpha), true)
	if rect.size.x >= 10.0:
		draw_rect(rect.grow(-2.5), Color(Ink.PAPER_CARD, 0.75 * alpha), false, 1.0)
		var c := rect.get_center()
		if quantity > 1:
			Ink.draw_diamond(self, c + Vector2(0.0, -rect.size.y * 0.18),
				rect.size.x * 0.18, rect.size.x * 0.24, Color(Ink.CRIMSON, alpha), true)
			Ink.draw_centered_text(self, _ui_font, "×%d" % quantity,
				c + Vector2(0.0, rect.size.y * 0.22), clampi(roundi(rect.size.x * 0.42), 9, 13),
				Color(Ink.PAPER_CARD, alpha))
		else:
			Ink.draw_diamond(self, c, rect.size.x * 0.22, rect.size.x * 0.30, Color(Ink.CRIMSON, alpha), true)

# ==============================================================================
# 席位档案卡、牌堆、发牌飞行与悬停检视
# ==============================================================================

func _draw_seat_plates(center: Vector2, radius: float) -> void:
	var greed := _is_greed()
	var count := seats.size()
	var compact := count > 8
	var card_w := 22.0 if compact else (25.0 if count > 5 else 28.0)
	var card_h := card_w * 1.30
	var card_gap := 4.0
	var max_cols := 5 if compact else 6

	var entries: Array[Dictionary] = []
	for i in range(count):
		var seat: Dictionary = seats[i]
		var id: int = int(seat["id"])
		var angle := seat_angle(i)
		var is_local := id == local_player_id
		if is_local:
			_draw_local_rim_badge(center, radius, seat, i == target_index)
			continue

		var raw_cards: Array = seat.get("cards", [])
		var visible_cards: Array = []
		for c_var in raw_cards:
			var c: Dictionary = c_var
			if showing_actions and play_progress >= 0.5 and bool(c.get("played", false)):
				continue
			visible_cards.append(c)

		var num_cards := visible_cards.size()
		var cols := clampi(num_cards, 1, max_cols)
		var rows := maxi(1, ceili(float(num_cards) / float(max_cols)))
		var cards_block_w := float(cols) * card_w + float(maxi(0, cols - 1)) * card_gap
		var cards_block_h := float(rows) * card_h + float(maxi(0, rows - 1)) * 4.0 if num_cards > 0 else 18.0
		var header_h := 26.0 if greed else 24.0
		var plate_w := maxf(142.0 if compact else 160.0, cards_block_w + 20.0)
		var plate_h := header_h + cards_block_h + 16.0

		var dir := Vector2.from_angle(angle)
		var orbit_x := radius + 44.0 + plate_w * 0.52
		var orbit_y := radius + 34.0 + plate_h * 0.50
		var anchor := center + Vector2(dir.x * orbit_x, dir.y * orbit_y)

		var min_x := 18.0
		var max_x := maxf(min_x, size.x - plate_w - 18.0)
		var min_y := 92.0
		var max_y := maxf(min_y, size.y - plate_h - 148.0)
		var pos := Vector2(
			clampf(anchor.x - plate_w * 0.5, min_x, max_x),
			clampf(anchor.y - plate_h * 0.5, min_y, max_y)
		)

		entries.append({
			"index": i,
			"id": id,
			"seat": seat,
			"angle": angle,
			"dir": dir,
			"cards": visible_cards,
			"rect": Rect2(pos, Vector2(plate_w, plate_h)),
			"header_h": header_h,
			"max_cols": max_cols,
			"card_w": card_w,
			"card_h": card_h,
			"card_gap": card_gap,
			"side": -1 if dir.x < -0.15 else (1 if dir.x > 0.15 else 0)
		})

	var sides: Array[int] = [-1, 1]
	for side: int in sides:
		var group: Array[Dictionary] = []
		for e in entries:
			if int(e["side"]) == side:
				group.append(e)
		group.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a["rect"] as Rect2).position.y < (b["rect"] as Rect2).position.y)
		for k in range(1, group.size()):
			var prev_r: Rect2 = group[k - 1]["rect"]
			var curr_r: Rect2 = group[k]["rect"]
			var overlap := prev_r.end.y + 8.0 - curr_r.position.y
			if overlap > 0.0:
				curr_r.position.y = minf(size.y - curr_r.size.y - 118.0, curr_r.position.y + overlap)
				group[k]["rect"] = curr_r
		for k in range(group.size() - 2, -1, -1):
			var next_r: Rect2 = group[k + 1]["rect"]
			var curr_r: Rect2 = group[k]["rect"]
			var overlap := curr_r.end.y + 8.0 - next_r.position.y
			if overlap > 0.0:
				curr_r.position.y = maxf(90.0, curr_r.position.y - overlap)
				group[k]["rect"] = curr_r

	for e in entries:
		var rect: Rect2 = e["rect"]
		var seat: Dictionary = e["seat"]
		var idx: int = int(e["index"])
		var id: int = int(e["id"])
		var dir: Vector2 = e["dir"]
		var alive: bool = seat.get("alive", true)
		var is_hit := idx == target_index
		var is_start := idx == start_index
		var is_hover := id == _hovered_seat_id
		_seat_plate_rects[id] = rect

		# 引线连接席位卡与官僚
		var rim_anchor := center + dir * (radius + 26.0)
		var closest := Vector2(
			clampf(rim_anchor.x, rect.position.x, rect.end.x),
			clampf(rim_anchor.y, rect.position.y, rect.end.y)
		)
		if rim_anchor.distance_to(closest) > 6.0:
			var wire_col := (GOLD_BRIGHT if greed else OXBLOOD) if is_hit else Color(Ink.INK, 0.36)
			draw_line(rim_anchor, closest, wire_col, 1.5 if is_hit else 1.0, true)
			Ink.draw_diamond(self, rim_anchor, 3.0, 3.0, wire_col, true)

		var alpha := 1.0 if alive else 0.52
		var bg: Color
		var border_col: Color
		if greed:
			bg = Color("461b17", alpha) if is_hit else (Color("3b362b", alpha) if is_hover else Color(CHARCOAL_DEEP, 0.94 * alpha))
			border_col = GOLD_BRIGHT if (is_hit or is_hover) else Color(GOLD_MID, 0.72 * alpha)
		else:
			bg = Color("f9ebe9", alpha) if is_hit else (Color("f5efe2", alpha) if is_hover else Color(Ink.PAPER_CARD, alpha))
			border_col = OXBLOOD if (is_hit or is_hover) else Color(Ink.INK, 0.88 * alpha)

		var border_w := 2.2 if (is_hit or is_hover) else 1.5
		if is_hit or is_hover:
			Ink.draw_hatch_shadow(self, rect, Vector2(4.0, 4.0), Color(OXBLOOD if greed else border_col, 0.34), 4.5)
		else:
			draw_rect(Rect2(rect.position + Vector2(3.0, 3.5), rect.size), Color(Ink.INK, 0.16 * alpha), true)
		draw_rect(rect, bg, true)
		draw_rect(rect, border_col, false, border_w)

		# 左侧构成主义色条（经典：暗漆红/炭黑；贪婪：鎏金）
		var bar_col := (GOLD_BRIGHT if is_hit or is_start else GOLD_MID) if greed else (OXBLOOD if is_hit or is_start else CHARCOAL)
		draw_rect(Rect2(rect.position, Vector2(4.0, rect.size.y)), Color(bar_col, alpha), true)

		# 顶部标题条（序号 + 名字 + HP / 筹码）
		var header_y := rect.position.y + 16.0
		var name_text := "%02d %s" % [idx + 1, str(seat.get("name", "?")).left(8)]
		var name_col: Color
		if greed:
			name_col = GOLD_BRIGHT if (is_hit or is_start) else Color(BLADE_WHITE, alpha)
		else:
			name_col = OXBLOOD if (is_hit or is_start) else Color(Ink.INK, alpha)
		draw_string(_ui_font, Vector2(rect.position.x + 11.0, header_y), name_text,
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x * 0.56, 13, name_col)

		var meta_parts: Array[String] = []
		if seat.has("hp"):
			meta_parts.append("HP %d" % int(seat["hp"]))
		if seat.has("balance"):
			meta_parts.append("%dr" % int(seat["balance"]))
		var meta_str := " · ".join(meta_parts)
		if not meta_str.is_empty():
			var m_font := mono_font if mono_font != null else _ui_font
			var mw := m_font.get_string_size(meta_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var meta_col: Color
			if greed:
				meta_col = Color(GOLD_BRIGHT, alpha)
			else:
				meta_col = OXBLOOD if (seat.has("hp") and int(seat["hp"]) <= 1) else Color(Ink.INK_SOFT, alpha)
			draw_string(m_font, Vector2(rect.end.x - mw - 9.0, header_y), meta_str,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, meta_col)

		var sep_y := rect.position.y + float(e["header_h"])
		if greed and seat.has("balance") and greed_target > 0:
			# 贪婪模式：在标题栏下方画一条鎏金筹码达标进度条（直观看出谁快攒满 1000r！）
			var track_rect := Rect2(Vector2(rect.position.x + 10.0, sep_y - 3.5), Vector2(rect.size.x - 19.0, 3.0))
			draw_rect(track_rect, Color(SLATE_MID, 0.35 * alpha), true)
			var pct := clampf(float(int(seat["balance"])) / float(greed_target), 0.0, 1.0)
			if pct > 0.0:
				draw_rect(Rect2(track_rect.position, Vector2(track_rect.size.x * pct, track_rect.size.y)),
					Color(GOLD_BRIGHT if pct >= 0.7 else GOLD_MID, alpha), true)
		else:
			draw_line(Vector2(rect.position.x + 10.0, sep_y), Vector2(rect.end.x - 8.0, sep_y),
				Color(Ink.RULE, 0.78 * alpha), 1.0, true)

		var visible_cards: Array = e["cards"]
		var cw: float = float(e["card_w"])
		var ch: float = float(e["card_h"])
		var gap: float = float(e["card_gap"])
		var cols_limit: int = int(e["max_cols"])

		if visible_cards.is_empty():
			Ink.draw_centered_text(self, _ui_font, "无手牌",
				Vector2(rect.get_center().x, sep_y + (rect.end.y - sep_y) * 0.5), 11,
				Color(SILVER_PAPER if greed else Ink.INK_SOFT, 0.65))
		else:
			for ci in range(visible_cards.size()):
				var card: Dictionary = visible_cards[ci]
				@warning_ignore("integer_division")
				var row: int = ci / cols_limit
				var col: int = ci % cols_limit
				var row_count := mini(cols_limit, visible_cards.size() - row * cols_limit)
				var row_w := float(row_count) * cw + float(maxi(0, row_count - 1)) * gap
				var start_x := rect.get_center().x - row_w * 0.5 + 2.0
				var cx := start_x + float(col) * (cw + gap)
				var cy := sep_y + 7.0 + float(row) * (ch + 4.0)
				var c_rect := Rect2(Vector2(cx, cy), Vector2(cw, ch))

				if deal_progress < 1.0 and card.get("signed", false):
					var delay := 0.28 * float(idx) / float(maxi(1, count - 1))
					var flight := clampf((deal_progress - delay) / 0.68, 0.0, 1.0)
					if flight < 1.0:
						if flight > 0.0:
							_opponent_deals.append({
								"target": Transform2D(0.0, c_rect.get_center()),
								"extent": c_rect.size,
								"card": card,
								"progress": flight
							})
						continue

				if bool(card.get("face_up", false)):
					_draw_card_face_mini(c_rect, card, false, alpha)
				else:
					_draw_card_back_mini(c_rect, int(card.get("quantity", 1)), alpha)

		if is_hit:
			var stamp_txt := "预落点" if center_caption == "基础位移" else ("已防御" if hit_defended else ("清 零" if greed else "命 中"))
			var stamp_col := Ink.INK if hit_defended else (GOLD_BRIGHT if greed else OXBLOOD)
			var stamp_bg := CHARCOAL_DEEP if (greed and not hit_defended) else Ink.PAPER_CARD
			Ink.draw_rubber_stamp(self, Vector2(rect.end.x - 28.0, rect.position.y + 4.0),
				stamp_txt, _ui_font, 11, stamp_col, 8.0, id + 50, stamp_bg)

func _local_rim_caption(seat: Dictionary, is_hit: bool) -> String:
	var parts: Array[String] = ["♦ %s（你）" % str(seat["name"])]
	if seat.has("hp"):
		parts.append("HP %d" % int(seat["hp"]))
	if is_hit:
		parts.append("预落点" if center_caption == "基础位移" else ("已防御" if hit_defended else ("筹码清零!" if _is_greed() else "命中!")))
	return "  ·  ".join(parts)

func _draw_local_rim_badge(center: Vector2, radius: float, seat: Dictionary, is_hit: bool) -> void:
	var greed := _is_greed()
	var caption := _local_rim_caption(seat, is_hit)
	var font_size := 13
	var text_width := _ui_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var badge_w := maxf(184.0, text_width + 28.0)
	var badge_h := 28.0
	var pos := Vector2(center.x - badge_w * 0.5, center.y + radius + 24.0)
	var rect := Rect2(pos, Vector2(badge_w, badge_h))

	var bg: Color
	var fg: Color
	var border: Color
	if greed:
		bg = OXBLOOD if is_hit else CHARCOAL_DEEP
		fg = GOLD_BRIGHT
		border = GOLD_BRIGHT if is_hit else GOLD_MID
	else:
		bg = Color("f9ebe9") if is_hit else Ink.INK
		fg = OXBLOOD if is_hit else Ink.PAPER_CARD
		border = OXBLOOD if is_hit else Ink.INK

	draw_rect(Rect2(rect.position + Vector2(3.0, 4.0), rect.size), Color(OXBLOOD if greed else Ink.INK, 0.35), true)
	draw_rect(rect, bg, true)
	draw_rect(rect, border, false, 1.8)
	Ink.draw_centered_text(self, _ui_font, caption, rect.get_center(), font_size, fg)

func _deck_transform(center: Vector2, radius: float) -> Transform2D:
	var deck_pos := center + Vector2(-radius * 1.18, radius * 0.72)
	return Transform2D(-0.18, deck_pos)

func _draw_deck(center: Vector2, radius: float) -> void:
	var xf := _deck_transform(center, radius)
	var rect := Rect2(-DECK_SIZE * 0.5, DECK_SIZE)
	for layer in range(3, 0, -1):
		var sheet := xf
		sheet.origin += Vector2(float(layer) * 1.5, float(layer) * 2.2)
		draw_set_transform_matrix(sheet)
		draw_rect(rect, Ink.PAPER_CARD, true)
		draw_rect(rect, Ink.INK, false, 1.2)
	draw_set_transform_matrix(xf)
	_draw_card_back_mini(rect, 1)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_deal_flights(center: Vector2, radius: float) -> void:
	var deck := _deck_transform(center, radius)
	for flight in _opponent_deals:
		_draw_dealing_card(deck, flight["target"], flight["extent"], flight["card"], float(flight["progress"]))
	for flight in self_deals:
		if float(flight["progress"]) <= 0.25:
			continue
		var progress := smoothstep(0.25, 1.0, float(flight["progress"]))
		var to_local := get_global_transform().affine_inverse()
		var target := to_local * Transform2D(float(flight["angle"]), Vector2(flight["target"]))
		_draw_dealing_card(deck, target, Vector2(flight["extent"]), flight["card"], progress)

func _draw_dealing_card(deck: Transform2D, target: Transform2D, extent: Vector2,
		card: Dictionary, progress: float) -> void:
	var pose := deck.interpolate_with(target, progress)
	pose.origin.y -= sin(progress * PI) * 32.0
	var card_size := DECK_SIZE.lerp(extent, progress)
	if progress > 0.45 and progress < 0.78:
		var turn := inverse_lerp(0.45, 0.78, progress)
		card_size.x *= maxf(0.08, absf(cos(turn * PI)))
	_draw_table_card(pose, card_size, card, progress >= 0.62)

func _draw_hovered_detail(_center: Vector2) -> void:
	var target_seat: Dictionary = {}
	for s_var in seats:
		var s: Dictionary = s_var
		if int(s.get("id", -1)) == _hovered_seat_id:
			target_seat = s
			break
	if target_seat.is_empty():
		return
	var cards: Array = target_seat.get("cards", [])
	if cards.size() <= 5 or not _seat_plate_rects.has(_hovered_seat_id):
		return
	var greed := _is_greed()
	var base_r: Rect2 = _seat_plate_rects[_hovered_seat_id]
	var cw := 32.0
	var ch := 42.0
	var gap := 6.0
	var cols := mini(cards.size(), 8)
	var rows := ceili(float(cards.size()) / 8.0)
	var pop_w := maxf(200.0, float(cols) * cw + float(cols - 1) * gap + 24.0)
	var pop_h := 34.0 + float(rows) * ch + float(rows - 1) * 6.0 + 16.0
	var px := clampf(base_r.get_center().x - pop_w * 0.5, 16.0, size.x - pop_w - 16.0)
	var py := base_r.position.y - pop_h - 10.0
	if py < 90.0:
		py = base_r.end.y + 10.0
	var pop := Rect2(Vector2(px, py), Vector2(pop_w, pop_h))
	Ink.draw_hatch_shadow(self, pop, Vector2(6.0, 6.0), Color(Ink.INK, 0.30), 5.0)
	Ink.draw_pen_rect(self, pop, CHARCOAL_DEEP if greed else Ink.PAPER_CARD,
		GOLD_MID if greed else Ink.INK, 2.0, _hovered_seat_id * 11, 0.6, 1.5, true)
	draw_string(_ui_font, pop.position + Vector2(12.0, 22.0),
		"%s  完整公开手牌（%d）" % [str(target_seat.get("name", "?")), cards.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD_BRIGHT if greed else OXBLOOD)
	for i in range(cards.size()):
		@warning_ignore("integer_division")
		var r_idx: int = i / 8
		var c_idx: int = i % 8
		var cr := Rect2(pop.position + Vector2(12.0 + float(c_idx) * (cw + gap), 32.0 + float(r_idx) * (ch + 6.0)), Vector2(cw, ch))
		var c: Dictionary = cards[i]
		if bool(c.get("face_up", false)):
			_draw_card_face_mini(cr, c, false, 1.0)
		else:
			_draw_card_back_mini(cr, int(c.get("quantity", 1)), 1.0)

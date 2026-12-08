extends RefCounted
## 统一管理大厅手绘水彩头像（6 个角色 × 成员红圈 / 房主金圈），
## 并为同一房间提供稳定的随机分配：6 人及以内不重复，超过 6 人时均衡重复。

const AVATAR_COUNT := 6

const MEMBER_TEXTURES: Array[Texture2D] = [
	preload("res://assets/avatars/member/avatar_01.png"),
	preload("res://assets/avatars/member/avatar_02.png"),
	preload("res://assets/avatars/member/avatar_03.png"),
	preload("res://assets/avatars/member/avatar_04.png"),
	preload("res://assets/avatars/member/avatar_05.png"),
	preload("res://assets/avatars/member/avatar_06.png"),
]

const OWNER_TEXTURES: Array[Texture2D] = [
	preload("res://assets/avatars/owner/avatar_01.png"),
	preload("res://assets/avatars/owner/avatar_02.png"),
	preload("res://assets/avatars/owner/avatar_03.png"),
	preload("res://assets/avatars/owner/avatar_04.png"),
	preload("res://assets/avatars/owner/avatar_05.png"),
	preload("res://assets/avatars/owner/avatar_06.png"),
]

static var _room_key: String = ""
static var _rng: RandomNumberGenerator = null
static var _assignments: Dictionary = {}

static func sync_room_members(room_key: String, member_ids: Array[int]) -> void:
	if _rng == null or room_key != _room_key:
		_room_key = room_key
		_assignments.clear()
		_rng = RandomNumberGenerator.new()
		if room_key.is_empty():
			_rng.randomize()
		else:
			_rng.seed = hash("turn_lobby_avatars_" + room_key)

	var active_set: Dictionary = {}
	for mid in member_ids:
		active_set[mid] = true

	var stale_ids: Array = []
	for existing_id in _assignments.keys():
		if not active_set.has(existing_id):
			stale_ids.append(existing_id)
	for stale_id in stale_ids:
		_assignments.erase(stale_id)

	for mid in member_ids:
		if _assignments.has(mid):
			continue
		var counts: Array[int] = []
		counts.resize(AVATAR_COUNT)
		for i in range(AVATAR_COUNT):
			counts[i] = 0
		for assigned_idx in _assignments.values():
			var idx: int = posmod(int(assigned_idx), AVATAR_COUNT)
			counts[idx] += 1

		var min_count: int = counts[0]
		for i in range(1, AVATAR_COUNT):
			if counts[i] < min_count:
				min_count = counts[i]

		var candidates: Array[int] = []
		for i in range(AVATAR_COUNT):
			if counts[i] == min_count:
				candidates.append(i)

		var pick: int = candidates[_rng.randi_range(0, candidates.size() - 1)]
		_assignments[mid] = pick

static func avatar_index_for(member_id: int) -> int:
	if _assignments.has(member_id):
		return posmod(int(_assignments[member_id]), AVATAR_COUNT)
	return posmod(member_id, AVATAR_COUNT)

static func texture_for(avatar_idx: int, is_owner: bool = false) -> Texture2D:
	var idx: int = posmod(avatar_idx, AVATAR_COUNT)
	return OWNER_TEXTURES[idx] if is_owner else MEMBER_TEXTURES[idx]

static func draw_avatar(canvas: CanvasItem, center: Vector2, radius: float,
		avatar_idx: int, is_owner: bool = false, is_offline: bool = false) -> void:
	var tex: Texture2D = texture_for(avatar_idx, is_owner)
	if tex == null:
		return
	var rect := Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
	var tint := Color(0.65, 0.65, 0.65, 0.45) if is_offline else Color.WHITE
	canvas.draw_texture_rect(tex, rect, false, tint)

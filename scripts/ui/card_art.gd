extends RefCounted
## 统一管理卡牌贴图资源（+1 / -1 / 防御 / 变化 / 超级），供手牌、暗市商店与圆桌共用

const TEX_PLUS1: Texture2D = preload("res://assets/cards/card_plus1.png")
const TEX_MINUS1: Texture2D = preload("res://assets/cards/card_minus1.png")
const TEX_DEFENSE: Texture2D = preload("res://assets/cards/card_defense.png")
const TEX_CHANGE: Texture2D = preload("res://assets/cards/card_change.png")
const TEX_SUPER: Texture2D = preload("res://assets/cards/card_super.png")
const TEX_BACK: Texture2D = preload("res://assets/cards/card_back.png")

static func texture_for_back() -> Texture2D:
	return TEX_BACK

static func texture_for_hand(kind: String, value: int = 1) -> Texture2D:
	match kind:
		"defense":
			return TEX_DEFENSE
		"change":
			return TEX_CHANGE
		"super":
			return TEX_SUPER
		_:
			if value > 0:
				return TEX_PLUS1
			if value < 0:
				return TEX_MINUS1
			return null

static func texture_for_table_card(card: Dictionary) -> Texture2D:
	var caption: String = str(card.get("caption", ""))
	match caption:
		"防御", "防御卡":
			return TEX_DEFENSE
		"变化", "变化卡":
			return TEX_CHANGE
		"超级", "超级卡":
			return TEX_SUPER
		"+1", "1":
			return TEX_PLUS1
		"-1":
			return TEX_MINUS1
	if card.has("value"):
		var v: int = int(card["value"])
		if v > 0:
			return TEX_PLUS1
		if v < 0:
			return TEX_MINUS1
	return null

static func fitted_rect(tex: Texture2D, bounds: Rect2) -> Rect2:
	if tex == null or bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return bounds
	var ts: Vector2 = tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return bounds
	var scale: float = minf(bounds.size.x / ts.x, bounds.size.y / ts.y)
	var draw_size: Vector2 = ts * scale
	var pos: Vector2 = bounds.position + (bounds.size - draw_size) * 0.5
	return Rect2(pos, draw_size)

extends RefCounted
## 昵称只是展示属性；客户端和专服共用格式规则。
const MAX_LENGTH := 20

static func normalize(value: Variant) -> String:
	if not value is String:
		return ""
	var name: String = value.strip_edges()
	if name.length() > MAX_LENGTH:
		return ""
	for index in name.length():
		var code := name.unicode_at(index)
		if code < 32 or code == 127 or code in [0x2028, 0x2029]:
			return ""
	return name

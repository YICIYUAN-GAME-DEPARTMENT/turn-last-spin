extends RefCounted
## 每台电脑首次启动的新手教程状态持久化（user://turn_onboarding.cfg）

const CONFIG_PATH := "user://turn_onboarding.cfg"
const SECTION := "onboarding"

static func should_prompt() -> bool:
	if OS.get_cmdline_user_args().has("--turn-tutorial-prompt"):
		return true
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return true
	return not bool(cfg.get_value(SECTION, "prompted", false))

static func is_completed() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return false
	return bool(cfg.get_value(SECTION, "completed", false))

static func mark_prompted() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value(SECTION, "prompted", true)
	cfg.save(CONFIG_PATH)

static func mark_completed() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value(SECTION, "prompted", true)
	cfg.set_value(SECTION, "completed", true)
	cfg.save(CONFIG_PATH)

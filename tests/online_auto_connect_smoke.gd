extends SceneTree
## 选择联机模式后应自动拨号；失败后回退到手填地址表单。

const ClientScene = preload("res://scenes/main.tscn")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# TEST-NET-1 不可路由，用来让自动连接停在 connecting 状态，避免依赖真实专服。
	ProjectSettings.set_setting("turn/network/server_address", "192.0.2.1")
	ProjectSettings.set_setting("turn/network/server_port", "24680")
	var scene := ClientScene.instantiate()
	root.add_child(scene)
	await process_frame
	var view = scene
	var game = scene.get_node("Session")
	view._on_online_game()
	await process_frame
	if game.phase != "connecting":
		_fail("选择联机模式后没有自动发起连接：%s" % game.phase)
		return
	if not view.connect_stage.visible:
		_fail("自动拨号时没有显示连接阶段")
		return
	if view.connection_row.visible or view.host_button.visible:
		_fail("自动拨号时仍显示了手动地址表单")
		return
	if not view.connect_zone_tag.text.contains("AUTO DIAL"):
		_fail("自动拨号时阶段标识没有切换")
		return
	if not view.network_hint.text.contains("自动"):
		_fail("自动拨号时没有显示自动连接提示")
		return
	game.disconnect_server()
	await process_frame
	if game.phase != "offline":
		_fail("取消自动连接后没有回到离线状态")
		return
	if not view.connection_row.visible or not view.host_button.visible:
		_fail("自动连接失败后没有回退到手填地址表单")
		return
	if not view.connect_zone_tag.text.contains("LINE PARAMETERS"):
		_fail("回退后阶段标识没有恢复")
		return
	print("TURN_AUTO_CONNECT_OK")
	scene.queue_free()
	await process_frame
	quit()

func _fail(message: String) -> void:
	push_error(message)
	print("TURN_AUTO_CONNECT_FAIL: " + message)
	quit(1)

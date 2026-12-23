extends SceneTree

const LanSession := preload("res://scripts/lan_session.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var session := LanSession.new()
	root.add_child(session)
	var result: Error = session.host(24567, 2)
	if result != OK:
		push_error("LAN host smoke test failed: %s" % error_string(result))
		quit(1)
		return
	if not session.is_host():
		push_error("LAN session did not enter host state")
		quit(1)
		return
	if not session.connected_peer_ids().is_empty():
		push_error("Fresh LAN host unexpectedly has connected peers")
		quit(1)
		session.close()
		return
	session.close()
	if session.is_host():
		push_error("LAN session remained active after close")
		quit(1)
		return
	print("LAN transport host/close smoke test passed")
	quit(0)

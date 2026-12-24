extends SceneTree

const LanSession := preload("res://scripts/lan_session.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var session := LanSession.new()
	root.add_child(session)
	var disconnected := MultiplayerPeer.CONNECTION_DISCONNECTED

	var invalid_port: Error = session.host(80, 2)
	if invalid_port != ERR_INVALID_PARAMETER or session.get_connection_status() != disconnected:
		push_error("LAN host accepted an invalid port or left a peer active")
		quit(1)
		return
	var invalid_address: Error = session.join("   ", 24567)
	if invalid_address != ERR_INVALID_PARAMETER or session.get_connection_status() != disconnected:
		push_error("LAN client accepted an empty address or left a peer active")
		quit(1)
		return

	var result: Error = session.host(24567, 2)
	if result != OK:
		push_error("LAN host smoke test failed: %s" % error_string(result))
		quit(1)
		return
	if not session.is_host():
		push_error("LAN session did not enter host state")
		quit(1)
		return
	session.start_match("desert", 20)
	if session.match_map_id != "desert" or session.match_player_count != 20:
		push_error("LAN host did not retain selected match settings")
		session.close()
		quit(1)
		return
	session.start_match("unknown-map", 50)
	if session.match_map_id != "desert" or session.match_player_count != 20:
		push_error("LAN host accepted invalid match settings")
		session.close()
		quit(1)
		return
	if session.local_peer_id() != 1 or session.peer_count() != 0 or not session.connected_peer_ids().is_empty():
		push_error("Fresh LAN host reported unexpected peer state")
		session.close()
		quit(1)
		return
	if LanSession.bots_needed(40, 8) != 31 or LanSession.bots_needed(10, 0) != 9 or LanSession.bots_needed(10, 8) != 1:
		push_error("LAN bot count did not account for the host and connected clients")
		session.close()
		quit(1)
		return
	if LanSession.bots_needed(0, 2) != 0 or LanSession.bots_needed(10, -1) != 0:
		push_error("LAN bot count accepted invalid inputs")
		session.close()
		quit(1)
		return

	session.close()
	if session.is_host() or session.local_peer_id() != 0 or session.peer_count() != 0:
		push_error("LAN session retained state after close")
		quit(1)
		return
	print("LAN transport validation and host/close smoke tests passed")
	quit(0)

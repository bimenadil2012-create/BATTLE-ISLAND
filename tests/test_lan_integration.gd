extends SceneTree

const LanSession := preload("res://scripts/lan_session.gd")
const LanMatchSync := preload("res://scripts/lan_match_sync.gd")
const TEST_PORT := 24678

var session: Node
var sync: Node
var received := {"snapshot": false, "zone": false, "loot": false, "result": false}
var action_received := false
var client_acknowledged := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not ["host", "client"].has(args[0]):
		push_error("Pass either host or client as a user argument")
		quit(2)
		return
	session = LanSession.new()
	session.name = "LanSessionTest"
	root.add_child(session)
	sync = Node.new()
	sync.name = "LanMatchSyncTest"
	sync.set_script(LanMatchSync)
	sync.set_multiplayer_authority(1)
	root.add_child(sync)
	if args[0] == "host":
		await _run_host()
	else:
		await _run_client()

func _run_host() -> void:
	sync.player_action_received.connect(_on_player_action)
	var result: Error = session.host(TEST_PORT, 2)
	if result != OK:
		push_error("Integration host failed to start: %s" % error_string(result))
		quit(1)
		return
	var deadline := Time.get_ticks_msec() + 10000
	while not client_acknowledged and Time.get_ticks_msec() < deadline:
		await process_frame
	if not client_acknowledged:
		push_error("Host did not receive the client's acknowledgement after all packets")
		session.close()
		quit(1)
		return
	session.close()
	print("LAN host/client RPC integration passed")
	quit(0)

func _on_player_action(peer_id: int, action: String) -> void:
	if peer_id <= 1:
		return
	if action == "switch":
		client_acknowledged = true
		return
	if action != "reload":
		return
	action_received = true
	sync.broadcast_snapshot([{
		"id": peer_id, "position": Vector3(2.0, 0.0, 3.0),
		"yaw": 0.25, "health": 90.0, "alive": true
	}])
	sync.broadcast_world_state({
		"radius": 60.0, "centre": Vector2.ZERO, "phase": 1,
		"timer": 30.0, "shrinking": true, "damage": 2.0
	})
	sync.broadcast_loot_state([
		{"id": 7, "kind": "medkit", "position": Vector3(4.0, 0.1, 5.0)}
	])
	sync.broadcast_match_result({"kind": "finished", "winner_id": peer_id})

func _run_client() -> void:
	sync.snapshot_received.connect(func(_packet: Dictionary) -> void: received.snapshot = true)
	sync.world_state_received.connect(func(_state: Dictionary) -> void: received.zone = true)
	sync.loot_state_received.connect(func(_items: Array) -> void: received.loot = true)
	sync.match_result_received.connect(func(_result: Dictionary) -> void: received.result = true)
	var result: Error = session.join("127.0.0.1", TEST_PORT)
	if result != OK:
		push_error("Integration client failed to start: %s" % error_string(result))
		quit(1)
		return
	var deadline := Time.get_ticks_msec() + 8000
	while not session.is_connected_to_session() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not session.is_connected_to_session():
		push_error("Integration client could not connect to localhost host")
		session.close()
		quit(1)
		return
	sync.send_player_action("reload")
	while not (received.snapshot and received.zone and received.loot and received.result) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not (received.snapshot and received.zone and received.loot and received.result):
		push_error("Client did not receive all authoritative match packets: %s" % str(received))
		session.close()
		quit(1)
		return
	sync.send_player_action("switch")
	session.close()
	print("LAN client received snapshot, zone, loot, and match result")
	quit(0)

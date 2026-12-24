extends SceneTree

const LanMatchSync := preload("res://scripts/lan_match_sync.gd")

func _initialize() -> void:
	var valid_actor := {
		"id": 2,
		"position": Vector3(12.0, 1.0, -8.0),
		"yaw": 0.5,
		"health": 85.0,
		"alive": true
	}
	var valid_packet := {"tick": 1, "actors": [valid_actor]}
	if not LanMatchSync.is_valid_snapshot(valid_packet):
		push_error("Valid LAN snapshot was rejected")
		quit(1)
		return
	if not LanMatchSync.is_newer_snapshot(valid_packet, 0):
		push_error("A newer snapshot was rejected")
		quit(1)
		return
	if LanMatchSync.is_newer_snapshot(valid_packet, 1):
		push_error("A duplicate snapshot tick was accepted")
		quit(1)
		return
	if LanMatchSync.is_newer_snapshot({"tick": 0, "actors": []}, 0):
		push_error("A zero snapshot tick was accepted")
		quit(1)
		return

	var missing_field := {"tick": 2, "actors": [{"id": 3}]}
	if LanMatchSync.is_valid_snapshot(missing_field):
		push_error("Incomplete actor snapshot was accepted")
		quit(1)
		return

	var duplicate_ids := {"tick": 3, "actors": [valid_actor, valid_actor.duplicate(true)]}
	if LanMatchSync.is_valid_snapshot(duplicate_ids):
		push_error("Duplicate actor IDs were accepted")
		quit(1)
		return

	var invalid_health := valid_actor.duplicate(true)
	invalid_health.health = 140.0
	if LanMatchSync.is_valid_snapshot({"tick": 4, "actors": [invalid_health]}):
		push_error("Out-of-range health was accepted")
		quit(1)
		return
	var invalid_inventory := valid_actor.duplicate(true)
	invalid_inventory["armor"] = 140.0
	if LanMatchSync.is_valid_snapshot({"tick": 6, "actors": [invalid_inventory]}):
		push_error("Out-of-range armor was accepted")
		quit(1)
		return
	invalid_inventory = valid_actor.duplicate(true)
	invalid_inventory["medkits"] = 99
	if LanMatchSync.is_valid_snapshot({"tick": 7, "actors": [invalid_inventory]}):
		push_error("Out-of-range medkit count was accepted")
		quit(1)
		return

	var invalid_position := valid_actor.duplicate(true)
	invalid_position.position = Vector3(10001.0, 0.0, 0.0)
	if LanMatchSync.is_valid_snapshot({"tick": 5, "actors": [invalid_position]}):
		push_error("Out-of-range actor position was accepted")
		quit(1)
		return

	var input_limiter := LanMatchSync.new()
	if not input_limiter._accept_input(2, 1000):
		push_error("The first client input packet was rejected")
		quit(1)
		return
	if input_limiter._accept_input(2, 1010):
		push_error("Client input rate limit did not reject a rapid packet")
		quit(1)
		return
	if not input_limiter._accept_input(2, 1025):
		push_error("Client input rate limit rejected a packet after 25 ms")
		quit(1)
		return
	if input_limiter._accept_input(1, 1100) or input_limiter._accept_input(3, -1):
		push_error("Client input limiter accepted an invalid peer or timestamp")
		quit(1)
		return
	input_limiter.free()

	if not LanMatchSync._valid_input(Vector2(0.5, -0.5), 0.2, 0.1):
		push_error("Valid player input was rejected")
		quit(1)
		return
	if LanMatchSync._valid_input(Vector2(4.0, 0.0), 0.2, 0.1):
		push_error("Out-of-range movement input was accepted")
		quit(1)
		return

	var valid_world := {"tick": 1, "zone": {
		"radius": 55.0, "centre": Vector2.ZERO, "phase": 0,
		"timer": 45.0, "shrinking": false, "damage": 1.0
	}}
	if not LanMatchSync.is_valid_world_state(valid_world) or not LanMatchSync.is_newer_world_state(valid_world, 0):
		push_error("A valid authoritative zone state was rejected")
		quit(1)
		return
	if LanMatchSync.is_newer_world_state(valid_world, 1):
		push_error("A duplicate zone state tick was accepted")
		quit(1)
		return
	var invalid_zone := valid_world.duplicate(true)
	invalid_zone.zone.radius = 900.0
	if LanMatchSync.is_valid_world_state(invalid_zone):
		push_error("An out-of-range safe-zone radius was accepted")
		quit(1)
		return
	invalid_zone = valid_world.duplicate(true)
	invalid_zone.zone.phase = 99
	if LanMatchSync.is_valid_world_state(invalid_zone):
		push_error("An invalid safe-zone phase was accepted")
		quit(1)
		return

	var valid_loot := {"tick": 1, "items": [
		{"id": 0, "kind": "medkit", "position": Vector3(1.0, 0.1, 2.0)},
		{"id": 1, "kind": "rifle", "position": Vector3(-3.0, 0.1, 4.0)}
	]}
	if not LanMatchSync.is_valid_loot_state(valid_loot) or not LanMatchSync.is_newer_loot_state(valid_loot, 0):
		push_error("A valid authoritative loot state was rejected")
		quit(1)
		return
	if LanMatchSync.is_newer_loot_state(valid_loot, 1):
		push_error("A duplicate loot state tick was accepted")
		quit(1)
		return
	var bad_loot := valid_loot.duplicate(true)
	bad_loot.items[0].kind = "unknown"
	if LanMatchSync.is_valid_loot_state(bad_loot):
		push_error("An unknown loot kind was accepted")
		quit(1)
		return
	bad_loot = valid_loot.duplicate(true)
	bad_loot.items[0].position = Vector3(20000.0, 0.0, 0.0)
	if LanMatchSync.is_valid_loot_state(bad_loot):
		push_error("An out-of-range loot position was accepted")
		quit(1)
		return
	if not LanMatchSync.is_valid_match_result({"kind": "eliminated", "place": 3}):
		push_error("A valid elimination result was rejected")
		quit(1)
		return
	if not LanMatchSync.is_valid_match_result({"kind": "finished", "winner_id": 2}):
		push_error("A valid final result was rejected")
		quit(1)
		return
	if LanMatchSync.is_valid_match_result({"kind": "eliminated", "place": 0}):
		push_error("An invalid elimination place was accepted")
		quit(1)
		return
	if not LanMatchSync.is_valid_player_action("reload") or not LanMatchSync.is_valid_player_action("heal") or not LanMatchSync.is_valid_player_action("switch"):
		push_error("A supported player action was rejected")
		quit(1)
		return
	if LanMatchSync.is_valid_player_action("set_health") or LanMatchSync.is_valid_player_action("teleport"):
		push_error("An unsupported player action was accepted")
		quit(1)
		return
	var inventory_actor := valid_actor.duplicate(true)
	inventory_actor["guns"] = {"pistol": {"mag": 8, "reserve": 24}, "rifle": {"mag": 30, "reserve": 60}}
	if not LanMatchSync.is_valid_snapshot({"tick": 8, "actors": [inventory_actor]}):
		push_error("A valid multi-weapon inventory snapshot was rejected")
		quit(1)
		return
	inventory_actor["guns"] = {"laser": {"mag": 8, "reserve": 24}}
	if LanMatchSync.is_valid_snapshot({"tick": 9, "actors": [inventory_actor]}):
		push_error("An unknown weapon in inventory was accepted")
		quit(1)
		return
	inventory_actor["guns"] = {"rifle": {"mag": 999, "reserve": 24}}
	if LanMatchSync.is_valid_snapshot({"tick": 10, "actors": [inventory_actor]}):
		push_error("Out-of-range ammunition in inventory was accepted")
		quit(1)
		return

	print("LAN match protocol validation tests passed")
	quit(0)

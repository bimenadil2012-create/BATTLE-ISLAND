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

	var invalid_position := valid_actor.duplicate(true)
	invalid_position.position = Vector3(10001.0, 0.0, 0.0)
	if LanMatchSync.is_valid_snapshot({"tick": 5, "actors": [invalid_position]}):
		push_error("Out-of-range actor position was accepted")
		quit(1)
		return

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

	print("LAN match protocol validation tests passed")
	quit(0)

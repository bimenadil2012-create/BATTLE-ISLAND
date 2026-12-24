extends SceneTree
## Smoke test: verify the real match scene creates a world, player, camera and HUD.

const Settings := preload("res://scripts/settings.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Settings.map_id = "island"
	Settings.player_count = 10
	var packed := load("res://scenes/game.tscn") as PackedScene
	assert(packed != null, "game.tscn failed to load")
	var game := packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	assert(game.map != null, "map was not created")
	assert(game.player != null, "local player was not created")
	assert(game.player.camera != null, "player camera was not created")
	assert(game.get_viewport().get_camera_3d() == game.player.camera, "player camera is not active")
	assert(game.hud != null, "HUD was not created")
	assert(game.controls != null, "touch controls were not created")
	print("GAME_BOOT_OK: map, player, active camera, HUD and touch controls are ready")
	quit(0)

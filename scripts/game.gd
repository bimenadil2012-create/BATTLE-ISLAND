extends Node3D
## ساحة تدريب لاختبار الحركة (ليست الخريطة النهائية).

const Player := preload("res://scripts/player.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")
const MENU := "res://scenes/main_menu.tscn"

var player: CharacterBody3D
var controls: Control

func _ready() -> void:
	_build_world()
	var layer := CanvasLayer.new()
	add_child(layer)
	controls = TouchControls.new()
	layer.add_child(controls)

	player = Player.new()
	player.controls = controls
	player.position = Vector3(0, 0.1, 8)
	add_child(player)

	controls.looked.connect(player.look)
	controls.jump_pressed.connect(_on_jump)
	controls.crouch_pressed.connect(_on_crouch)
	controls.view_pressed.connect(player.toggle_view)
	controls.menu_pressed.connect(_to_menu)

func _on_jump() -> void:
	player.jump()
	_sync_crouch()

func _on_crouch() -> void:
	player.toggle_crouch()
	_sync_crouch()

func _sync_crouch() -> void:
	controls.crouching = player.crouching
	controls.queue_redraw()

func _to_menu() -> void:
	get_tree().change_scene_to_file.call_deferred(MENU)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_to_menu()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and controls:
		controls.reset()

func _build_world() -> void:
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)

	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), Color("5f8a4a"))
	# صناديق للقفز.
	_box(Vector3(-4, 0.3, 0), Vector3(2, 0.6, 2), Color("b08d57"))
	_box(Vector3(-6.5, 0.6, 0), Vector3(2, 1.2, 2), Color("9c7a48"))
	# ممر منخفض لاختبار الانحناء.
	_box(Vector3(5, 1.6, 0), Vector3(3, 0.4, 3), Color("8a8f96"))
	_box(Vector3(3.6, 0.7, 0), Vector3(0.3, 1.4, 3), Color("767b82"))
	_box(Vector3(6.4, 0.7, 0), Vector3(0.3, 1.4, 3), Color("767b82"))
	# منحدر وجدران.
	_box(Vector3(0, 0.7, -10), Vector3(4, 0.3, 7), Color("a3a3a3"), Vector3(14, 0, 0))
	for i in 8:
		var angle := TAU * i / 8.0
		_box(Vector3(cos(angle) * 20, 1.5, sin(angle) * 20), Vector3(3, 3, 3), Color("b9b2a3"))

func _box(at: Vector3, dimensions: Vector3, color: Color, tilt := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation_degrees = tilt
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	body.add_child(instance)
	add_child(body)

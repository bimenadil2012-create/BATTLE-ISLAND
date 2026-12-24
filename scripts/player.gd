extends "res://scripts/combatant.gd"
## اللاعب: حركة وتصويب وكاميرا بمنظور أول (FPP) وثالث (TPP).

const Settings := preload("res://scripts/settings.gd")
const WALK_SPEED := 5.5
const CROUCH_SPEED := 2.5
const AIM_SPEED := 3.0
const JUMP_VELOCITY := 5.0
const TPP_DISTANCE := 3.5
const LOOK_SPEED := 0.005

var controls: Control
var first_person := false
var aiming := false
var _jump_queued := false
var _shot_queued := false
var _head := Node3D.new()
var _arm := SpringArm3D.new()
var camera := Camera3D.new()

func _ready() -> void:
	setup_body(Color("c9573a"))
	add_child(_head)
	_arm.add_excluded_object(get_rid())
	_arm.collision_mask = 1
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	_arm.shape = probe
	_head.add_child(_arm)
	camera.far = 260.0
	_arm.add_child(camera)
	camera.make_current()
	_head.position.y = STAND_HEIGHT - 0.2
	_apply_view()

func look(delta: Vector2) -> void:
	var speed := LOOK_SPEED * Settings.sensitivity * (0.5 if aiming else 1.0)
	rotate_y(-delta.x * speed)
	_head.rotation.x = clampf(_head.rotation.x - delta.y * speed, -1.3, 1.2)

## يحفظ الضغطة حتى يصبح السلاح جاهزًا.
func pull_trigger() -> void:
	_shot_queued = true

func jump() -> void:
	if crouching:
		toggle_crouch()
	elif is_on_floor():
		_jump_queued = true

func toggle_crouch() -> void:
	# لا يقف اللاعب إذا كان فوقه سقف.
	if crouching and test_move(global_transform, Vector3.UP * (STAND_HEIGHT - CROUCH_HEIGHT)):
		return
	crouching = not crouching
	var height := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	set_height(height)
	_head.position.y = height - 0.2

func toggle_view() -> void:
	first_person = not first_person
	_apply_view()

func toggle_aim() -> void:
	aiming = not aiming
	_apply_view()

func _apply_view() -> void:
	body_mesh.visible = not first_person
	var distance := 1.8 if aiming else TPP_DISTANCE
	_arm.spring_length = 0.0 if first_person else distance
	_arm.position = Vector3.ZERO if first_person else Vector3(0.6, 0.3, 0)
	camera.fov = 45.0 if aiming else 75.0

## النقطة التي تشير إليها علامة التصويب في منتصف الشاشة.
func aim_point() -> Vector3:
	var forward := -camera.global_transform.basis.z
	var from := camera.global_position
	# نبدأ أمام اللاعب حتى لا تصيب الطلقة ما خلفه.
	from += forward * maxf((eye() - from).dot(forward), 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * 150.0, 3, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else from + forward * 150.0

func on_hit() -> void:
	game.hud.hit()

func on_hurt(source: Node) -> void:
	game.hud.hurt(source)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	tick_timers(delta)
	var firing := _shot_queued or (controls and controls.firing)
	var lan_client := LANSession.is_connected_to_session() and not LANSession.is_host()
	if firing and not lan_client:
		if fire_at(aim_point(), 0.0 if aiming else 0.012):
			_shot_queued = false
			game.hud.shot()
		elif reload_left > 0.0:
			_shot_queued = false
	elif lan_client and firing:
		# العميل يطلب الإطلاق فقط؛ المضيف يتحقق من الذخيرة والتصادم والضرر.
		_shot_queued = false
	if not is_on_floor():
		velocity += get_gravity() * delta
	if _jump_queued:
		velocity.y = JUMP_VELOCITY
		_jump_queued = false
	var input: Vector2 = controls.move if controls else Vector2.ZERO
	var direction := transform.basis * Vector3(input.x, 0, input.y)
	var speed := CROUCH_SPEED if crouching else (AIM_SPEED if aiming else WALK_SPEED)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	move_and_slide()
	if game and game.has_method("send_lan_input"):
		game.send_lan_input(input, rotation.y, _head.rotation.x, firing)
	animate_visual(delta, input.length() > 0.1)

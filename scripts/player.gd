extends CharacterBody3D
## اللاعب: حركة وقفز وانحناء وكاميرا بمنظور أول (FPP) وثالث (TPP).
## الشكل مجسم مؤقت.

const WALK_SPEED := 5.5
const CROUCH_SPEED := 2.5
const JUMP_VELOCITY := 5.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.1
const TPP_DISTANCE := 3.5
const LOOK_SPEED := 0.005

var controls: Control
var crouching := false
var first_person := false
var _jump_queued := false

var _shape := CapsuleShape3D.new()
var _collider := CollisionShape3D.new()
var _body := MeshInstance3D.new()
var _head := Node3D.new()
var _arm := SpringArm3D.new()
var camera := Camera3D.new()

func _ready() -> void:
	_shape.radius = 0.35
	_collider.shape = _shape
	add_child(_collider)

	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("c9573a")
	mesh.material = material
	_body.mesh = mesh
	add_child(_body)
	# علامة توضح اتجاه الوجه.
	var visor := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.14, 0.1)
	visor.mesh = box
	visor.position = Vector3(0, 0.55, -0.33)
	_body.add_child(visor)

	add_child(_head)
	_arm.add_excluded_object(get_rid())
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	_arm.shape = probe
	_head.add_child(_arm)
	camera.fov = 75.0
	_arm.add_child(camera)
	camera.make_current()

	_set_height(STAND_HEIGHT)
	_apply_view()

func look(delta: Vector2) -> void:
	rotate_y(-delta.x * LOOK_SPEED)
	_head.rotation.x = clampf(_head.rotation.x - delta.y * LOOK_SPEED, -1.3, 1.2)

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
	_set_height(CROUCH_HEIGHT if crouching else STAND_HEIGHT)

func toggle_view() -> void:
	first_person = not first_person
	_apply_view()

func _apply_view() -> void:
	_body.visible = not first_person
	_arm.spring_length = 0.0 if first_person else TPP_DISTANCE
	_arm.position = Vector3.ZERO if first_person else Vector3(0.5, 0.25, 0)

## أصل اللاعب عند قدميه.
func _set_height(height: float) -> void:
	_shape.height = height
	_collider.position.y = height / 2.0
	(_body.mesh as CapsuleMesh).height = height
	_body.position.y = height / 2.0
	_head.position.y = height - 0.2

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	if _jump_queued:
		velocity.y = JUMP_VELOCITY
		_jump_queued = false
	var input: Vector2 = controls.move if controls else Vector2.ZERO
	var direction := transform.basis * Vector3(input.x, 0, input.y)
	var speed := CROUCH_SPEED if crouching else WALK_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	move_and_slide()

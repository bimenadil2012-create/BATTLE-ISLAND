extends CharacterBody3D
## أساس مشترك بين اللاعب والـ Bots: الصحة والدرع والأسلحة وإطلاق النار.

const Weapons := preload("res://scripts/weapons.gd")
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.1
const MAX_MEDKITS := 5

var game: Node
var health := 100.0
var armor := 0.0
var medkits := 0
var kills := 0
var alive := true
var crouching := false
## لكل سلاح: الطلقات في الخزنة والاحتياطي.
var guns: Dictionary = {}
var current := ""
var cooldown := 0.0
var reload_left := 0.0
var heal_left := 0.0

var _shape := CapsuleShape3D.new()
var _collider := CollisionShape3D.new()
var body_mesh := MeshInstance3D.new()
var _left_leg: MeshInstance3D
var _right_leg: MeshInstance3D
var _left_arm: MeshInstance3D
var _right_arm: MeshInstance3D
var _walk_phase := 0.0
var _body_height := STAND_HEIGHT

func setup_body(color: Color) -> void:
	collision_layer = 2
	collision_mask = 1
	_shape.radius = 0.35
	_collider.shape = _shape
	add_child(_collider)
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	mesh.material = material
	body_mesh.mesh = mesh
	add_child(body_mesh)
	# طبقات شكلية بسيطة مولدة داخل Godot بدل الاعتماد على ملفات خارجية.
	var vest_color := color.darkened(0.38)
	var gear_color := Color("343b3d")
	_add_box_part(Vector3(0.62, 0.58, 0.34), Vector3(0, 0.05, -0.015), vest_color)
	_add_box_part(Vector3(0.56, 0.62, 0.24), Vector3(0, 0.08, 0.34), gear_color)
	_add_box_part(Vector3(0.18, 0.2, 0.12), Vector3(-0.2, -0.12, -0.2), Color("776348"))
	_add_box_part(Vector3(0.18, 0.2, 0.12), Vector3(0.2, -0.12, -0.2), Color("776348"))
	_left_leg = _add_box_part(Vector3(0.2, 0.55, 0.22), Vector3(-0.16, -0.48, 0.0), gear_color)
	_right_leg = _add_box_part(Vector3(0.2, 0.55, 0.22), Vector3(0.16, -0.48, 0.0), gear_color)
	_left_arm = _add_box_part(Vector3(0.18, 0.5, 0.2), Vector3(-0.42, 0.0, 0.0), vest_color)
	_right_arm = _add_box_part(Vector3(0.18, 0.5, 0.2), Vector3(0.42, 0.0, 0.0), vest_color)
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.42
	head.radial_segments = 12
	head.rings = 8
	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = Color("b98d70")
	head.material = head_material
	var head_node := MeshInstance3D.new()
	head_node.mesh = head
	head_node.position = Vector3(0, 0.52, 0)
	body_mesh.add_child(head_node)
	var helmet := SphereMesh.new()
	helmet.radius = 0.25
	helmet.height = 0.25
	helmet.radial_segments = 12
	helmet.rings = 6
	var helmet_material := StandardMaterial3D.new()
	helmet_material.albedo_color = gear_color
	helmet.material = helmet_material
	var helmet_node := MeshInstance3D.new()
	helmet_node.mesh = helmet
	helmet_node.position = Vector3(0, 0.72, 0.01)
	body_mesh.add_child(helmet_node)
	var visor := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.14, 0.1)
	visor.mesh = box
	visor.position = Vector3(0, 0.55, -0.33)
	body_mesh.add_child(visor)
	var gun := MeshInstance3D.new()
	var barrel := BoxMesh.new()
	barrel.size = Vector3(0.09, 0.13, 0.65)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("222428")
	barrel.material = metal
	gun.mesh = barrel
	gun.position = Vector3(0.38, 0.2, -0.3)
	body_mesh.add_child(gun)
	set_height(STAND_HEIGHT)

func _add_box_part(dimensions: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.88
	shape.material = surface
	part.mesh = shape
	part.position = at
	body_mesh.add_child(part)
	return part

## حركة مرئية خفيفة أثناء المشي.
func animate_visual(delta: float, moving: bool) -> void:
	if moving:
		_walk_phase += delta * 9.0
	var swing := sin(_walk_phase) * 0.48 if moving else 0.0
	_left_leg.rotation.x = lerpf(_left_leg.rotation.x, swing, minf(delta * 10.0, 1.0))
	_right_leg.rotation.x = lerpf(_right_leg.rotation.x, -swing, minf(delta * 10.0, 1.0))
	_left_arm.rotation.x = lerpf(_left_arm.rotation.x, -swing * 0.65, minf(delta * 10.0, 1.0))
	_right_arm.rotation.x = lerpf(_right_arm.rotation.x, swing * 0.65, minf(delta * 10.0, 1.0))
	var bob := absf(sin(_walk_phase * 2.0)) * 0.025 if moving else 0.0
	body_mesh.position.y = lerpf(body_mesh.position.y, _body_height * 0.5 + bob, minf(delta * 10.0, 1.0))

## أصل الشخصية عند قدميها.
func set_height(height: float) -> void:
	_body_height = height
	_shape.height = height
	_collider.position.y = height / 2.0
	(body_mesh.mesh as CapsuleMesh).height = height
	body_mesh.position.y = height / 2.0

func eye() -> Vector3:
	return global_position + Vector3.UP * ((CROUCH_HEIGHT if crouching else STAND_HEIGHT) - 0.2)

func center() -> Vector3:
	return global_position + Vector3.UP * (0.55 if crouching else 0.95)

func give_gun(id: String, rounds: int) -> void:
	var data: Dictionary = Weapons.DATA[id]
	if guns.has(id):
		guns[id].reserve += rounds
	else:
		var loaded := mini(rounds, int(data.mag))
		guns[id] = {"mag": loaded, "reserve": rounds - loaded}
		if current == "" or current == "pistol":
			switch_to(id)

func switch_to(id: String) -> void:
	current = id
	reload_left = 0.0
	cooldown = 0.25

func next_gun() -> void:
	var ids := guns.keys()
	if ids.size() > 1:
		switch_to(ids[(ids.find(current) + 1) % ids.size()])

func start_reload() -> void:
	if current == "" or reload_left > 0.0:
		return
	var gun: Dictionary = guns[current]
	if gun.reserve > 0 and gun.mag < int(Weapons.DATA[current].mag):
		reload_left = Weapons.DATA[current].reload
		heal_left = 0.0

func start_heal() -> void:
	if medkits > 0 and health < 100.0 and heal_left <= 0.0:
		heal_left = 3.0
		reload_left = 0.0

func tick_timers(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			var gun: Dictionary = guns[current]
			var moved := mini(int(Weapons.DATA[current].mag) - gun.mag, gun.reserve)
			gun.mag += moved
			gun.reserve -= moved
	if heal_left > 0.0:
		heal_left -= delta
		if heal_left <= 0.0:
			medkits -= 1
			health = minf(health + 60.0, 100.0)

## يطلق النار نحو نقطة. يعيد true إذا خرجت طلقة.
func fire_at(target: Vector3, extra_spread: float) -> bool:
	if not alive or current == "" or cooldown > 0.0 or reload_left > 0.0:
		return false
	var gun: Dictionary = guns[current]
	if gun.mag <= 0:
		start_reload()
		return false
	var data: Dictionary = Weapons.DATA[current]
	gun.mag -= 1
	cooldown = data.interval
	heal_left = 0.0
	var from := eye()
	var direction := (target - from).normalized()
	var spread: float = data.spread + extra_spread
	for i in int(data.pellets):
		var offset := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread
		var to: Vector3 = from + (direction + offset).normalized() * float(data.range)
		var query := PhysicsRayQueryParameters3D.create(from, to, 3, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			to = hit.position
			var other: Object = hit.collider
			if other.has_method("take_damage"):
				other.take_damage(data.damage * game.damage_scale(self, other), self)
				on_hit()
		if i == 0:
			var muzzle := global_position + global_transform.basis * Vector3(0.38, 0.0, -0.65)
			muzzle.y = from.y - 0.25
			game.tracer(muzzle, to)
	game.noise(self, data.pitch)
	return true

func take_damage(amount: float, source: Node) -> void:
	if not alive:
		return
	if source and armor > 0.0:
		var absorbed := minf(amount * 0.5, armor)
		armor -= absorbed
		amount -= absorbed
	health -= amount
	on_hurt(source)
	if health <= 0.0:
		health = 0.0
		alive = false
		if source:
			source.kills += 1
		game.on_death(self, source)

func on_hurt(_source: Node) -> void:
	pass

func on_hit() -> void:
	pass

extends "res://scripts/combatant.gd"
## خصم آلي. لا يعرف مكان أحد إلا إذا رآه أو سمعه.

const LEVELS := [
	{"sight": 35.0, "reaction": 1.3, "spread": 0.12},
	{"sight": 50.0, "reaction": 0.9, "spread": 0.08},
	{"sight": 65.0, "reaction": 0.5, "spread": 0.04},
]

var level := 1
var aggression := 0.5
var target: Node
var goal := Vector3.ZERO
var heard := Vector3.INF
var _think_left := 0.0
var _react_left := 0.0
var _strafe := 1.0
var _stuck := 0.0
var _detour := 0.0

func _ready() -> void:
	setup_body(Color.from_hsv(randf_range(0.55, 0.85), 0.5, 0.6))
	aggression = randf()
	_think_left = randf() * 0.25
	goal = global_position

func can_see(other: Node) -> bool:
	var sight: float = LEVELS[level].sight * (0.6 if other.crouching else 1.0)
	var offset: Vector3 = other.center() - eye()
	if offset.length() > sight:
		return false
	# مجال رؤية 120 درجة، إلا إذا كان الخصم قريبًا جدًا.
	if offset.length() > 6.0 and (-global_transform.basis.z).dot(offset.normalized()) < 0.5:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye(), other.center(), 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func hear(at: Vector3) -> void:
	# الصوت يعطي مكانًا تقريبيًا فقط.
	heard = at + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))

func on_hurt(source: Node) -> void:
	if source and target == null:
		hear(source.global_position)
		_think_left = 0.0

func _think() -> void:
	var seen: Node = null
	var best := INF
	for other in game.fighters:
		if other == self or not other.alive:
			continue
		var distance := global_position.distance_squared_to(other.global_position)
		if distance < best and can_see(other):
			best = distance
			seen = other
	if seen != target:
		target = seen
		_react_left = LEVELS[level].reaction * randf_range(0.8, 1.4)
	if health < 60.0 and medkits > 0 and target == null:
		start_heal()
	var zone: Node = game.zone
	var outside: bool = zone.flat_distance(global_position) > zone.radius * 0.9
	if outside:
		goal = zone.random_point_inside(0.6)
	elif target:
		_strafe = 1.0 if randf() < 0.5 else -1.0
		var away: Vector3 = (global_position - target.global_position).normalized()
		if health < 35.0 + 20.0 * (1.0 - aggression) or reload_left > 0.0:
			goal = game.map.cover_from(global_position, target.global_position)
		elif global_position.distance_to(target.global_position) > 12.0 + 25.0 * (1.0 - aggression):
			goal = target.global_position
		else:
			goal = global_position + away.cross(Vector3.UP) * 5.0 * _strafe
	elif heard != Vector3.INF and aggression > 0.3:
		goal = heard
		heard = Vector3.INF
	elif _flat(goal - global_position).length() < 2.0:
		var item: Node3D = game.nearest_loot(self, 40.0)
		goal = item.global_position if item else zone.random_point_inside(0.8)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	tick_timers(delta)
	_think_left -= delta
	if _think_left <= 0.0:
		_think_left = 0.25
		_think()
	var direction := _flat(goal - global_position)
	direction = direction.normalized() if direction.length() > 1.0 else Vector3.ZERO
	_detour = maxf(_detour - delta, 0.0)
	if _detour > 0.0:
		direction = direction.rotated(Vector3.UP, 1.7 * _strafe)
	var speed := 4.2 if heal_left <= 0.0 else 1.5
	var facing := direction
	if target and is_instance_valid(target) and target.alive:
		facing = _flat(target.global_position - global_position).normalized()
		_react_left -= delta
		if _react_left <= 0.0 and game.elapsed > game.GRACE:
			if current != "" and guns[current].mag == 0 and guns[current].reserve == 0:
				next_gun()
			fire_at(target.center(), LEVELS[level].spread)
	elif current != "" and guns[current].mag < 4:
		start_reload()
	if facing.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), minf(delta * 8.0, 1.0))

	var before := global_position
	# الخصوم البعيدون يتحركون بحساب مبسط لتوفير الأداء.
	if global_position.distance_squared_to(game.player.global_position) > 3600.0:
		var next := global_position + direction * speed * delta
		if not game.map.is_blocked(next.x, next.z):
			global_position = next
		global_position.y = game.map.height(global_position.x, global_position.z)
	else:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
		velocity.y = -2.0 if is_on_floor() else velocity.y - 9.8 * delta
		move_and_slide()
	if direction != Vector3.ZERO and _flat(global_position - before).length() < speed * delta * 0.3:
		_stuck += delta
		if _stuck > 0.5:
			_stuck = 0.0
			_detour = 0.8
			_strafe = -_strafe
	else:
		_stuck = 0.0
	animate_visual(delta, direction.length() > 0.1)

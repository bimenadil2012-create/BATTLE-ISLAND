extends Node3D
## الدائرة الآمنة المتقلصة.

## لكل مرحلة: انتظار، تقلص، نصف القطر النهائي، ضرر في الثانية.
const PHASES := [
	[45.0, 30.0, 55.0, 2.0], [30.0, 25.0, 32.0, 4.0], [25.0, 20.0, 16.0, 6.0],
	[20.0, 20.0, 6.0, 10.0], [10.0, 20.0, 0.0, 15.0],
]

var radius := 100.0
var centre := Vector2.ZERO
var phase := 0
var timer := 0.0
var shrinking := false
var damage := 1.0
var duration_scale := 1.0
var _from_radius := 100.0
var _from_centre := Vector2.ZERO
var _next_radius := 55.0
var _next_centre := Vector2.ZERO
var network_driven := false
var _wall := MeshInstance3D.new()

func start(count: int) -> void:
	# مباريات اللاعبين الأقل أقصر.
	duration_scale = clampf(0.5 + count / 80.0, 0.6, 1.0)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 60.0
	mesh.cap_top = false
	mesh.cap_bottom = false
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 0.5, 1.0, 0.22)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = glow
	_wall.mesh = mesh
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	_plan()
	_apply()

func _plan() -> void:
	var data: Array = PHASES[phase]
	timer = data[0] * duration_scale
	_next_radius = data[2]
	var room := maxf(radius - _next_radius, 0.0) * 0.6
	_next_centre = centre + Vector2.from_angle(randf() * TAU) * randf() * minf(room, 20.0)

func step(delta: float) -> void:
	if network_driven or phase >= PHASES.size():
		return
	timer -= delta
	if shrinking:
		var total: float = PHASES[phase][1] * duration_scale
		var t := clampf(1.0 - timer / total, 0.0, 1.0)
		radius = lerpf(_from_radius, _next_radius, t)
		centre = _from_centre.lerp(_next_centre, t)
		_apply()
	if timer > 0.0:
		return
	if shrinking:
		shrinking = false
		phase += 1
		if phase < PHASES.size():
			_plan()
	else:
		shrinking = true
		damage = PHASES[phase][3]
		timer = PHASES[phase][1] * duration_scale
		_from_radius = radius
		_from_centre = centre

func _apply() -> void:
	_wall.position = Vector3(centre.x, 10, centre.y)
	_wall.scale = Vector3(maxf(radius, 0.1), 1, maxf(radius, 0.1))

## يطبق العميل حالة الدائرة الموثوقة التي أرسلها المضيف.
func apply_network_state(state: Dictionary) -> void:
	if not network_driven:
		return
	radius = float(state.radius)
	centre = state.centre
	phase = int(state.phase)
	timer = float(state.timer)
	shrinking = state.shrinking
	damage = float(state.damage)
	_apply()

func flat_distance(at: Vector3) -> float:
	return Vector2(at.x, at.z).distance_to(centre)

func random_point_inside(fraction: float) -> Vector3:
	var p := centre + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * minf(radius, 80.0) * fraction
	return Vector3(p.x, 0, p.y)

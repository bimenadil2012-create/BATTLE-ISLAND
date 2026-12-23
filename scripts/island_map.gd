extends Node3D
## خريطة "الجزيرة": تلال وبحر وقرية وأشجار وصخور. تتولد من رقم ثابت.

const Door := preload("res://scripts/door.gd")
const SIZE := 200
const CELL := 2.0
## لكل خريطة طبيعة لعب مختلفة.
const MAPS := {
	"island": {
		"name": "الجزيرة (متوازنة)", "base": 3.0, "hills": 7.0, "freq": 0.022, "trees": 230, "rocks": 60,
		"sand": "c8b07a", "ground": "5d8747", "high": "7d7a62", "blocks": 0, "cover": 0,
		"loot": ["rifle", "shotgun", "medkit", "armor", "medkit", "rifle"],
		"houses": [Vector2(0, 0), Vector2(16, 6), Vector2(-15, 10), Vector2(8, -18), Vector2(-12, -15),
			Vector2(45, 35), Vector2(-50, -30), Vector2(-40, 45), Vector2(40, -45)],
	},
	"desert": {
		"name": "الصحراء (مسافات بعيدة)", "base": 3.0, "hills": 6.0, "freq": 0.016, "trees": 0, "rocks": 110,
		"sand": "bfa06c", "ground": "aa8450", "high": "875d38", "blocks": 0, "cover": 25,
		"loot": ["rifle", "rifle", "medkit", "armor", "rifle", "medkit"],
		"houses": [Vector2(-35, -35), Vector2(-24, -38), Vector2(38, 30), Vector2(48, 24), Vector2(-30, 40),
			Vector2(35, -35), Vector2(0, 0)],
	},
	"city": {
		"name": "المدينة (قتال قريب)", "base": 2.0, "hills": 0.0, "freq": 0.02, "trees": 25, "rocks": 0,
		"sand": "b9ab86", "ground": "6f7378", "high": "6f7378", "blocks": 1, "cover": 90,
		"loot": ["shotgun", "shotgun", "medkit", "armor", "rifle", "medkit"],
		"houses": [Vector2(0, 0), Vector2(18, 0), Vector2(-18, 0), Vector2(0, 18), Vector2(0, -18),
			Vector2(36, 18), Vector2(-36, -18), Vector2(18, -36), Vector2(-18, 36), Vector2(36, -36),
			Vector2(-36, 36), Vector2(54, 0), Vector2(-54, 0)],
	},
}

var id := "island"
var config: Dictionary = MAPS.island
var houses: Array = MAPS.island.houses
## مساحات تشغلها المباني المصمتة.
var blocks: Array[Rect2] = []
var obstacles: Array[Vector3] = []
var doors: Array[Node3D] = []
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _materials: Dictionary = {}

func build() -> void:
	config = MAPS[id]
	houses = config.houses
	_noise.seed = 2027
	_noise.frequency = config.freq
	_rng.seed = 77
	_build_ground()
	_build_sea()
	for at: Vector2 in houses:
		_build_house(at)
	if config.blocks:
		_build_blocks()
	_build_cover()
	_build_nature()

func _raw_height(x: float, z: float) -> float:
	var falloff := 1.0 - smoothstep(72.0, 96.0, Vector2(x, z).length())
	var hills: float = config.base + _noise.get_noise_2d(x, z) * float(config.hills)
	return lerpf(-4.0, hills, falloff)

## ارتفاع الأرض، مع تسوية ما حول البيوت.
func height(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	for house: Vector2 in houses:
		var d := Vector2(x, z).distance_to(house)
		if d < 11.0:
			h = lerpf(_raw_height(house.x, house.y), h, smoothstep(6.0, 11.0, d))
	return h

func is_land(x: float, z: float) -> bool:
	return height(x, z) > 0.4

func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_materials[color] = m
	return _materials[color]

func _build_ground() -> void:
	var count := int(SIZE / CELL) + 1
	var heights := PackedFloat32Array()
	for iz in count:
		for ix in count:
			heights.append(height(ix * CELL - SIZE / 2.0, iz * CELL - SIZE / 2.0))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in count:
		for ix in count:
			var h := heights[iz * count + ix]
			var color := Color(config.sand)
			if h > 1.0:
				color = Color(config.ground).lerp(Color(config.high), clampf((h - 5.0) / 3.0, 0, 1))
			color = color.darkened(_rng.randf() * 0.12)
			tool.set_color(color)
			tool.add_vertex(Vector3(ix * CELL - SIZE / 2.0, h, iz * CELL - SIZE / 2.0))
	for iz in count - 1:
		for ix in count - 1:
			var a := iz * count + ix
			for index in [a, a + 1, a + count, a + 1, a + count + 1, a + count]:
				tool.add_index(index)
	tool.generate_normals()
	var ground := StandardMaterial3D.new()
	ground.vertex_color_use_as_albedo = true
	ground.vertex_color_is_srgb = true
	ground.roughness = 1.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	mesh.material_override = ground
	add_child(mesh)
	var shape := HeightMapShape3D.new()
	shape.map_width = count
	shape.map_depth = count
	shape.map_data = heights
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.scale = Vector3(CELL, 1, CELL)
	body.add_child(collider)
	add_child(body)

func _build_sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(700, 700)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.1, 0.35, 0.55, 0.85)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.15
	plane.material = water
	var sea := MeshInstance3D.new()
	sea.mesh = plane
	add_child(sea)

func solid(at: Vector3, dimensions: Vector3, color: Color, parent: Node = self) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var box := BoxMesh.new()
	box.size = dimensions
	box.material = material(color)
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	body.add_child(mesh)
	parent.add_child(body)
	return body

## بيت 8×7 بباب في الواجهة وشباك في الخلف.
func _build_house(at: Vector2) -> void:
	var y := height(at.x, at.y)
	var base := Vector3(at.x, y, at.y)
	var wall := Color.from_hsv(_rng.randf_range(0.05, 0.13), 0.25, _rng.randf_range(0.65, 0.85))
	solid(base + Vector3(0, 0.02, 0), Vector3(8, 0.1, 7), Color("6e5b45"))
	solid(base + Vector3(-4, 1.5, 0), Vector3(0.3, 3, 7), wall)
	solid(base + Vector3(4, 1.5, 0), Vector3(0.3, 3, 7), wall)
	for side in [-1.0, 1.0]:
		solid(base + Vector3(side * 2.4, 1.5, 3.5), Vector3(3.2, 3, 0.3), wall)
		solid(base + Vector3(side * 2.5, 1.5, -3.5), Vector3(3, 3, 0.3), wall)
	solid(base + Vector3(0, 2.65, 3.5), Vector3(1.6, 0.7, 0.3), wall)
	solid(base + Vector3(0, 0.5, -3.5), Vector3(2, 1, 0.3), wall)
	solid(base + Vector3(0, 2.6, -3.5), Vector3(2, 0.8, 0.3), wall)
	solid(base + Vector3(0, 3.15, 0), Vector3(8.8, 0.3, 7.8), Color("8a3f32"))
	var door := Door.new()
	door.position = base + Vector3(-0.8, 0, 3.5)
	add_child(door)
	solid(Vector3(0.8, 1.15, 0), Vector3(1.55, 2.3, 0.12), Color("5a3d25"), door)
	doors.append(door)

func is_blocked(x: float, z: float, margin := 0.5) -> bool:
	for area: Rect2 in blocks:
		if area.grow(margin).has_point(Vector2(x, z)):
			return true
	return false

## عمارات مصمتة بين البيوت تقطع خط الرؤية.
func _build_blocks() -> void:
	for gx in range(-3, 4):
		for gz in range(-3, 4):
			var at := Vector2(gx * 18 + 9, gz * 18 + 9)
			if at.length() > 62.0:
				continue
			var tall := _rng.randf_range(5.0, 12.0)
			var shade := Color.from_hsv(_rng.randf_range(0.0, 0.6), 0.12, _rng.randf_range(0.5, 0.8))
			solid(Vector3(at.x, height(at.x, at.y) + tall / 2.0, at.y), Vector3(7, tall, 7), shade)
			blocks.append(Rect2(at - Vector2(3.5, 3.5), Vector2(7, 7)))

## صناديق وعربيات متروكة للاحتماء.
func _build_cover() -> void:
	for at: Vector3 in _scatter(config.cover):
		var car := _rng.randf() < 0.4
		var dimensions := Vector3(3.6, 1.3, 1.8) if car else Vector3(1.4, 1.4, 1.4)
		var color := Color.from_hsv(_rng.randf(), 0.5, 0.55) if car else Color("8c6b42")
		solid(at + Vector3.UP * dimensions.y / 2.0, dimensions, color)

func _build_nature() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.2
	trunk.bottom_radius = 0.3
	trunk.height = 3.0
	trunk.radial_segments = 6
	trunk.material = material(Color("5b4330"))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 1.8
	crown.height = 3.5
	crown.radial_segments = 7
	crown.material = material(Color("2f5e33"))
	var rock := SphereMesh.new()
	rock.radius = 1.2
	rock.height = 1.8
	rock.radial_segments = 7
	rock.rings = 4
	rock.material = material(Color("7e7f7b"))
	var trees := _scatter(config.trees)
	var rocks := _scatter(config.rocks)
	_instances(trunk, trees, 1.5)
	_instances(crown, trees, 4.2)
	_instances(rock, rocks, 0.4)
	for at: Vector3 in trees:
		var shape := CylinderShape3D.new()
		shape.radius = 0.3
		shape.height = 3.0
		_collide(shape, at + Vector3.UP * 1.5)
	for at: Vector3 in rocks:
		var shape := SphereShape3D.new()
		shape.radius = 1.1
		_collide(shape, at + Vector3.UP * 0.4)

func _scatter(amount: int) -> Array[Vector3]:
	var found: Array[Vector3] = []
	while found.size() < amount:
		var x := _rng.randf_range(-85, 85)
		var z := _rng.randf_range(-85, 85)
		if not is_land(x, z):
			continue
		var near_house := false
		for house: Vector2 in houses:
			near_house = near_house or Vector2(x, z).distance_to(house) < 9.0
		if not near_house and not is_blocked(x, z, 2.0):
			found.append(Vector3(x, height(x, z), z))
	obstacles.append_array(found)
	return found

func _instances(mesh: Mesh, places: Array[Vector3], lift: float) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, Transform3D(Basis(), places[i] + Vector3.UP * lift))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)

func _collide(shape: Shape3D, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)

## نقطة خلف أقرب شجرة أو صخرة بالنسبة للخصم.
func cover_from(me: Vector3, threat: Vector3) -> Vector3:
	var best := me + (me - threat).normalized() * 6.0
	var nearest := 225.0
	for at: Vector3 in obstacles:
		var d := me.distance_squared_to(at)
		if d < nearest:
			nearest = d
			var away := at - threat
			away.y = 0
			best = at + away.normalized() * 1.8
	return best

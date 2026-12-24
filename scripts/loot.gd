extends Node3D
## عنصر على الأرض: سلاح أو علاج أو درع.

const Weapons := preload("res://scripts/weapons.gd")
const COLORS := {"pistol": "d8d8d8", "rifle": "f2a43a", "shotgun": "c04bd8", "medkit": "e83a3a", "armor": "3a7de8"}

var kind := "medkit"
var network_id := -1

func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.25, 0.35) if Weapons.DATA.has(kind) else Vector3(0.45, 0.4, 0.45)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(COLORS[kind])
	m.emission_enabled = true
	m.emission = m.albedo_color * 0.4
	box.material = m
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position.y = 0.35
	mesh.visibility_range_end = 70.0
	add_child(mesh)

## يعيد true إذا أخذته الشخصية.
func take(fighter: Node) -> bool:
	match kind:
		"medkit":
			if fighter.medkits >= fighter.MAX_MEDKITS:
				return false
			fighter.medkits += 1
		"armor":
			if fighter.armor >= 100.0:
				return false
			fighter.armor = 100.0
		_:
			var mag := int(Weapons.DATA[kind].mag)
			if fighter.guns.has(kind) and fighter.guns[kind].reserve >= mag * 5:
				return false
			fighter.give_gun(kind, mag * 3)
	return true

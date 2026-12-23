extends Node3D
## باب يفتح تلقائيًا عند اقتراب أي شخصية منه.

var open := false

func update(fighters: Array) -> void:
	var middle := global_position + Vector3(0.8, 0, 0)
	var near := false
	for fighter in fighters:
		if fighter.alive and fighter.global_position.distance_squared_to(middle) < 6.25:
			near = true
			break
	if near != open:
		open = near
		create_tween().tween_property(self, "rotation:y", PI / 2.0 if open else 0.0, 0.25)

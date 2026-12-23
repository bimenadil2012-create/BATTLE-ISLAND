extends Control
## معلومات اللعب: الصحة والذخيرة والأحياء والدائرة وخريطة مصغرة.

const Weapons := preload("res://scripts/weapons.gd")

var game: Node
var _flash := 0.0
var _kick := 0.0
var _mark := 0.0
var _hurt_from: Node3D
var _left := Label.new()
var _bottom := Label.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for label: Label in [_left, _bottom]:
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 6)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(label)

func shot() -> void:
	_kick = 0.15

func hit() -> void:
	_mark = 0.25

func hurt(source: Node) -> void:
	_flash = 0.4
	_hurt_from = source as Node3D

func _process(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	_kick = maxf(_kick - delta, 0.0)
	_mark = maxf(_mark - delta, 0.0)
	var player: Node = game.player
	var zone: Node = game.zone
	var zone_text := "الدائرة تضيق" if zone.shrinking else "الدائرة تضيق بعد %d" % ceili(maxf(zone.timer, 0))
	_left.text = "%s\nالأحياء: %d    قتلى: %d\n%s\nFPS %d" % [game.map.config.name, game.alive_count(), player.kills, zone_text, Engine.get_frames_per_second()]
	_left.position = Vector2(size.x * 0.5 - 170, 8)
	_left.size.x = 340
	var gun_text := "بدون سلاح"
	if player.current != "":
		var gun: Dictionary = player.guns[player.current]
		gun_text = "%s  %d / %d" % [Weapons.DATA[player.current].name, gun.mag, gun.reserve]
	if player.reload_left > 0.0:
		gun_text = "جارٍ التلقيم..."
	elif player.heal_left > 0.0:
		gun_text = "جارٍ العلاج..."
	_bottom.text = "%s\nصحة %d   درع %d   علاج %d" % [gun_text, ceili(player.health), ceili(player.armor), player.medkits]
	_bottom.position = Vector2(size.x * 0.5 - 220, size.y - 190)
	_bottom.size.x = 440
	queue_redraw()

func _draw() -> void:
	var middle := size / 2.0
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var spread := _kick * 80.0
		draw_line(middle + dir * (6 + spread), middle + dir * (16 + spread), Color.WHITE, 3)
	if _mark > 0.0:
		for dir in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(middle + dir * 8, middle + dir * 20, Color.RED, 4)
	draw_rect(Rect2(size.x * 0.5 - 150, size.y - 108, 300, 14), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(size.x * 0.5 - 150, size.y - 108, 3.0 * game.player.health, 14), Color(0.3, 0.85, 0.35))
	var zone: Node = game.zone
	var outside: bool = zone.flat_distance(game.player.global_position) > zone.radius
	if outside:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.3, 1.0, 0.18))
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0, 0, _flash * 0.5))
		if is_instance_valid(_hurt_from):
			var local: Vector3 = game.player.to_local(_hurt_from.global_position)
			var angle := Vector2(local.x, local.z).angle()
			draw_arc(middle, 90, angle - 0.3, angle + 0.3, 12, Color.RED, 8)
	# الخريطة المصغرة.
	var origin := Vector2(230, 90)
	var k := 80.0 / 100.0
	draw_circle(origin, 80, Color(0.05, 0.2, 0.35, 0.7))
	draw_circle(origin, 76 * k, Color(Color(game.map.config.ground), 0.8))
	draw_arc(origin + zone.centre * k, minf(zone.radius * k, 80.0), 0, TAU, 48, Color.WHITE, 2)
	var p: Vector3 = game.player.global_position
	var at := origin + Vector2(p.x, p.z).limit_length(100) * k
	var forward: Vector3 = -game.player.global_transform.basis.z
	draw_line(at, at + Vector2(forward.x, forward.z).normalized() * 14, Color.YELLOW, 3)
	draw_circle(at, 4, Color.YELLOW)
	if outside:
		draw_line(at, origin + zone.centre * k, Color.ORANGE, 2)

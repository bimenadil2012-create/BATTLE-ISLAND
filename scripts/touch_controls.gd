extends Control
## أزرار اللمس. مواضعها وأحجامها وشفافيتها من الإعدادات.

signal action(id: String)
signal looked(delta: Vector2)

const Settings := preload("res://scripts/settings.gd")
const LABELS := {
	"fire": "ضرب", "aim": "تصويب", "jump": "قفز", "crouch": "انحناء", "reload": "تلقيم",
	"switch": "سلاح", "heal": "علاج", "view": "منظور", "menu": "رجوع",
}

var move := Vector2.ZERO
var firing := false
var active: Dictionary = {}
## وضع تعديل أماكن الأزرار.
var editing := false
var selected := ""

var _fingers: Dictionary = {}
var _stick_origin := Vector2.ZERO
var _stick_knob := Vector2.ZERO

func _ready() -> void:
	Settings.load_all()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func spot(id: String) -> Vector2:
	var entry: Array = Settings.layout[id]
	return Vector2(entry[0] * size.x, entry[1] * size.y)

func radius(id: String) -> float:
	return Settings.layout[id][2]

func _hit(at: Vector2) -> String:
	for id: String in LABELS:
		if at.distance_to(spot(id)) <= radius(id) * 1.1:
			return id
	if at.distance_to(spot("stick")) <= radius("stick"):
		return "stick"
	return ""

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		_drag(event)

func _press(finger: int, at: Vector2) -> void:
	var id := _hit(at)
	if editing:
		if id != "":
			selected = id
			_fingers[finger] = "edit"
			action.emit("selected")
			queue_redraw()
		return
	var role := id
	if id == "stick" or (id == "" and at.x < size.x * 0.5):
		if _fingers.values().has("stick"):
			return
		role = "stick"
		_stick_origin = at
		_stick_knob = at
	elif id == "":
		role = "look"
	elif id == "fire":
		firing = true
		# حتى الضغطة السريعة تخرج طلقة.
		action.emit(id)
	else:
		action.emit(id)
	_fingers[finger] = role
	queue_redraw()

func _drag(event: InputEventScreenDrag) -> void:
	match _fingers[event.index]:
		"edit":
			Settings.layout[selected][0] = clampf(event.position.x / size.x, 0.03, 0.97)
			Settings.layout[selected][1] = clampf(event.position.y / size.y, 0.05, 0.95)
		"stick":
			var offset := (event.position - _stick_origin).limit_length(radius("stick"))
			_stick_knob = _stick_origin + offset
			move = offset / radius("stick")
		"look", "fire":
			# يمكن تحريك الكاميرا أثناء الضغط على زر الضرب.
			looked.emit(event.relative)
			return
	queue_redraw()

func _release(finger: int) -> void:
	var role: String = _fingers.get(finger, "")
	_fingers.erase(finger)
	if role == "stick":
		move = Vector2.ZERO
	elif role == "fire":
		firing = false
	queue_redraw()

func reset() -> void:
	for finger: int in _fingers.keys():
		_release(finger)

func _draw() -> void:
	var alpha := Settings.opacity
	var held := _fingers.values().has("stick")
	var origin := _stick_origin if held else spot("stick")
	draw_circle(origin, radius("stick"), Color(1, 1, 1, alpha * 0.3))
	draw_circle(_stick_knob if held else origin, radius("stick") * 0.45, Color(1, 1, 1, alpha * 0.8))
	var font := get_theme_default_font()
	for id: String in LABELS:
		var at := spot(id)
		var r := radius(id)
		var color := Color(0.8, 0.2, 0.1, alpha) if id == "fire" else Color(0, 0, 0, alpha * 0.75)
		if active.get(id, false) or (id == "fire" and firing):
			color = Color(1, 0.7, 0.2, alpha)
		draw_circle(at, r, color)
		draw_string(font, at + Vector2(-r, 9), LABELS[id], HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(r * 0.45),
			Color(1, 1, 1, minf(alpha + 0.3, 1.0)))
	if editing and selected != "":
		draw_arc(spot(selected), radius(selected) + 6, 0, TAU, 48, Color.YELLOW, 4)

extends Control
## أزرار اللمس: عصا حركة (النصف الأيسر)، سحب للنظر (النصف الأيمن)، وأزرار.
## تدعم أكثر من إصبع في نفس الوقت.

signal jump_pressed
signal crouch_pressed
signal view_pressed
signal menu_pressed
signal looked(delta: Vector2)

const STICK_RADIUS := 110.0
const BUTTON_RADIUS := 62.0

## اتجاه الحركة، طوله من 0 إلى 1.
var move := Vector2.ZERO
var crouching := false

var _stick_finger := -1
var _look_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_knob := Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

## مواضع الأزرار حسب حجم الشاشة.
func button_positions() -> Dictionary:
	return {
		"jump": Vector2(size.x - 150, size.y - 260),
		"crouch": Vector2(size.x - 310, size.y - 130),
		"view": Vector2(size.x - 130, 110),
		"menu": Vector2(110, 90),
	}

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			var offset: Vector2 = (event.position - _stick_origin).limit_length(STICK_RADIUS)
			_stick_knob = _stick_origin + offset
			move = offset / STICK_RADIUS
			queue_redraw()
		elif event.index == _look_finger:
			looked.emit(event.relative)

func _press(finger: int, at: Vector2) -> void:
	var buttons := button_positions()
	for id: String in buttons:
		if at.distance_to(buttons[id]) <= BUTTON_RADIUS * 1.15:
			match id:
				"jump": jump_pressed.emit()
				"crouch": crouch_pressed.emit()
				"view": view_pressed.emit()
				"menu": menu_pressed.emit()
			return
	if at.x < size.x * 0.5 and _stick_finger == -1:
		_stick_finger = finger
		_stick_origin = at
		_stick_knob = at
	elif at.x >= size.x * 0.5 and _look_finger == -1:
		_look_finger = finger
	queue_redraw()

func _release(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		move = Vector2.ZERO
	elif finger == _look_finger:
		_look_finger = -1
	queue_redraw()

## يلغي كل اللمسات (عند خروج التطبيق للخلفية).
func reset() -> void:
	_release(_stick_finger)
	_release(_look_finger)

func _draw() -> void:
	var idle := _stick_finger == -1
	var origin := Vector2(230, size.y - 210) if idle else _stick_origin
	var knob := origin if idle else _stick_knob
	draw_circle(origin, STICK_RADIUS, Color(1, 1, 1, 0.15))
	draw_circle(knob, 48, Color(1, 1, 1, 0.45))
	var labels := {"jump": "قفز", "crouch": "انحناء", "view": "منظور", "menu": "رجوع"}
	var buttons := button_positions()
	var font := get_theme_default_font()
	for id: String in buttons:
		var at: Vector2 = buttons[id]
		var active := id == "crouch" and crouching
		draw_circle(at, BUTTON_RADIUS, Color(1, 0.7, 0.2, 0.6) if active else Color(0, 0, 0, 0.4))
		draw_string(font, at + Vector2(-BUTTON_RADIUS, 10), labels[id],
			HORIZONTAL_ALIGNMENT_CENTER, BUTTON_RADIUS * 2, 28)

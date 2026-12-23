extends Control
## شاشة البداية. تُبنى عناصرها من الكود.

func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("0f3b57")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	center.add_child(box)

	box.add_child(_label("BATTLE-ISLAND", 88))
	var play := _button("ابدأ اللعب")
	play.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/game.tscn"))
	box.add_child(play)

	var quit := _button("خروج")
	quit.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit)

	var version: String = ProjectSettings.get_setting("application/config/version")
	box.add_child(_label("v" + version, 22))

func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(420, 96)
	button.add_theme_font_size_override("font_size", 36)
	return button

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()

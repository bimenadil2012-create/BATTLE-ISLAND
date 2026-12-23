extends RefCounted
## أدوات مشتركة لبناء الواجهات.

static func screen(parent: Node, color: Color) -> VBoxContainer:
	var background := ColorRect.new()
	background.color = color
	parent.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	background.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	return box

static func label(parent: Node, text: String, font_size: int) -> Label:
	var node := Label.new()
	node.text = text
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", font_size)
	parent.add_child(node)
	return node

static func button(parent: Node, text: String, action: Callable, width := 420.0) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = Vector2(width, 72)
	node.add_theme_font_size_override("font_size", 32)
	node.pressed.connect(action)
	parent.add_child(node)
	return node

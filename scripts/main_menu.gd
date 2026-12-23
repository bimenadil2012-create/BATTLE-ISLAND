extends Control
## القائمة الرئيسية وإعداد المباراة والإعدادات.

const UI := preload("res://scripts/ui.gd")
const Settings := preload("res://scripts/settings.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")
const IslandMap := preload("res://scripts/island_map.gd")
const GAME := "res://scenes/game.tscn"
const LEVEL_NAMES := ["سهل", "متوسط", "صعب"]
const BACKGROUND := Color("0f3b57")

var page := "main"
var countdown := 0.0
var _countdown_label: Label

func _ready() -> void:
	Settings.load_all()
	if not IslandMap.MAPS.has(Settings.map_id):
		Settings.map_id = "island"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	show_main()

func _clear(name_of_page: String) -> void:
	page = name_of_page
	for child in get_children():
		remove_child(child)
		child.queue_free()

func show_main() -> void:
	_clear("main")
	var box := UI.screen(self, BACKGROUND)
	UI.label(box, "BATTLE-ISLAND", 80)
	UI.button(box, "ابدأ اللعب (فردي ضد Bots)", show_setup)
	UI.button(box, "الإعدادات", show_settings)
	UI.button(box, "تعديل الأزرار", show_layout)
	UI.button(box, "خروج", func() -> void: get_tree().quit())
	UI.label(box, "v" + str(ProjectSettings.get_setting("application/config/version")), 20)

## اختيار عدد اللاعبين خلال 7 ثوانٍ، وإلا يبدأ بـ 40.
func show_setup() -> void:
	_clear("setup")
	countdown = 7.0
	var box := UI.screen(self, BACKGROUND)
	var map_button := UI.button(box, "الخريطة: " + IslandMap.MAPS[Settings.map_id].name, Callable(self, "_no_op"), 572)
	map_button.pressed.connect(func() -> void:
		var ids: Array = IslandMap.MAPS.keys()
		Settings.map_id = ids[(ids.find(Settings.map_id) + 1) % ids.size()]
		map_button.text = "الخريطة: " + IslandMap.MAPS[Settings.map_id].name
		countdown = 7.0)
	UI.label(box, "متاح الآن %d بيئة مختلفة" % IslandMap.MAPS.size(), 24)
	_countdown_label = UI.label(box, "", 40)
	var counts := HBoxContainer.new()
	box.add_child(counts)
	for count in [10, 20, 30, 40]:
		UI.button(counts, str(count), start.bind(count), 140)
	var level := Button.new()
	level.text = "الصعوبة: " + LEVEL_NAMES[Settings.difficulty]
	level.custom_minimum_size.y = 72
	level.add_theme_font_size_override("font_size", 32)
	level.pressed.connect(func() -> void:
		Settings.difficulty = (Settings.difficulty + 1) % 3
		level.text = "الصعوبة: " + LEVEL_NAMES[Settings.difficulty]
		countdown = 7.0)
	box.add_child(level)
	UI.button(box, "رجوع", show_main, 572)

func _no_op() -> void:
	pass

func start(count: int) -> void:
	page = "loading"
	Settings.player_count = count
	Settings.save_all()
	_countdown_label.text = "جارٍ تجهيز المباراة..."
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GAME)

func _process(delta: float) -> void:
	if page != "setup":
		return
	countdown -= delta
	_countdown_label.text = "اختر عدد اللاعبين: %d" % ceili(maxf(countdown, 0))
	if countdown <= 0.0:
		start(40)

func show_settings() -> void:
	_clear("settings")
	var box := UI.screen(self, BACKGROUND)
	UI.label(box, "الإعدادات", 48)
	_slider(box, "حساسية النظر", 0.3, 2.5, Settings.sensitivity, func(v: float) -> void: Settings.sensitivity = v)
	_slider(box, "الصوت", 0.0, 1.0, Settings.volume, func(v: float) -> void: Settings.volume = v)
	var shadows := CheckButton.new()
	shadows.text = "الظلال (اقفلها لو اللعبة بتهنج)"
	shadows.button_pressed = Settings.shadows
	shadows.add_theme_font_size_override("font_size", 28)
	shadows.toggled.connect(func(on: bool) -> void: Settings.shadows = on)
	box.add_child(shadows)
	UI.button(box, "حفظ ورجوع", _save_and_back)

func show_layout() -> void:
	_clear("layout")
	var background := ColorRect.new()
	background.color = Color("27404f")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var controls := TouchControls.new()
	controls.editing = true
	add_child(controls)
	var panel := VBoxContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.position = Vector2(size.x / 2.0 - 260, 20)
	panel.custom_minimum_size.x = 520
	var title := UI.label(panel, "اسحب أي زر لتغيير مكانه", 28)
	var size_slider := _slider(panel, "حجم الزر المختار", 30, 150, 60, func(v: float) -> void:
		if controls.selected != "":
			Settings.layout[controls.selected][2] = v
			controls.queue_redraw())
	_slider(panel, "الشفافية", 0.15, 1.0, Settings.opacity, func(v: float) -> void:
		Settings.opacity = v
		controls.queue_redraw())
	controls.action.connect(func(_id: String) -> void:
		title.text = "المختار: " + str(TouchControls.LABELS.get(controls.selected, "عصا الحركة"))
		size_slider.set_value_no_signal(Settings.layout[controls.selected][2]))
	var row := HBoxContainer.new()
	panel.add_child(row)
	UI.button(row, "حفظ ورجوع", _save_and_back, 255)
	UI.button(row, "الوضع الأصلي", func() -> void:
		Settings.layout = Settings.DEFAULT_LAYOUT.duplicate(true)
		Settings.opacity = 0.6
		show_layout(), 255)

func _slider(parent: Node, text: String, low: float, high: float, value: float, changed: Callable) -> HSlider:
	UI.label(parent, text, 24)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(420, 48)
	slider.value_changed.connect(changed)
	parent.add_child(slider)
	return slider

func _save_and_back() -> void:
	Settings.save_all()
	show_main()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if page == "main":
			get_tree().quit()
		elif page != "loading":
			_save_and_back()

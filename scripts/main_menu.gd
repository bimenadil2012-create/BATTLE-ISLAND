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
var _lan_status: Label
var _address_input: LineEdit

func _ready() -> void:
	Settings.load_all()
	if not IslandMap.MAPS.has(Settings.map_id):
		Settings.map_id = "island"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if LANSession.is_connected_to_session():
		show_lobby()
	else:
		show_main()

func _clear(name_of_page: String) -> void:
	page = name_of_page
	_lan_status = null
	_address_input = null
	for child in get_children():
		remove_child(child)
		child.queue_free()

func show_main() -> void:
	_clear("main")
	var box := UI.screen(self, BACKGROUND)
	UI.label(box, "BATTLE-ISLAND", 80)
	UI.button(box, "ابدأ اللعب (فردي ضد Bots)", show_setup)
	UI.button(box, "اللعب مع الأصدقاء (Wi-Fi / Hotspot)", show_lan)
	UI.button(box, "الإعدادات", show_settings)
	UI.button(box, "تعديل الأزرار", show_layout)
	UI.button(box, "خروج", func() -> void: get_tree().quit())
	UI.label(box, "v" + str(ProjectSettings.get_setting("application/config/version")), 20)

func show_lan() -> void:
	_clear("lan")
	var box := UI.screen(self, BACKGROUND)
	UI.label(box, "اللعب المحلي عبر الشبكة", 48)
	UI.label(box, "المضيف واللاعبون لازم يكونوا على نفس Wi-Fi أو Hotspot.", 22)
	_address_input = LineEdit.new()
	_address_input.placeholder_text = "عنوان IP للمضيف، مثال 192.168.1.5"
	_address_input.text = ""
	_address_input.custom_minimum_size = Vector2(520, 58)
	_address_input.add_theme_font_size_override("font_size", 24)
	box.add_child(_address_input)
	UI.button(box, "إنشاء غرفة (مضيف)", _host_lan, 520)
	UI.button(box, "انضمام إلى غرفة", _join_lan, 520)
	UI.button(box, "رجوع", show_main, 520)

func _host_lan() -> void:
	var result: Error = LANSession.host()
	if result != OK:
		_show_lan_error("تعذر إنشاء الغرفة. جرّب مرة أخرى.")
		return
	show_lobby()

func _join_lan() -> void:
	var address := _address_input.text.strip_edges()
	if address.is_empty():
		_show_lan_error("اكتب عنوان IP للمضيف أولاً.")
		return
	var result: Error = LANSession.join(address)
	if result != OK:
		_show_lan_error("تعذر بدء الاتصال. راجع عنوان IP.")
		return
	show_lobby()

func _show_lan_error(message: String) -> void:
	if is_instance_valid(_lan_status):
		_lan_status.text = message
	else:
		_lan_status = UI.label(get_child(0), message, 22)

func show_lobby() -> void:
	_clear("lobby")
	var box := UI.screen(self, BACKGROUND)
	UI.label(box, "غرفة اللعب المحلي", 48)
	_lan_status = UI.label(box, "جارٍ تجهيز الاتصال...", 26)
	if LANSession.is_host():
		var addresses := _local_ipv4_addresses()
		UI.label(box, "عنوان IP للمضيف: " + (", ".join(addresses) if not addresses.is_empty() else "تعذر اكتشاف العنوان"), 22)
		UI.label(box, "اكتب العنوان الظاهر على أجهزة أصدقائك للانضمام.", 18)
		UI.button(box, "بدء المباراة", _start_lan_match, 520)
	else:
		UI.label(box, "انتظر المضيف حتى يبدأ المباراة.", 20)
	UI.button(box, "إلغاء والعودة", _leave_lobby, 520)
	if not LANSession.match_started.is_connected(_on_lan_match_started):
		LANSession.match_started.connect(_on_lan_match_started)
	_update_lan_status()

func _local_ipv4_addresses() -> PackedStringArray:
	var result := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.contains(":") or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		if address.begins_with("10.") or address.begins_with("192.168."):
			result.append(address)
			continue
		var parts := address.split(".")
		if parts.size() == 4 and parts[0] == "172":
			var second := int(parts[1])
			if second >= 16 and second <= 31:
				result.append(address)
	return result

func _update_lan_status() -> void:
	if not is_instance_valid(_lan_status):
		return
	if LANSession.is_host():
		_lan_status.text = "أنت المضيف — اللاعبون المتصلون: %d / %d" % [LANSession.peer_count(), LANSession.MAX_CLIENTS]
	elif LANSession.is_connected_to_session():
		_lan_status.text = "متصل بالمضيف — جاهز لبدء المباراة."
	elif LANSession.is_connection_pending():
		_lan_status.text = "جارٍ الاتصال بالمضيف..."
	else:
		_lan_status.text = "الاتصال غير متاح. راجع عنوان IP والشبكة."

func _start_lan_match() -> void:
	if LANSession.is_host():
		LANSession.start_match(Settings.map_id, Settings.player_count)

func _on_lan_match_started() -> void:
	if page == "lobby":
		page = "loading"
		Settings.map_id = LANSession.match_map_id if IslandMap.MAPS.has(LANSession.match_map_id) else "island"
		Settings.player_count = LANSession.match_player_count
		Settings.save_all()
		get_tree().change_scene_to_file(GAME)

func _leave_lobby() -> void:
	if LANSession.match_started.is_connected(_on_lan_match_started):
		LANSession.match_started.disconnect(_on_lan_match_started)
	if LANSession.is_connected_to_session() or LANSession.is_host() or LANSession.is_connection_pending():
		LANSession.close()
	show_main()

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
	if page == "setup":
		countdown -= delta
		_countdown_label.text = "اختر عدد اللاعبين: %d" % ceili(maxf(countdown, 0))
		if countdown <= 0.0:
			start(40)
	elif page == "lobby":
		_update_lan_status()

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
		elif page == "lobby":
			_leave_lobby()
		elif page != "loading":
			_save_and_back()

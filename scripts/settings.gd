extends RefCounted
## إعدادات اللاعب والإحصائيات، محفوظة على الجهاز.

const PATH := "user://settings.cfg"
## لكل زر: موضعه كنسبة من الشاشة (x, y) ونصف قطره.
const DEFAULT_LAYOUT := {
	"stick": [0.14, 0.71, 110.0], "fire": [0.86, 0.60, 80.0], "aim": [0.93, 0.40, 52.0],
	"jump": [0.94, 0.76, 58.0], "crouch": [0.82, 0.86, 54.0], "reload": [0.72, 0.84, 50.0],
	"switch": [0.62, 0.89, 50.0], "heal": [0.38, 0.89, 50.0], "view": [0.93, 0.21, 48.0],
	"menu": [0.06, 0.11, 44.0],
}

static var layout: Dictionary = {}
static var opacity := 0.6
static var sensitivity := 1.0
static var volume := 0.8
static var shadows := true
static var difficulty := 1
static var player_count := 40
static var map_id := "island"
static var stats := {"matches": 0, "wins": 0, "kills": 0}
static var loaded := false

static func load_all() -> void:
	if loaded:
		return
	loaded = true
	layout = DEFAULT_LAYOUT.duplicate(true)
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	var saved_value: Variant = file.get_value("ui", "layout", {})
	var saved: Dictionary = saved_value if saved_value is Dictionary else {}
	for id: String in layout:
		var entry: Variant = saved.get(id, layout[id])
		if entry is Array and entry.size() >= 3:
			layout[id] = [
				clampf(float(entry[0]), 0.03, 0.97),
				clampf(float(entry[1]), 0.05, 0.95),
				clampf(float(entry[2]), 30.0, 150.0)
			]
	opacity = clampf(float(file.get_value("ui", "opacity", opacity)), 0.15, 1.0)
	sensitivity = clampf(float(file.get_value("play", "sensitivity", sensitivity)), 0.3, 2.5)
	volume = clampf(float(file.get_value("play", "volume", volume)), 0.0, 1.0)
	shadows = file.get_value("play", "shadows", shadows)
	difficulty = clampi(int(file.get_value("play", "difficulty", difficulty)), 0, 2)
	player_count = clampi(int(file.get_value("play", "players", player_count)), 10, 40)
	if player_count not in [10, 20, 30, 40]:
		player_count = 40
	map_id = str(file.get_value("play", "map", map_id))
	var saved_stats: Variant = file.get_value("stats", "totals", stats)
	if saved_stats is Dictionary:
		for key: String in stats:
			stats[key] = maxi(0, int(saved_stats.get(key, stats[key])))

static func save_all() -> void:
	var file := ConfigFile.new()
	file.set_value("ui", "layout", layout)
	file.set_value("ui", "opacity", opacity)
	file.set_value("play", "sensitivity", sensitivity)
	file.set_value("play", "volume", volume)
	file.set_value("play", "shadows", shadows)
	file.set_value("play", "difficulty", clampi(difficulty, 0, 2))
	file.set_value("play", "players", player_count)
	file.set_value("play", "map", map_id)
	file.set_value("stats", "totals", stats)
	file.save(PATH)

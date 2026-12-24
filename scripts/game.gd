extends Node3D
## المباراة: الخريطة واللاعبين والعناصر والنتيجة.

const Settings := preload("res://scripts/settings.gd")
const UI := preload("res://scripts/ui.gd")
const Player := preload("res://scripts/player.gd")
const Bot := preload("res://scripts/bot.gd")
const Combatant := preload("res://scripts/combatant.gd")
const IslandMap := preload("res://scripts/island_map.gd")
const Zone := preload("res://scripts/zone.gd")
const Loot := preload("res://scripts/loot.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")
const Hud := preload("res://scripts/hud.gd")
const MENU := "res://scenes/main_menu.tscn"
## ثوانٍ في البداية لا يطلق فيها الخصوم النار.
const GRACE := 15.0
## نسبة ضرر الخصوم على اللاعب حسب الصعوبة.
const BOT_DAMAGE := [0.3, 0.5, 0.75]
## حد أعلى لمحاولات البحث العشوائي عن نقاط ظهور صالحة.
const SPAWN_ATTEMPTS_PER_POINT := 240

var player: CharacterBody3D
var controls: Control
var hud: Control
var map: Node3D
var zone: Node3D
var fighters: Array = []
var loot: Array = []
var elapsed := 0.0
var over := false
var _slow := 0.0
var _frames := 0
var _frame_time := 0.0
var _layer := CanvasLayer.new()
var _sounds: Array[AudioStreamPlayer3D] = []
var _shot: AudioStreamWAV
var _own_sound := AudioStreamPlayer.new()

func _ready() -> void:
	Settings.load_all()
	# حماية من قيمة خريطة قديمة أو تالفة في ملف الإعدادات.
	if not IslandMap.MAPS.has(Settings.map_id):
		Settings.map_id = "island"
	map = IslandMap.new()
	map.id = Settings.map_id
	add_child(map)
	map.build()
	_build_sky()
	zone = Zone.new()
	add_child(zone)
	zone.start(Settings.player_count)
	_build_audio()

	add_child(_layer)
	hud = Hud.new()
	hud.game = self
	controls = TouchControls.new()
	var fighter_count := Settings.player_count
	if LANSession.is_host():
		fighter_count = maxi(1, LANSession.bots_needed(Settings.player_count, LANSession.peer_count()))
	elif LANSession.is_connected_to_session():
		fighter_count = 1
	_spawn_fighters(fighter_count)
	_setup_lan_match()
	_spawn_loot()
	_layer.add_child(hud)
	_layer.add_child(controls)
	if player:
		controls.looked.connect(player.look)
	controls.action.connect(_on_action)

func _spawn_points(amount: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	if amount <= 0:
		return points

	var gap := 14.0
	var attempts := 0
	var max_attempts := maxi(amount * SPAWN_ATTEMPTS_PER_POINT, 240)
	while points.size() < amount and attempts < max_attempts:
		attempts += 1
		# قلّل المسافة تدريجيًا بدل الاستمرار إلى ما لا نهاية.
		if attempts % 240 == 0:
			gap = maxf(3.0, gap * 0.82)
		var x := randf_range(-75.0, 75.0)
		var z := randf_range(-75.0, 75.0)
		if not map.is_land(x, z):
			continue
		var p := Vector3(x, map.height(x, z) + 0.3, z)
		var free := true
		for other: Vector3 in points:
			if other.distance_to(p) <= gap:
				free = false
				break
		if not free:
			continue
		for at: Vector3 in map.obstacles:
			if Vector2(at.x - x, at.z - z).length() <= 2.0:
				free = false
				break
		if not free:
			continue
		for house: Vector2 in map.houses:
			if Vector2(x, z).distance_to(house) <= 6.0:
				free = false
				break
		if free and not map.is_blocked(x, z, 1.0):
			points.append(p)

	# شبكة احتياطية حتمية؛ تمنع فشل المباراة إذا كان التوزيع العشوائي صعبًا.
	if points.size() < amount:
		for z_index in range(-36, 37, 4):
			for x_index in range(-36, 37, 4):
				if points.size() >= amount:
					break
				var x := float(x_index)
				var z := float(z_index)
				if not map.is_land(x, z) or map.is_blocked(x, z, 1.0):
					continue
				var candidate := Vector3(x, map.height(x, z) + 0.3, z)
				var free := true
				for other: Vector3 in points:
					if other.distance_to(candidate) < 3.0:
						free = false
						break
				if not free:
					continue
				for at: Vector3 in map.obstacles:
					if Vector2(at.x - x, at.z - z).length() <= 2.0:
						free = false
						break
				if not free:
					continue
				for house: Vector2 in map.houses:
					if Vector2(x, z).distance_to(house) <= 6.0:
						free = false
						break
				if free:
					points.append(candidate)
			if points.size() >= amount:
				break

	if points.size() < amount:
		push_warning("Spawn points limited: requested %d, found %d" % [amount, points.size()])
	return points

func _spawn_fighters(amount: int) -> void:
	var points := _spawn_points(amount)
	if points.is_empty():
		push_error("No valid player spawn point could be found.")
		_to_menu()
		return
	var actual_amount := mini(amount, points.size())
	for i in actual_amount:
		var fighter: CharacterBody3D = Player.new() if i == 0 else Bot.new()
		fighter.game = self
		fighter.position = points[i]
		if i == 0:
			player = fighter
			player.controls = controls
		else:
			fighter.level = Settings.difficulty
		add_child(fighter)
		fighter.give_gun("pistol", 36)
		fighters.append(fighter)
	if actual_amount < amount:
		push_warning("Match started with %d fighters instead of %d." % [actual_amount, amount])

func _spawn_loot() -> void:
	var kinds: Array = map.config.loot
	if kinds.is_empty():
		push_warning("Map has no loot definitions.")
		return
	var places: Array[Vector3] = []
	for house: Vector2 in map.houses:
		for offset in [Vector2(-2.5, -1.5), Vector2(2.5, -1.5), Vector2(0, 1)]:
			var p: Vector2 = house + offset
			places.append(Vector3(p.x, map.height(p.x, p.y) + 0.07, p.y))
	places.append_array(_spawn_points(50))
	for i in places.size():
		var item := Loot.new()
		item.network_id = i
		item.kind = kinds[i % kinds.size()]
		item.position = places[i]
		add_child(item)
		loot.append(item)

func nearest_loot(fighter: Node3D, reach: float) -> Node3D:
	var best: Node3D = null
	var nearest := reach * reach
	for item in loot:
		var d: float = fighter.global_position.distance_squared_to(item.global_position)
		if d < nearest and zone.flat_distance(item.global_position) < zone.radius:
			# لا يقصد الخصم عنصرًا لا يحتاجه.
			if item.kind == "medkit" and fighter.medkits >= 2:
				continue
			if item.kind == "armor" and fighter.armor > 50.0:
				continue
			if fighter.guns.has(item.kind):
				continue
			nearest = d
			best = item
	return best

## لقياس متوسط الأداء أثناء المباراة.
func _process(delta: float) -> void:
	if not over:
		_frames += 1
		_frame_time += delta
	_step_lan_sync(delta)

# Multiplayer movement is server-authoritative; combat/state sync is a later phase.
var _lan_sync: Node
var _lan_remote_players: Dictionary = {}
var _lan_snapshot_timer := 0.0
var _loot_state_dirty := true
var _lan_loot_initialized := false
var _local_place := 0

func _setup_lan_match() -> void:
	if multiplayer.multiplayer_peer == null:
		return
	_lan_sync = Node.new()
	_lan_sync.set_script(load("res://scripts/lan_match_sync.gd"))
	_lan_sync.name = "LANMatchSync"
	add_child(_lan_sync)
	_lan_sync.player_input_received.connect(_on_lan_player_input)
	_lan_sync.player_action_received.connect(_on_lan_player_action)
	_lan_sync.snapshot_received.connect(_on_lan_snapshot)
	_lan_sync.world_state_received.connect(_on_lan_world_state)
	_lan_sync.loot_state_received.connect(_on_lan_loot_state)
	_lan_sync.match_result_received.connect(_on_lan_match_result)
	if not LANSession.is_host():
		zone.network_driven = true
	if LANSession.is_host():
		LANSession.peer_joined.connect(_on_lan_peer_joined)
		LANSession.peer_left.connect(_on_lan_peer_left)
		for peer_id in LANSession.connected_peer_ids():
			_add_lan_remote_player(peer_id)

func _add_lan_remote_player(peer_id: int) -> void:
	if _lan_remote_players.has(peer_id):
		return
	# المضيف ينشئ شخصية قتالية حقيقية للعميل؛ لا يثق بحالة الصحة أو الإصابة من العميل.
	var avatar = Combatant.new()
	avatar.name = "RemotePlayer_%d" % peer_id
	avatar.game = self
	avatar.setup_body(Color("4b91d1"))
	add_child(avatar)
	avatar.global_position = player.global_position + Vector3(2.0 + _lan_remote_players.size(), 0.0, 2.0)
	avatar.give_gun("pistol", 36)
	_lan_remote_players[peer_id] = avatar
	fighters.append(avatar)

func _on_lan_peer_joined(peer_id: int) -> void:
	if not LANSession.is_host():
		return
	# عند دخول لاعب أثناء المباراة، يستبدل المضيف أحد الـBots حتى لا يتجاوز العدد المختار.
	if fighters.size() >= Settings.player_count and not _remove_bot_for_join():
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		return
	_add_lan_remote_player(peer_id)
	_loot_state_dirty = true

func _remove_bot_for_join() -> bool:
	for fighter in fighters:
		if fighter != player and fighter.get_script() == Bot:
			fighters.erase(fighter)
			fighter.queue_free()
			return true
	return false

func _spawn_replacement_bot() -> void:
	if fighters.size() >= Settings.player_count:
		return
	var points := _spawn_points(1)
	if points.is_empty():
		return
	var bot: CharacterBody3D = Bot.new()
	bot.game = self
	bot.level = Settings.difficulty
	bot.position = points[0]
	add_child(bot)
	bot.give_gun("pistol", 36)
	fighters.append(bot)

func _on_lan_peer_left(peer_id: int) -> void:
	if _lan_remote_players.has(peer_id):
		var avatar: CharacterBody3D = _lan_remote_players[peer_id]
		fighters.erase(avatar)
		avatar.queue_free()
		_lan_remote_players.erase(peer_id)
		_spawn_replacement_bot()

func _on_lan_player_action(peer_id: int, action: String) -> void:
	if not LANSession.is_host() or not _lan_remote_players.has(peer_id):
		return
	var avatar = _lan_remote_players[peer_id]
	match action:
		"reload": avatar.start_reload()
		"heal": avatar.start_heal()
		"switch": avatar.next_gun()

func _on_lan_player_input(peer_id: int, movement: Vector2, yaw: float, pitch: float, firing: bool) -> void:
	if not LANSession.is_host() or not _lan_remote_players.has(peer_id):
		return
	var avatar = _lan_remote_players[peer_id]
	avatar.tick_timers(get_physics_process_delta_time())
	avatar.rotation.y = yaw
	var direction := avatar.transform.basis * Vector3(movement.x, 0.0, movement.y)
	var next_position := avatar.global_position + direction * 5.5 * get_physics_process_delta_time()
	if map.is_land(next_position.x, next_position.z) and not map.is_blocked(next_position.x, next_position.z, 0.45):
		avatar.global_position = next_position
	avatar.global_position.y = map.height(avatar.global_position.x, avatar.global_position.z)
	if firing and avatar.alive:
		var cp := cos(pitch)
		var aim_direction := Vector3(-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp).normalized()
		avatar.fire_at(avatar.eye() + aim_direction * 150.0, 0.012)

var _world_snapshot_timer := 0.0

func _step_lan_sync(delta: float) -> void:
	if _lan_sync == null or not LANSession.is_host():
		return
	_world_snapshot_timer += delta
	if _world_snapshot_timer >= 0.2:
		_world_snapshot_timer = 0.0
		_lan_sync.broadcast_world_state({
			"radius": zone.radius,
			"centre": zone.centre,
			"phase": zone.phase,
			"timer": zone.timer,
			"shrinking": zone.shrinking,
			"damage": zone.damage
		})
	if _loot_state_dirty:
		var loot_state: Array = []
		for item in loot:
			loot_state.append({"id": item.network_id, "kind": item.kind, "position": item.global_position})
		_lan_sync.broadcast_loot_state(loot_state)
		_loot_state_dirty = false
	_lan_snapshot_timer += delta
	if _lan_snapshot_timer < 0.066:
		return
	_lan_snapshot_timer = 0.0
	var actors: Array = []
	if player:
		var host_state := {"id": 1, "position": player.global_position, "yaw": player.rotation.y, "health": player.health, "alive": player.alive, "armor": player.armor, "medkits": player.medkits, "reload_left": player.reload_left, "heal_left": player.heal_left, "guns": player.guns.duplicate(true)}
		if player.current != "" and player.guns.has(player.current):
			var host_ammo: Dictionary = player.guns[player.current]
			host_state["weapon"] = player.current
			host_state["mag"] = int(host_ammo.mag)
			host_state["reserve"] = int(host_ammo.reserve)
		actors.append(host_state)
	# Bots are simulated only by the host; snapshots let clients see their authoritative state.
	for i in fighters.size():
		var fighter: CharacterBody3D = fighters[i]
		if fighter == player or _lan_remote_players.values().has(fighter):
			continue
		actors.append({"id": 100 + i, "position": fighter.global_position, "yaw": fighter.rotation.y, "health": fighter.health, "alive": fighter.alive})
	for peer_id in _lan_remote_players:
		var avatar: CharacterBody3D = _lan_remote_players[peer_id]
		var actor_state := {"id": int(peer_id), "position": avatar.global_position, "yaw": avatar.rotation.y, "health": avatar.health, "alive": avatar.alive, "armor": avatar.armor, "medkits": avatar.medkits, "reload_left": avatar.reload_left, "heal_left": avatar.heal_left, "guns": avatar.guns.duplicate(true)}
		if avatar.current != "" and avatar.guns.has(avatar.current):
			var ammo: Dictionary = avatar.guns[avatar.current]
			actor_state["weapon"] = avatar.current
			actor_state["mag"] = int(ammo.mag)
			actor_state["reserve"] = int(ammo.reserve)
		actors.append(actor_state)
	_lan_sync.broadcast_snapshot(actors)

func _on_lan_world_state(state: Dictionary) -> void:
	if not LANSession.is_host() and zone:
		zone.apply_network_state(state)

func _on_lan_loot_state(items: Array) -> void:
	if LANSession.is_host():
		return
	var incoming: Dictionary = {}
	for entry: Dictionary in items:
		incoming[int(entry.id)] = entry
	if not _lan_loot_initialized:
		for old_item in loot:
			old_item.queue_free()
		loot.clear()
		_lan_loot_initialized = true
	else:
		for old_item in loot.duplicate():
			if not incoming.has(old_item.network_id):
				loot.erase(old_item)
				old_item.queue_free()
	for entry: Dictionary in items:
		var found: Loot = null
		for current_item in loot:
			if current_item.network_id == int(entry.id):
				found = current_item
				break
		if found == null:
			found = Loot.new()
			found.network_id = int(entry.id)
			found.kind = str(entry.kind)
			add_child(found)
			loot.append(found)
		found.global_position = entry.position

func _on_lan_snapshot(snapshot: Dictionary) -> void:
	if LANSession.is_host():
		return
	var local_id := LANSession.local_peer_id()
	_lan_alive_count = 0
	for actor: Dictionary in snapshot.actors:
		if actor.alive:
			_lan_alive_count += 1
	for actor: Dictionary in snapshot.actors:
		var actor_id: int = actor.id
		if actor_id == local_id:
			if player:
				player.health = actor.health
				if actor.has("armor"):
					player.armor = float(actor.armor)
				if actor.has("medkits"):
					player.medkits = int(actor.medkits)
				if actor.has("guns") and actor.guns is Dictionary:
					player.guns = actor.guns.duplicate(true)
				if actor.has("weapon") and player.guns.has(actor.weapon):
					player.current = actor.weapon
					if actor.has("mag"):
						player.guns[actor.weapon].mag = int(actor.mag)
					if actor.has("reserve"):
						player.guns[actor.weapon].reserve = int(actor.reserve)
				if actor.has("reload_left"):
					player.reload_left = float(actor.reload_left)
				if actor.has("heal_left"):
					player.heal_left = float(actor.heal_left)
				if not actor.alive and player.alive:
					player.alive = false
					player.visible = false
					player.collision_layer = 0
				elif actor.alive and player.alive:
					player.global_position = player.global_position.lerp(actor.position, 0.35)
			continue
		if not _lan_remote_players.has(actor_id):
			var avatar := Node3D.new()
			avatar.name = "RemotePlayer_%d" % actor_id
			var mesh_instance := MeshInstance3D.new()
			var mesh := CapsuleMesh.new()
			mesh.radius = 0.35
			mesh.height = 1.8
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("4b91d1")
			mesh.material = material
			mesh_instance.mesh = mesh
			mesh_instance.position.y = 0.9
			avatar.add_child(mesh_instance)
			add_child(avatar)
			_lan_remote_players[actor_id] = avatar
		var remote: Node3D = _lan_remote_players[actor_id]
		remote.visible = actor.alive
		remote.global_position = remote.global_position.lerp(actor.position, 0.55)
		remote.rotation.y = lerp_angle(remote.rotation.y, actor.yaw, 0.55)
	var visible_ids: Dictionary = {}
	for actor: Dictionary in snapshot.actors:
		if int(actor.id) != local_id:
			visible_ids[int(actor.id)] = true
	for actor_id in _lan_remote_players.keys():
		if not visible_ids.has(actor_id):
			var stale: Node3D = _lan_remote_players[actor_id]
			stale.queue_free()
			_lan_remote_players.erase(actor_id)


func damage_scale(shooter: Node, victim: Object) -> float:
	# اللاعب البشري المتصل لا يخضع لمعامل ضرر الـBots.
	if shooter == player or _lan_remote_players.values().has(shooter):
		return 1.0
	return BOT_DAMAGE[Settings.difficulty] if victim == player else 1.0

var _lan_alive_count := -1

func alive_count() -> int:
	if LANSession.is_connected_to_session() and not LANSession.is_host() and _lan_alive_count >= 0:
		return _lan_alive_count
	var count := 0
	for fighter in fighters:
		count += int(fighter.alive)
	return count

func _physics_process(delta: float) -> void:
	if over:
		return
	elapsed += delta
	zone.step(delta)
	_slow -= delta
	if _slow > 0.0:
		return
	_slow = 0.25
	for door in map.doors:
		door.update(fighters)
	for fighter in fighters:
		if not fighter.alive:
			continue
		if (not LANSession.is_connected_to_session() or LANSession.is_host()) \
				and zone.flat_distance(fighter.global_position) > zone.radius:
			fighter.take_damage(zone.damage * 0.25, null)
		# حماية من السقوط خارج العالم.
		if fighter.global_position.y < -12.0:
			fighter.global_position.y = map.height(fighter.global_position.x, fighter.global_position.z) + 1.0
		if not fighter.alive:
			continue
		if not LANSession.is_connected_to_session() or LANSession.is_host():
			for item in loot.duplicate():
				if fighter.global_position.distance_squared_to(item.global_position) < 2.6 and item.take(fighter):
					loot.erase(item)
					item.queue_free()
					if LANSession.is_host():
						_loot_state_dirty = true

func on_death(victim: Node, _killer: Node) -> void:
	victim.collision_layer = 0
	victim.visible = false
	if LANSession.is_host() and not _lan_remote_players.is_empty():
		if victim == player:
			_local_place = alive_count() + 1
			controls.reset()
			controls.visible = false
			controls.set_process_input(false)
		else:
			for peer_id in _lan_remote_players:
				if _lan_remote_players[peer_id] == victim:
					_lan_sync.send_match_result(int(peer_id), {"kind": "eliminated", "place": alive_count() + 1})
					break
		if alive_count() <= 1:
			var winner_id := _lan_actor_id(_last_alive_fighter())
			_lan_sync.broadcast_match_result({"kind": "finished", "winner_id": winner_id})
			if player:
				_finish.call_deferred(player.alive, 1 if player.alive else maxi(_local_place, 2))
		return
	if victim == player:
		_finish.call_deferred(false, alive_count() + 1)
	elif player and player.alive and alive_count() == 1:
		_finish.call_deferred(true, 1)

func _last_alive_fighter() -> Node:
	for fighter in fighters:
		if fighter.alive:
			return fighter
	return null

func _lan_actor_id(actor: Node) -> int:
	if actor == player:
		return 1
	for peer_id in _lan_remote_players:
		if _lan_remote_players[peer_id] == actor:
			return int(peer_id)
	if actor == null:
		return 0
	return 100 + fighters.find(actor)

func _on_lan_match_result(result: Dictionary) -> void:
	if LANSession.is_host() or over:
		return
	if result.kind == "eliminated":
		_finish(false, int(result.place))
	elif result.kind == "finished":
		var won := int(result.winner_id) == LANSession.local_peer_id()
		_finish(won, 1 if won else 2)

func _finish(won: bool, place: int) -> void:
	if over or not player:
		return
	over = true
	controls.reset()
	controls.visible = false
	controls.set_process_input(false)
	Settings.stats.matches += 1
	Settings.stats.wins += int(won)
	Settings.stats.kills += player.kills
	Settings.save_all()
	var box := UI.screen(_layer, Color(0, 0, 0, 0.75))
	UI.label(box, "فزت! 🏆" if won else "انتهت المباراة", 64)
	var total_players := Settings.player_count if LANSession.is_connected_to_session() else fighters.size()
	UI.label(box, "ترتيبك %d من %d" % [place, total_players], 36)
	UI.label(box, "قتلى: %d    الوقت: %d:%02d" % [player.kills, int(elapsed) / 60, int(elapsed) % 60], 30)
	UI.label(box, "الإجمالي: مباريات %d، فوز %d، قتلى %d" % [Settings.stats.matches, Settings.stats.wins, Settings.stats.kills], 24)
	UI.label(box, "متوسط الأداء: %d FPS" % roundi(_frames / maxf(_frame_time, 0.001)), 24)
	UI.button(box, "العب تاني", func() -> void: get_tree().reload_current_scene())
	UI.button(box, "القائمة الرئيسية", _to_menu)

func _on_action(id: String) -> void:
	if not player or over:
		return
	if LANSession.is_connected_to_session() and not LANSession.is_host() and ["reload", "heal", "switch"].has(id):
		_lan_sync.send_player_action(id)
		return
	match id:
		"fire": player.pull_trigger()
		"jump": player.jump()
		"crouch": player.toggle_crouch()
		"view": player.toggle_view()
		"aim": player.toggle_aim()
		"reload": player.start_reload()
		"switch": player.next_gun()
		"heal": player.start_heal()
		"menu": _to_menu()
	controls.active = {"crouch": player.crouching, "aim": player.aiming}
	controls.queue_redraw()

func _to_menu() -> void:
	get_tree().change_scene_to_file.call_deferred(MENU)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_to_menu()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and controls:
		controls.reset()

## خط الطلقة، يختفي بسرعة.
func tracer(from: Vector3, to: Vector3) -> void:
	if from.distance_squared_to(player.global_position) > 6400.0:
		return
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.07, 0.07, length)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("ffe08a")
	box.material = m
	var line := MeshInstance3D.new()
	line.mesh = box
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	line.look_at_from_position((from + to) / 2.0, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	get_tree().create_timer(0.12).timeout.connect(line.queue_free)
	# وميض عند فوهة السلاح.
	var ball := SphereMesh.new()
	ball.radius = 0.16
	ball.height = 0.32
	ball.material = m
	var flash := MeshInstance3D.new()
	flash.mesh = ball
	flash.position = from
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	get_tree().create_timer(0.1).timeout.connect(flash.queue_free)

## صوت الطلقة: يسمعه اللاعب، وينبه الخصوم القريبين.
func noise(source: Node3D, pitch: float) -> void:
	for fighter in fighters:
		if fighter != source and fighter != player and fighter.alive \
				and fighter.global_position.distance_squared_to(source.global_position) < 2025.0:
			fighter.hear(source.global_position)
	if source == player:
		_own_sound.pitch_scale = pitch * randf_range(0.95, 1.05)
		_own_sound.play()
		return
	for sound in _sounds:
		if not sound.playing:
			sound.global_position = source.global_position
			sound.pitch_scale = pitch * randf_range(0.93, 1.07)
			sound.play()
			return

## صوت مولد برمجيًا، فلا يحتاج ملفات أو رخص.
func _build_audio() -> void:
	var data := PackedByteArray()
	var rate := 22050
	for i in int(rate * 0.22):
		var fade := exp(-i / (rate * 0.035))
		data.append(int(clampf(randf_range(-1, 1) * fade, -1, 1) * 127) & 0xff)
	_shot = AudioStreamWAV.new()
	_shot.format = AudioStreamWAV.FORMAT_8_BITS
	_shot.mix_rate = rate
	_shot.data = data
	_own_sound.stream = _shot
	_own_sound.volume_db = linear_to_db(maxf(Settings.volume, 0.001))
	add_child(_own_sound)
	for i in 6:
		var sound := AudioStreamPlayer3D.new()
		sound.stream = _shot
		sound.unit_size = 12.0
		sound.max_distance = 90.0
		sound.volume_db = linear_to_db(maxf(Settings.volume, 0.001))
		add_child(sound)
		_sounds.append(sound)

func _build_sky() -> void:
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	var fog_color := Color("9fb4c8")
	match map.id:
		"snow":
			sky_material.sky_top_color = Color("52758e")
			sky_material.sky_horizon_color = Color("c5d9e5")
			fog_color = Color("b9d0dc")
		"volcanic":
			sky_material.sky_top_color = Color("493b3a")
			sky_material.sky_horizon_color = Color("bd8060")
			fog_color = Color("9a6b5a")
		"swamp":
			sky_material.sky_top_color = Color("354d43")
			sky_material.sky_horizon_color = Color("9aa17b")
			fog_color = Color("77856d")
		"desert", "canyon", "savanna":
			sky_material.sky_top_color = Color("4d7194")
			sky_material.sky_horizon_color = Color("e0b77e")
			fog_color = Color("c5a47e")
		"industrial", "city":
			sky_material.sky_top_color = Color("526777")
			sky_material.sky_horizon_color = Color("a3aeb0")
			fog_color = Color("929fa5")
		"forest":
			sky_material.sky_top_color = Color("365b50")
			sky_material.sky_horizon_color = Color("a4b68b")
			fog_color = Color("81977a")
		_:
			sky_material.sky_top_color = Color("4d7898")
			sky_material.sky_horizon_color = Color("c2d1d8")
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.fog_enabled = true
	environment.fog_light_color = fog_color
	environment.fog_density = 0.004
	environment.fog_sky_affect = 0.2
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = Settings.shadows
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 35.0
	add_child(sun)

func send_lan_input(movement: Vector2, yaw: float, pitch: float, firing: bool) -> void:
	if _lan_sync == null or LANSession.is_host() or not LANSession.is_connected_to_session():
		return
	_lan_sync.send_player_input(movement, yaw, pitch, firing)

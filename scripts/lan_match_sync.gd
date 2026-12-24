extends Node
## بروتوكول أولي لمزامنة المباراة: الخادم يملك الحالة، والعملاء يرسلون مدخلات فقط.

signal player_input_received(peer_id: int, movement: Vector2, yaw: float, pitch: float, firing: bool)
signal player_action_received(peer_id: int, action: String)
signal snapshot_received(snapshot: Dictionary)
signal world_state_received(state: Dictionary)
signal loot_state_received(items: Array)
signal match_result_received(result: Dictionary)

const MAX_ACTORS := 64
const MAX_COORDINATE := 10000.0
const MAX_HEALTH := 100.0
## الحد الأدنى بين حزم حركة العميل لتقليل الإغراق دون خفض سلاسة اللعب.
const MIN_INPUT_INTERVAL_MS := 25

var _last_input_ms: Dictionary = {}

var _server_tick := 0
var _last_received_tick := 0
var _world_tick := 0
var _last_world_tick := 0
var _loot_tick := 0
var _last_loot_tick := 0

## يرسل العميل مدخلاته إلى الخادم؛ لا يرسل صحة أو موقعًا أو نتائج إصابات.
func send_player_input(movement: Vector2, yaw: float, pitch: float, firing: bool) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		return
	if not _valid_input(movement, yaw, pitch):
		return
	_submit_player_input.rpc_id(1, movement.limit_length(1.0), wrapf(yaw, -PI, PI), clampf(pitch, -1.3, 1.2), firing)

## طلبات الإجراءات البسيطة؛ ينفذها المضيف بعد التحقق من اسم الإجراء والمرسل.
func send_player_action(action: String) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server() or not is_valid_player_action(action):
		return
	_submit_player_action.rpc_id(1, action)

@rpc("any_peer", "call_remote", "reliable")
func _submit_player_action(action: String) -> void:
	if not multiplayer.is_server() or not is_valid_player_action(action):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	player_action_received.emit(sender, action)

static func is_valid_player_action(action: String) -> bool:
	return ["reload", "heal", "switch"].has(action)

## يستقبل الخادم مدخلات العميل فقط.
## يقبل حزم الحركة بمعدل أقصى 40 حزمة/ثانية لكل عميل.
## now_ms وسيط صريح حتى يمكن اختبار الحد الزمني دون شبكة فعلية.
func _accept_input(peer_id: int, now_ms: int) -> bool:
	if peer_id <= 1 or now_ms < 0:
		return false
	if _last_input_ms.has(peer_id):
		var elapsed_ms := now_ms - int(_last_input_ms[peer_id])
		if elapsed_ms < MIN_INPUT_INTERVAL_MS:
			return false
	_last_input_ms[peer_id] = now_ms
	# منع نمو الذاكرة بلا حد عند تغيّر اتصالات العملاء.
	if _last_input_ms.size() > MAX_ACTORS:
		_last_input_ms.erase(_last_input_ms.keys()[0])
	return true

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _submit_player_input(movement: Vector2, yaw: float, pitch: float, firing: bool) -> void:
	if not multiplayer.is_server() or not _valid_input(movement, yaw, pitch):
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _accept_input(sender, Time.get_ticks_msec()):
		return
	player_input_received.emit(sender, movement.limit_length(1.0), wrapf(yaw, -PI, PI), clampf(pitch, -1.3, 1.2), firing)

## يستدعيها الخادم بعد تحديث الحالة الموثوقة للمباراة.
func broadcast_snapshot(actors: Array) -> void:
	if not multiplayer.is_server() or actors.size() > MAX_ACTORS:
		return
	var packet := {"tick": _server_tick + 1, "actors": actors}
	if not is_valid_snapshot(packet):
		return
	_server_tick += 1
	_receive_snapshot.rpc(packet)

## لا يقبل العميل لقطات قديمة أو مكررة، ولا يقبل إلا لقطات الخادم.
@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_snapshot(snapshot: Dictionary) -> void:
	if multiplayer.is_server() or not is_newer_snapshot(snapshot, _last_received_tick):
		return
	_last_received_tick = snapshot.tick
	snapshot_received.emit(snapshot)

## يرسل المضيف حالة الدائرة الآمنة؛ العملاء لا يحسبون مراحلها محليًا.
func broadcast_world_state(zone_state: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var packet := {"tick": _world_tick + 1, "zone": zone_state}
	if not is_valid_world_state(packet):
		return
	_world_tick += 1
	_receive_world_state.rpc(packet)

@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_world_state(packet: Dictionary) -> void:
	if multiplayer.is_server() or not is_newer_world_state(packet, _last_world_tick):
		return
	_last_world_tick = packet.tick
	world_state_received.emit(packet.zone)

static func is_newer_world_state(packet: Dictionary, last_tick: int) -> bool:
	return is_valid_world_state(packet) and packet.tick > last_tick

static func is_valid_world_state(packet: Dictionary) -> bool:
	if not packet.has("tick") or not packet.has("zone"):
		return false
	if not packet.tick is int or packet.tick <= 0 or not packet.zone is Dictionary:
		return false
	var state: Dictionary = packet.zone
	for key in ["radius", "centre", "phase", "timer", "shrinking", "damage"]:
		if not state.has(key):
			return false
	if not (state.radius is float or state.radius is int) or not is_finite(float(state.radius)):
		return false
	if state.radius < 0.0 or state.radius > 500.0:
		return false
	if not state.centre is Vector2 or not is_finite(state.centre.x) or not is_finite(state.centre.y):
		return false
	if absf(state.centre.x) > MAX_COORDINATE or absf(state.centre.y) > MAX_COORDINATE:
		return false
	if not state.phase is int or state.phase < 0 or state.phase > 5:
		return false
	if not (state.timer is float or state.timer is int) or not is_finite(float(state.timer)):
		return false
	if state.timer < 0.0 or state.timer > 10000.0:
		return false
	if not state.shrinking is bool:
		return false
	if not (state.damage is float or state.damage is int) or not is_finite(float(state.damage)):
		return false
	return state.damage >= 0.0 and state.damage <= 100.0

func broadcast_loot_state(items: Array) -> void:
	if not multiplayer.is_server():
		return
	var packet := {"tick": _loot_tick + 1, "items": items}
	if not is_valid_loot_state(packet):
		return
	_loot_tick += 1
	_receive_loot_state.rpc(packet)

@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_loot_state(packet: Dictionary) -> void:
	if multiplayer.is_server() or not is_newer_loot_state(packet, _last_loot_tick):
		return
	_last_loot_tick = packet.tick
	loot_state_received.emit(packet.items)

static func is_newer_loot_state(packet: Dictionary, last_tick: int) -> bool:
	return is_valid_loot_state(packet) and packet.tick > last_tick

static func is_valid_loot_state(packet: Dictionary) -> bool:
	if not packet.has("tick") or not packet.has("items"):
		return false
	if not packet.tick is int or packet.tick <= 0 or not packet.items is Array or packet.items.size() > 256:
		return false
	var seen: Dictionary = {}
	for entry: Variant in packet.items:
		if not entry is Dictionary or not entry.has("id") or not entry.has("kind") or not entry.has("position"):
			return false
		if not entry.id is int or entry.id < 0 or seen.has(entry.id):
			return false
		if not entry.kind is String or not ["pistol", "rifle", "shotgun", "medkit", "armor"].has(entry.kind):
			return false
		if not entry.position is Vector3:
			return false
		var p: Vector3 = entry.position
		if not is_finite(p.x) or not is_finite(p.y) or not is_finite(p.z):
			return false
		if absf(p.x) > MAX_COORDINATE or absf(p.y) > MAX_COORDINATE or absf(p.z) > MAX_COORDINATE:
			return false
		seen[entry.id] = true
	return true

func send_match_result(peer_id: int, result: Dictionary) -> void:
	if not multiplayer.is_server() or peer_id <= 1 or not is_valid_match_result(result):
		return
	_receive_match_result.rpc_id(peer_id, result)

func broadcast_match_result(result: Dictionary) -> void:
	if not multiplayer.is_server() or not is_valid_match_result(result):
		return
	for peer_id in multiplayer.get_peers():
		_receive_match_result.rpc_id(peer_id, result)

@rpc("authority", "call_remote", "reliable")
func _receive_match_result(result: Dictionary) -> void:
	if multiplayer.is_server() or not is_valid_match_result(result):
		return
	match_result_received.emit(result)

static func is_valid_match_result(result: Dictionary) -> bool:
	if not result.has("kind") or not result.kind is String:
		return false
	if result.kind == "eliminated":
		return result.has("place") and result.place is int and result.place >= 2 and result.place <= 64
	if result.kind == "finished":
		return result.has("winner_id") and result.winner_id is int and result.winner_id >= 0 and result.winner_id <= 2147483647
	return false

static func _valid_input(movement: Vector2, yaw: float, pitch: float) -> bool:
	return is_finite(movement.x) and is_finite(movement.y) \
		and movement.length() <= 1.01 and is_finite(yaw) and is_finite(pitch)

static func is_newer_snapshot(packet: Dictionary, last_tick: int) -> bool:
	return is_valid_snapshot(packet) and packet.tick > last_tick

## تحقق دفاعي من بنية اللقطة قبل تمريرها إلى طبقة العرض.
static func is_valid_snapshot(packet: Dictionary) -> bool:
	if not packet.has("tick") or not packet.has("actors"):
		return false
	if not packet.tick is int or packet.tick <= 0:
		return false
	if not packet.actors is Array or packet.actors.size() > MAX_ACTORS:
		return false
	var seen: Dictionary = {}
	for actor: Variant in packet.actors:
		if not actor is Dictionary:
			return false
		if not actor.has("id") or not actor.has("position") or not actor.has("yaw") \
				or not actor.has("health") or not actor.has("alive"):
			return false
		if not actor.id is int or actor.id <= 0 or seen.has(actor.id):
			return false
		if not actor.position is Vector3 or not actor.yaw is float \
				or not actor.health is float or not actor.alive is bool:
			return false
		var position: Vector3 = actor.position
		if not is_finite(position.x) or not is_finite(position.y) or not is_finite(position.z):
			return false
		if absf(position.x) > MAX_COORDINATE or absf(position.y) > MAX_COORDINATE \
				or absf(position.z) > MAX_COORDINATE or not is_finite(actor.yaw):
			return false
		if not is_finite(actor.health) or actor.health < 0.0 or actor.health > MAX_HEALTH:
			return false
		if actor.has("armor") and (not (actor.armor is float or actor.armor is int) or not is_finite(float(actor.armor)) or actor.armor < 0.0 or actor.armor > 100.0):
			return false
		if actor.has("medkits") and (not actor.medkits is int or actor.medkits < 0 or actor.medkits > 5):
			return false
		if actor.has("weapon") and (not actor.weapon is String or actor.weapon.length() > 24):
			return false
		if actor.has("mag") and (not actor.mag is int or actor.mag < 0 or actor.mag > 200):
			return false
		if actor.has("reserve") and (not actor.reserve is int or actor.reserve < 0 or actor.reserve > 1000):
			return false
		if actor.has("reload_left") and (not (actor.reload_left is float or actor.reload_left is int) or not is_finite(float(actor.reload_left)) or actor.reload_left < 0.0 or actor.reload_left > 20.0):
			return false
		if actor.has("heal_left") and (not (actor.heal_left is float or actor.heal_left is int) or not is_finite(float(actor.heal_left)) or actor.heal_left < 0.0 or actor.heal_left > 20.0):
			return false
		if actor.has("guns"):
			if not actor.guns is Dictionary or actor.guns.size() > 3:
				return false
			for weapon_id in actor.guns:
				if not ["pistol", "rifle", "shotgun"].has(weapon_id):
					return false
				var ammo_value: Variant = actor.guns[weapon_id]
				if not ammo_value is Dictionary or not ammo_value.has("mag") or not ammo_value.has("reserve"):
					return false
				if not ammo_value.mag is int or not ammo_value.reserve is int:
					return false
				if ammo_value.mag < 0 or ammo_value.mag > 200 or ammo_value.reserve < 0 or ammo_value.reserve > 1000:
					return false
		seen[actor.id] = true
	return true

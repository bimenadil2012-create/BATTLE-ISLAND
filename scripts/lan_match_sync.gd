extends Node
## بروتوكول أولي لمزامنة المباراة: الخادم يملك الحالة، والعملاء يرسلون مدخلات فقط.

signal player_input_received(peer_id: int, movement: Vector2, yaw: float, pitch: float)
signal snapshot_received(snapshot: Dictionary)

const MAX_ACTORS := 64
const MAX_COORDINATE := 10000.0
const MAX_HEALTH := 100.0

var _server_tick := 0
var _last_received_tick := 0

## يرسل العميل مدخلاته إلى الخادم؛ لا يرسل صحة أو موقعًا أو نتائج إصابات.
func send_player_input(movement: Vector2, yaw: float, pitch: float) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		return
	if not _valid_input(movement, yaw, pitch):
		return
	_submit_player_input.rpc_id(1, movement.limit_length(1.0), wrapf(yaw, -PI, PI), clampf(pitch, -1.3, 1.2))

## يستقبل الخادم مدخلات العميل فقط.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _submit_player_input(movement: Vector2, yaw: float, pitch: float) -> void:
	if not multiplayer.is_server() or not _valid_input(movement, yaw, pitch):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	player_input_received.emit(sender, movement.limit_length(1.0), wrapf(yaw, -PI, PI), clampf(pitch, -1.3, 1.2))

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
		seen[actor.id] = true
	return true

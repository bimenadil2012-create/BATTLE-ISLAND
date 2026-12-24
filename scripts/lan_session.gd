extends Node
## نقل LAN وجلسة انتظار بسيطة؛ مزامنة اللعب نفسها تُدار في مكوّن المباراة.

signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal connection_status_changed(status: int)
signal match_started

const DEFAULT_PORT := 24567
const MAX_CLIENTS := 8
const Settings := preload("res://scripts/settings.gd")
const IslandMap := preload("res://scripts/island_map.gd")

var match_map_id := "island"
var match_player_count := 40

var _peer: ENetMultiplayerPeer

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func host(port: int = DEFAULT_PORT, max_clients: int = MAX_CLIENTS) -> Error:
	close()
	if port < 1024 or port > 65535 or max_clients < 1 or max_clients > MAX_CLIENTS:
		return ERR_INVALID_PARAMETER
	var candidate := ENetMultiplayerPeer.new()
	var result := candidate.create_server(port, max_clients)
	if result != OK:
		return result
	_peer = candidate
	multiplayer.multiplayer_peer = _peer
	connection_status_changed.emit(multiplayer.get_connection_status())
	return OK

func join(address: String, port: int = DEFAULT_PORT) -> Error:
	close()
	var host_address := address.strip_edges()
	if host_address.is_empty() or port < 1024 or port > 65535:
		return ERR_INVALID_PARAMETER
	var candidate := ENetMultiplayerPeer.new()
	var result := candidate.create_client(host_address, port)
	if result != OK:
		return result
	_peer = candidate
	multiplayer.multiplayer_peer = _peer
	connection_status_changed.emit(multiplayer.get_connection_status())
	return OK

func start_match(map_id: String, player_count: int) -> void:
	if not is_host() or not IslandMap.MAPS.has(map_id) or player_count not in [10, 20, 30, 40]:
		return
	match_map_id = map_id
	match_player_count = player_count
	_rpc_start_match.rpc(match_map_id, match_player_count)
	match_started.emit()

@rpc("authority", "call_remote", "reliable")
func _rpc_start_match(map_id: String, player_count: int) -> void:
	if multiplayer.is_server() or not IslandMap.MAPS.has(map_id) or player_count not in [10, 20, 30, 40]:
		return
	match_map_id = map_id
	match_player_count = player_count
	match_started.emit()

func close() -> void:
	multiplayer.multiplayer_peer = null
	if _peer:
		_peer.close()
	_peer = null
	connection_status_changed.emit(MultiplayerPeer.CONNECTION_DISCONNECTED)

func is_host() -> bool:
	return _peer != null and multiplayer.is_server()

func is_connected_to_session() -> bool:
	return _peer != null and multiplayer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func is_connection_pending() -> bool:
	return _peer != null and multiplayer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING

func get_connection_status() -> int:
	if _peer == null:
		return MultiplayerPeer.CONNECTION_DISCONNECTED
	return multiplayer.get_connection_status()

func local_peer_id() -> int:
	if _peer == null:
		return 0
	return multiplayer.get_unique_id()

static func bots_needed(total_players: int, connected_clients: int) -> int:
	if total_players < 1 or connected_clients < 0:
		return 0
	return maxi(0, total_players - connected_clients - 1)

func peer_count() -> int:
	if _peer == null:
		return 0
	return multiplayer.get_peers().size()

func connected_peer_ids() -> PackedInt32Array:
	if _peer == null:
		return PackedInt32Array()
	return multiplayer.get_peers()

func _on_peer_connected(peer_id: int) -> void:
	peer_joined.emit(peer_id)
	connection_status_changed.emit(multiplayer.get_connection_status())

func _on_peer_disconnected(peer_id: int) -> void:
	peer_left.emit(peer_id)
	connection_status_changed.emit(multiplayer.get_connection_status())

func _on_connected_to_server() -> void:
	connection_status_changed.emit(multiplayer.get_connection_status())

func _on_connection_failed() -> void:
	close()

func _on_server_disconnected() -> void:
	close()

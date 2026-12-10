extends Node

signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal connected_to_host
signal connection_failed
signal match_config_received(p1_char: int, p2_char: int)
signal char_submitted_by_remote(raw_char: String, elapsed_ms: int)
signal snapshot_received(snapshot: Dictionary)

const DEFAULT_PORT := 7777

var active_mode: GameTypes.GameMode = GameTypes.GameMode.VS_CPU
var selected_local_char: GameTypes.Character = GameTypes.Character.YIN
var pending_p1_char: GameTypes.Character = GameTypes.Character.YIN
var pending_p2_char: GameTypes.Character = GameTypes.Character.YANG
var remote_peer_id: int = -1


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_steam_peer() -> Error:
	_close_peer_only()
	var peer := SteamMultiplayerPeer.new()
	var err := peer.create_host(0)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	active_mode = GameTypes.GameMode.ONLINE_PVP
	return OK


func join_steam_peer(host_steam_id: int) -> Error:
	_close_peer_only()
	var peer := SteamMultiplayerPeer.new()
	var err := peer.create_client(host_steam_id, 0)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	active_mode = GameTypes.GameMode.ONLINE_PVP
	return OK


func host_game(port: int = DEFAULT_PORT) -> Error:
	disconnect_game()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	active_mode = GameTypes.GameMode.ONLINE_PVP
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_game()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	active_mode = GameTypes.GameMode.ONLINE_PVP
	return OK


func _close_peer_only() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	remote_peer_id = -1


func disconnect_game() -> void:
	_close_peer_only()
	SteamManager.leave_lobby()


func is_online() -> bool:
	return active_mode == GameTypes.GameMode.ONLINE_PVP and multiplayer.multiplayer_peer != null


func is_host() -> bool:
	return not is_online() or multiplayer.is_server()


func get_local_player_idx() -> int:
	if not is_online():
		return 0
	return 0 if multiplayer.is_server() else 1


func send_start_match(p1_char: GameTypes.Character, p2_char: GameTypes.Character) -> void:
	if is_online() and multiplayer.is_server() and remote_peer_id != -1:
		rpc_id(remote_peer_id, "rpc_start_match", int(p1_char), int(p2_char))


func send_char_to_host(raw_char: String, elapsed_ms: int) -> void:
	if is_online() and not multiplayer.is_server():
		rpc_id(1, "rpc_submit_char", raw_char, elapsed_ms)


func broadcast_snapshot(snapshot: Dictionary) -> void:
	if is_online() and multiplayer.is_server() and remote_peer_id != -1:
		rpc_id(remote_peer_id, "rpc_sync_snapshot", snapshot)


@rpc("authority", "call_remote", "reliable")
func rpc_start_match(p1_char: int, p2_char: int) -> void:
	match_config_received.emit(p1_char, p2_char)


@rpc("any_peer", "call_remote", "reliable")
func rpc_submit_char(raw_char: String, elapsed_ms: int) -> void:
	if not multiplayer.is_server():
		return
	char_submitted_by_remote.emit(raw_char, elapsed_ms)


@rpc("authority", "call_remote", "reliable")
func rpc_sync_snapshot(snapshot: Dictionary) -> void:
	snapshot_received.emit(snapshot)


func _on_peer_connected(id: int) -> void:
	remote_peer_id = id
	peer_joined.emit(id)


func _on_peer_disconnected(id: int) -> void:
	if remote_peer_id == id:
		remote_peer_id = -1
	peer_left.emit(id)


func _on_connected_to_server() -> void:
	remote_peer_id = 1
	connected_to_host.emit()


func _on_connection_failed() -> void:
	disconnect_game()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	disconnect_game()
	peer_left.emit(1)

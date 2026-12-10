extends Node

signal steam_initialized(ok: bool, msg: String)
signal lobby_created_ok(lobby_id: int)
signal lobby_joined_ok(lobby_id: int, host_steam_id: int)
signal lobby_list_updated(lobbies: Array[Dictionary])
signal lobby_members_changed
signal lobby_error(msg: String)

const LOBBY_GAME_TAG := "Grisalla_v1"

var is_steam_running: bool = false
var steam_id: int = 0
var steam_username: String = "Jugador"
var current_lobby_id: int = 0
var current_lobby_host_id: int = 0


func _ready() -> void:
	var init_res: Dictionary = Steam.steamInitEx(480)
	var status: int = int(init_res.get("status", -1))
	is_steam_running = (status == 0)

	if is_steam_running:
		steam_id = Steam.getSteamID()
		steam_username = Steam.getPersonaName()
		_connect_steam_signals()
		steam_initialized.emit(true, "Steam conectado: %s" % steam_username)
	else:
		steam_initialized.emit(false, "Steam no detectado (%s)" % init_res.get("verbal", "error"))


func _process(_delta: float) -> void:
	if is_steam_running:
		Steam.run_callbacks()


func _connect_steam_signals() -> void:
	Steam.lobby_created.connect(_on_lobby_created)
	Steam.lobby_joined.connect(_on_lobby_joined)
	Steam.lobby_match_list.connect(_on_lobby_match_list)
	Steam.lobby_chat_update.connect(_on_lobby_chat_update)
	Steam.join_requested.connect(_on_join_requested)


func create_lobby(is_private: bool) -> void:
	if not is_steam_running:
		lobby_error.emit("Steam no está iniciado.")
		return
	leave_lobby()
	var lobby_type := Steam.LOBBY_TYPE_FRIENDS_ONLY if is_private else Steam.LOBBY_TYPE_PUBLIC
	Steam.createLobby(lobby_type, 2)


func request_lobby_list() -> void:
	if not is_steam_running:
		lobby_error.emit("Steam no está iniciado.")
		return
	Steam.addRequestLobbyListStringFilter("game", LOBBY_GAME_TAG, Steam.LOBBY_COMPARISON_EQUAL)
	Steam.addRequestLobbyListDistanceFilter(Steam.LOBBY_DISTANCE_FILTER_WORLDWIDE)
	Steam.requestLobbyList()


func join_lobby(lobby_id: int) -> void:
	if not is_steam_running:
		lobby_error.emit("Steam no está iniciado.")
		return
	if lobby_id <= 0:
		lobby_error.emit("ID de lobby inválida.")
		return
	leave_lobby()
	Steam.joinLobby(lobby_id)


func leave_lobby() -> void:
	if is_steam_running and current_lobby_id != 0:
		Steam.leaveLobby(current_lobby_id)
	current_lobby_id = 0
	current_lobby_host_id = 0


func open_invite_overlay() -> void:
	if is_steam_running and current_lobby_id != 0:
		Steam.activateGameOverlayInviteDialog(current_lobby_id)


func get_lobby_member_count() -> int:
	if not is_steam_running or current_lobby_id == 0:
		return 0
	return Steam.getNumLobbyMembers(current_lobby_id)


func is_lobby_host() -> bool:
	return is_steam_running and current_lobby_id != 0 and current_lobby_host_id == steam_id


func _on_lobby_created(connect_code: int, lobby_id: int) -> void:
	if connect_code != 1:
		lobby_error.emit("No se pudo crear el lobby (código %d)." % connect_code)
		return
	current_lobby_id = lobby_id
	current_lobby_host_id = steam_id
	Steam.setLobbyData(lobby_id, "game", LOBBY_GAME_TAG)
	Steam.setLobbyData(lobby_id, "name", "Partida de %s" % steam_username)
	lobby_created_ok.emit(lobby_id)


func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response != 1:
		lobby_error.emit("No se pudo unir al lobby (respuesta %d)." % response)
		return
	current_lobby_id = lobby_id
	current_lobby_host_id = Steam.getLobbyOwner(lobby_id)
	lobby_joined_ok.emit(lobby_id, current_lobby_host_id)


func _on_lobby_match_list(lobbies: Array) -> void:
	var results: Array[Dictionary] = []
	for lid in lobbies:
		var lobby_id := int(lid)
		var l_name := Steam.getLobbyData(lobby_id, "name")
		if l_name.is_empty():
			l_name = "Lobby %d" % lobby_id
		var members := Steam.getNumLobbyMembers(lobby_id)
		var max_members := Steam.getLobbyMemberLimit(lobby_id)
		if members < max_members:
			results.append({
				"id": lobby_id,
				"name": l_name,
				"members": members,
				"max_members": max_members
			})
	lobby_list_updated.emit(results)


func _on_lobby_chat_update(_lobby_id: int, _changed_id: int, _making_change_id: int, _chat_state: int) -> void:
	if current_lobby_id != 0:
		current_lobby_host_id = Steam.getLobbyOwner(current_lobby_id)
	lobby_members_changed.emit()


func _on_join_requested(lobby_id: int, _friend_id: int) -> void:
	join_lobby(lobby_id)

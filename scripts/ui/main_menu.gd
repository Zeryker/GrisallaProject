extends Control

@onready var status_label: Label = %StatusLabel
@onready var steam_status_label: Label = %SteamStatusLabel

@onready var lobby_browser_box: VBoxContainer = %LobbyBrowserBox
@onready var lobby_room_box: VBoxContainer = %LobbyRoomBox
@onready var lobby_list: ItemList = %LobbyList
@onready var lobby_id_input: LineEdit = %LobbyIdInput
@onready var current_lobby_label: Label = %CurrentLobbyLabel


func _ready() -> void:
	NetworkManager.peer_joined.connect(_on_peer_joined)
	NetworkManager.connected_to_host.connect(_on_connected_to_host)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.match_config_received.connect(_on_match_config_received)

	SteamManager.steam_initialized.connect(_on_steam_initialized)
	SteamManager.lobby_created_ok.connect(_on_lobby_created_ok)
	SteamManager.lobby_joined_ok.connect(_on_lobby_joined_ok)
	SteamManager.lobby_list_updated.connect(_on_lobby_list_updated)
	SteamManager.lobby_error.connect(_on_lobby_error)

	if SteamManager.is_steam_running:
		steam_status_label.text = "Steam: %s" % SteamManager.steam_username
	else:
		steam_status_label.text = "Steam no detectado (abre Steam para jugar Online)"


func _on_yin_cpu_pressed() -> void:
	_start_vs_cpu(GameTypes.Character.YIN)


func _on_yang_cpu_pressed() -> void:
	_start_vs_cpu(GameTypes.Character.YANG)


func _start_vs_cpu(player_char: GameTypes.Character) -> void:
	NetworkManager.disconnect_game()
	NetworkManager.active_mode = GameTypes.GameMode.VS_CPU
	NetworkManager.pending_p1_char = player_char
	NetworkManager.pending_p2_char = GameTypes.Character.YANG if player_char == GameTypes.Character.YIN else GameTypes.Character.YIN
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


func _on_create_public_pressed() -> void:
	status_label.text = "Creando lobby público..."
	SteamManager.create_lobby(false)


func _on_create_private_pressed() -> void:
	status_label.text = "Creando lobby privado (solo amigos)..."
	SteamManager.create_lobby(true)


func _on_refresh_lobbies_pressed() -> void:
	status_label.text = "Buscando lobbies públicos..."
	lobby_list.clear()
	SteamManager.request_lobby_list()


func _on_join_selected_pressed() -> void:
	var selected := lobby_list.get_selected_items()
	if selected.is_empty():
		status_label.text = "Selecciona un lobby de la lista."
		return
	var lobby_id := int(lobby_list.get_item_metadata(selected[0]))
	status_label.text = "Uniéndose al lobby %d..." % lobby_id
	SteamManager.join_lobby(lobby_id)


func _on_join_by_id_pressed() -> void:
	var raw := lobby_id_input.text.strip_edges()
	if not raw.is_valid_int():
		status_label.text = "Ingresa una ID de lobby válida."
		return
	var lobby_id := int(raw)
	status_label.text = "Uniéndose al lobby %d..." % lobby_id
	SteamManager.join_lobby(lobby_id)


func _on_copy_id_pressed() -> void:
	if SteamManager.current_lobby_id != 0:
		DisplayServer.clipboard_set(str(SteamManager.current_lobby_id))
		status_label.text = "ID copiada al portapapeles."


func _on_invite_friend_pressed() -> void:
	SteamManager.open_invite_overlay()


func _on_leave_lobby_pressed() -> void:
	NetworkManager.disconnect_game()
	lobby_room_box.visible = false
	lobby_browser_box.visible = true
	status_label.text = "Saliste del lobby."


func _on_steam_initialized(ok: bool, msg: String) -> void:
	steam_status_label.text = msg if ok else "Steam no detectado"


func _on_lobby_created_ok(lobby_id: int) -> void:
	var err := NetworkManager.host_steam_peer()
	if err != OK:
		status_label.text = "Error al iniciar host P2P (código %d)" % err
		SteamManager.leave_lobby()
		return
	lobby_browser_box.visible = false
	lobby_room_box.visible = true
	current_lobby_label.text = "Lobby ID: %d\nEsperando a un rival..." % lobby_id
	status_label.text = "Lobby creado. Comparte la ID o invita desde Steam."


func _on_lobby_joined_ok(_lobby_id: int, host_steam_id: int) -> void:
	if SteamManager.is_lobby_host():
		return
	var err := NetworkManager.join_steam_peer(host_steam_id)
	if err != OK:
		status_label.text = "Error al conectar con el Host (código %d)" % err
		SteamManager.leave_lobby()
		return
	status_label.text = "Conectando al Host por Steam P2P..."


func _on_lobby_list_updated(lobbies: Array[Dictionary]) -> void:
	lobby_list.clear()
	if lobbies.is_empty():
		status_label.text = "No se encontraron lobbies públicos."
		return
	for info in lobbies:
		var label := "%s (%d/%d)" % [info["name"], info["members"], info["max_members"]]
		var idx := lobby_list.add_item(label)
		lobby_list.set_item_metadata(idx, info["id"])
	status_label.text = "%d lobby(s) encontrados." % lobbies.size()


func _on_lobby_error(msg: String) -> void:
	status_label.text = msg


func _on_peer_joined(_id: int) -> void:
	if not NetworkManager.is_host():
		return
	var p1_char := GameTypes.Character.YIN if randi() % 2 == 0 else GameTypes.Character.YANG
	var p2_char := GameTypes.Character.YANG if p1_char == GameTypes.Character.YIN else GameTypes.Character.YIN
	NetworkManager.pending_p1_char = p1_char
	NetworkManager.pending_p2_char = p2_char
	NetworkManager.send_start_match(p1_char, p2_char)
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


func _on_connected_to_host() -> void:
	status_label.text = "Conectado. Esperando asignación de personaje..."


func _on_connection_failed() -> void:
	lobby_room_box.visible = false
	lobby_browser_box.visible = true
	status_label.text = "No se pudo conectar al Host."


func _on_match_config_received(p1_char: int, p2_char: int) -> void:
	NetworkManager.pending_p1_char = p1_char as GameTypes.Character
	NetworkManager.pending_p2_char = p2_char as GameTypes.Character
	get_tree().change_scene_to_file("res://scenes/battle.tscn")

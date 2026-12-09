extends Control

@onready var ip_input: LineEdit = %IpInput
@onready var port_input: LineEdit = %PortInput
@onready var status_label: Label = %StatusLabel
@onready var host_btn: Button = %HostButton
@onready var join_btn: Button = %JoinButton


func _ready() -> void:
	NetworkManager.peer_joined.connect(_on_peer_joined)
	NetworkManager.connected_to_host.connect(_on_connected_to_host)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.match_config_received.connect(_on_match_config_received)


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


func _on_host_pressed() -> void:
	var port := int(port_input.text) if port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
	var err := NetworkManager.host_game(port)
	if err != OK:
		status_label.text = "Error al crear servidor (código %d)" % err
		return
	host_btn.disabled = true
	join_btn.disabled = true
	status_label.text = "Esperando rival en puerto %d..." % port


func _on_join_pressed() -> void:
	var ip := ip_input.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	var port := int(port_input.text) if port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
	var err := NetworkManager.join_game(ip, port)
	if err != OK:
		status_label.text = "Error al conectar (código %d)" % err
		return
	host_btn.disabled = true
	join_btn.disabled = true
	status_label.text = "Conectando a %s:%d..." % [ip, port]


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
	host_btn.disabled = false
	join_btn.disabled = false
	status_label.text = "No se pudo conectar al Host."


func _on_match_config_received(p1_char: int, p2_char: int) -> void:
	NetworkManager.pending_p1_char = p1_char as GameTypes.Character
	NetworkManager.pending_p2_char = p2_char as GameTypes.Character
	get_tree().change_scene_to_file("res://scenes/battle.tscn")

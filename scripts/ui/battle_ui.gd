extends Control

@onready var match_controller: MatchController = $MatchController
@onready var cpu_opponent: CpuOpponent = $CpuOpponent

@onready var set_label: Label = %SetLabel
@onready var phase_label: Label = %PhaseLabel
@onready var timer_label: Label = %TimerLabel

@onready var p1_name_label: Label = %P1NameLabel
@onready var p1_lives_label: Label = %P1LivesLabel
@onready var p1_charge_label: Label = %P1ChargeLabel
@onready var p1_sets_label: Label = %P1SetsLabel
@onready var p1_sprite: ColorRect = %P1Sprite

@onready var p2_name_label: Label = %P2NameLabel
@onready var p2_lives_label: Label = %P2LivesLabel
@onready var p2_charge_label: Label = %P2ChargeLabel
@onready var p2_sets_label: Label = %P2SetsLabel
@onready var p2_sprite: ColorRect = %P2Sprite

@onready var word_labels: Array[RichTextLabel] = [%Word0, %Word1, %Word2]
@onready var word_tags: Array[Label] = [%Tag0, %Tag1, %Tag2]
@onready var word_rows: Array[HBoxContainer] = [%Row0, %Row1, %Row2]
@onready var status_label: Label = %BattleStatusLabel
@onready var back_button: Button = %BackButton

var _local_idx: int = 0


func _ready() -> void:
	_local_idx = NetworkManager.get_local_player_idx()
	var is_auth := NetworkManager.is_host()

	match_controller.state_changed.connect(_refresh_ui)
	match_controller.phase_started.connect(_on_phase_started)
	match_controller.match_finished.connect(_on_match_finished)

	if NetworkManager.active_mode == GameTypes.GameMode.VS_CPU:
		cpu_opponent.setup(match_controller, 1)
	else:
		NetworkManager.char_submitted_by_remote.connect(_on_remote_char)
		NetworkManager.snapshot_received.connect(_on_snapshot_received)
		NetworkManager.peer_left.connect(_on_peer_left)

	match_controller.start_match(
		NetworkManager.active_mode,
		NetworkManager.pending_p1_char,
		NetworkManager.pending_p2_char,
		is_auth,
		_local_idx
	)
	_refresh_ui()


func _process(_delta: float) -> void:
	timer_label.text = "%.1fs" % maxf(0.0, match_controller.phase_timer)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.unicode <= 0:
		return

	var ch := String.chr(key_ev.unicode)
	if not GameTypes.is_valid_letter(ch):
		return

	var elapsed_ms := match_controller.get_local_elapsed_ms()
	if NetworkManager.is_host():
		if match_controller.submit_char(_local_idx, ch, elapsed_ms):
			_sync_if_host()
	else:
		# Client-side prediction: update local UI immediately, then send timed char to Host
		if match_controller.submit_char(_local_idx, ch, elapsed_ms):
			NetworkManager.send_char_to_host(ch, elapsed_ms)


func _on_remote_char(raw_char: String, elapsed_ms: int) -> void:
	if NetworkManager.is_host():
		if match_controller.submit_char(1, raw_char, elapsed_ms):
			_sync_if_host()


func _on_snapshot_received(snap: Dictionary) -> void:
	match_controller.import_snapshot(snap)


func _on_phase_started(_phase: GameTypes.RoundPhase, _info: Dictionary) -> void:
	_sync_if_host()
	_refresh_ui()


func _sync_if_host() -> void:
	if NetworkManager.is_online() and NetworkManager.is_host():
		NetworkManager.broadcast_snapshot(match_controller.export_snapshot())


func _on_match_finished(_winner_idx: int, _is_draw: bool, reason: String) -> void:
	status_label.text = reason
	back_button.visible = true


func _on_peer_left(_id: int) -> void:
	status_label.text = "El rival se desconectó."
	back_button.visible = true


func _on_back_button_pressed() -> void:
	NetworkManager.disconnect_game()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _refresh_ui() -> void:
	if match_controller.players.size() < 2:
		return

	var p1 := match_controller.players[0]
	var p2 := match_controller.players[1]

	set_label.text = "Set %d (Al mejor de 3)" % match_controller.set_number
	phase_label.text = _phase_title(match_controller.current_phase)

	var p1_tag := " (Tú)" if _local_idx == 0 else " (Rival)"
	var p2_tag := " (Tú)" if _local_idx == 1 else (" (CPU)" if match_controller.mode == GameTypes.GameMode.VS_CPU else " (Rival)")

	p1_name_label.text = GameTypes.character_name(p1["character"]) + p1_tag
	p1_lives_label.text = "Vidas: %d / 10" % p1["lives"]
	p1_charge_label.text = "Especial: %d / 4" % p1["charge"]
	p1_sets_label.text = "Sets: %d" % p1["sets_won"]
	p1_sprite.color = Color(0.15, 0.15, 0.2) if p1["character"] == GameTypes.Character.YIN else Color(0.9, 0.9, 0.85)

	p2_name_label.text = GameTypes.character_name(p2["character"]) + p2_tag
	p2_lives_label.text = "Vidas: %d / 10" % p2["lives"]
	p2_charge_label.text = "Especial: %d / 4" % p2["charge"]
	p2_sets_label.text = "Sets: %d" % p2["sets_won"]
	p2_sprite.color = Color(0.15, 0.15, 0.2) if p2["character"] == GameTypes.Character.YIN else Color(0.9, 0.9, 0.85)

	_refresh_words()

	if match_controller.current_phase == GameTypes.RoundPhase.MATCH_END:
		back_button.visible = true


func _refresh_words() -> void:
	var phase := match_controller.current_phase
	var local_session := match_controller.sessions[_local_idx]

	for i in 3:
		word_rows[i].visible = false

	match phase:
		GameTypes.RoundPhase.INTRO:
			status_label.text = "¡%s vs %s!" % [
				GameTypes.character_name(match_controller.players[0]["character"]),
				GameTypes.character_name(match_controller.players[1]["character"])
			]
		GameTypes.RoundPhase.NORMAL_TYPING:
			status_label.text = "Escribe una palabra:"
			var chosen := local_session.selected_index
			for i in mini(3, local_session.options.size()):
				var show_row := (chosen == -1) or (chosen == i)
				word_rows[i].visible = show_row
				word_tags[i].text = GameTypes.attack_name(i as GameTypes.AttackType)
				word_labels[i].text = "[center]%s[/center]" % local_session.render_bbcode(i)
		GameTypes.RoundPhase.POWER_CLASH:
			status_label.text = "¡POWER CLASH! Escribe sin errores:"
			word_rows[0].visible = true
			word_tags[0].text = "CLASH"
			word_labels[0].text = "[center]%s[/center]" % local_session.render_bbcode(0)
		GameTypes.RoundPhase.SPECIAL_ATTACK:
			var exec := match_controller.special_executor
			var exec_char: GameTypes.Character = match_controller.players[exec]["character"]
			if exec == _local_idx:
				status_label.text = "¡TU ATAQUE ESPECIAL (%s)! Escribe el poema:" % GameTypes.character_name(exec_char)
			else:
				status_label.text = "Ataque Especial de %s (observando):" % GameTypes.character_name(exec_char)
			var exec_session := match_controller.sessions[exec]
			word_rows[0].visible = true
			word_tags[0].text = "ESPECIAL"
			word_labels[0].text = "[center]%s[/center]" % exec_session.render_bbcode(0)
		GameTypes.RoundPhase.ROUND_ANIMATION, GameTypes.RoundPhase.SET_END, GameTypes.RoundPhase.MATCH_END:
			status_label.text = match_controller.last_resolution_text


func _phase_title(phase: GameTypes.RoundPhase) -> String:
	match phase:
		GameTypes.RoundPhase.INTRO: return "Presentación"
		GameTypes.RoundPhase.NORMAL_TYPING: return "Ronda Normal"
		GameTypes.RoundPhase.POWER_CLASH: return "Power Clash"
		GameTypes.RoundPhase.SPECIAL_ATTACK: return "Ataque Especial"
		GameTypes.RoundPhase.ROUND_ANIMATION: return "Animación"
		GameTypes.RoundPhase.SET_END: return "Fin de Set"
		GameTypes.RoundPhase.MATCH_END: return "Fin de Partida"
	return ""

class_name MatchController
extends Node

signal state_changed
signal phase_started(phase: GameTypes.RoundPhase, info: Dictionary)
signal round_resolved(summary: Dictionary)
signal match_finished(winner_idx: int, is_draw: bool, reason: String)

const NORMAL_GRACE_SEC := 0.25
const CLASH_VERIFY_GRACE_SEC := 0.25

var word_pool := WordPool.new()
var mode: GameTypes.GameMode = GameTypes.GameMode.VS_CPU
var is_authoritative: bool = true
var local_player_idx: int = 0

var players: Array[Dictionary] = []
var sessions: Array[TypingSession] = []

var set_number: int = 1
var round_number: int = 0
var afk_rounds: int = 0
var current_phase: GameTypes.RoundPhase = GameTypes.RoundPhase.NONE
var phase_timer: float = 0.0
var round_start_ticks_ms: int = 0
var special_executor: int = -1
var last_resolution_text: String = ""
var current_words: Array[String] = []

var _grace_active: bool = false
var _grace_timer: float = 0.0
var _clash_finish_ms: Array[int] = [-1, -1]


func _ready() -> void:
	word_pool.load_from_file("res://words_pool.json")
	sessions = [TypingSession.new(), TypingSession.new()]


func start_match(p_mode: GameTypes.GameMode, p1_char: GameTypes.Character, p2_char: GameTypes.Character, authoritative: bool = true, p_local_idx: int = 0) -> void:
	mode = p_mode
	is_authoritative = authoritative
	local_player_idx = p_local_idx
	set_number = 1
	round_number = 0
	afk_rounds = 0
	special_executor = -1
	last_resolution_text = ""

	players = [
		{
			"character": p1_char,
			"lives": GameTypes.STARTING_LIVES,
			"charge": 0,
			"sets_won": 0
		},
		{
			"character": p2_char,
			"lives": GameTypes.STARTING_LIVES,
			"charge": 0,
			"sets_won": 0
		}
	]

	_enter_phase(GameTypes.RoundPhase.INTRO, GameTypes.INTRO_DURATION)


func _process(delta: float) -> void:
	if not is_authoritative:
		if phase_timer > 0.0:
			phase_timer = maxf(0.0, phase_timer - delta)
		return

	if current_phase == GameTypes.RoundPhase.NONE or current_phase == GameTypes.RoundPhase.MATCH_END:
		return

	if _grace_active:
		_grace_timer -= delta
		if _grace_timer <= 0.0:
			_grace_active = false
			if current_phase == GameTypes.RoundPhase.NORMAL_TYPING:
				_resolve_normal_round()
			elif current_phase == GameTypes.RoundPhase.POWER_CLASH:
				_resolve_power_clash_after_grace()
		return

	phase_timer -= delta
	if phase_timer > 0.0:
		return

	match current_phase:
		GameTypes.RoundPhase.INTRO:
			_start_next_round()
		GameTypes.RoundPhase.NORMAL_TYPING:
			if mode == GameTypes.GameMode.ONLINE_PVP:
				_grace_active = true
				_grace_timer = NORMAL_GRACE_SEC
			else:
				_resolve_normal_round()
		GameTypes.RoundPhase.POWER_CLASH:
			_resolve_power_clash_timeout()
		GameTypes.RoundPhase.SPECIAL_ATTACK:
			_resolve_special_attack()
		GameTypes.RoundPhase.ROUND_ANIMATION:
			_start_next_round()
		GameTypes.RoundPhase.SET_END:
			_start_next_set()


func get_local_elapsed_ms() -> int:
	return maxi(0, Time.get_ticks_msec() - round_start_ticks_ms)


func submit_char(player_idx: int, raw_char: String, client_elapsed_ms: int = -1) -> bool:
	if player_idx < 0 or player_idx > 1:
		return false
	if current_phase not in [GameTypes.RoundPhase.NORMAL_TYPING, GameTypes.RoundPhase.POWER_CLASH, GameTypes.RoundPhase.SPECIAL_ATTACK]:
		return false
	if current_phase == GameTypes.RoundPhase.SPECIAL_ATTACK and player_idx != special_executor:
		return false

	# During online grace period, only accept inputs that happened within the player's local round window
	if is_authoritative and _grace_active and current_phase == GameTypes.RoundPhase.NORMAL_TYPING:
		if client_elapsed_ms < 0 or client_elapsed_ms > int(GameTypes.NORMAL_DURATION * 1000.0):
			return false

	var changed := sessions[player_idx].process_char(raw_char)
	if not changed:
		return false

	afk_rounds = 0
	state_changed.emit()

	if is_authoritative:
		if current_phase == GameTypes.RoundPhase.POWER_CLASH and sessions[player_idx].completed:
			var elapsed := client_elapsed_ms if client_elapsed_ms >= 0 else get_local_elapsed_ms()
			_clash_finish_ms[player_idx] = elapsed
			if mode == GameTypes.GameMode.VS_CPU:
				_resolve_power_clash_winner(player_idx)
			else:
				var other := 1 - player_idx
				if _clash_finish_ms[other] >= 0:
					_grace_active = false
					var winner := 0 if _clash_finish_ms[0] <= _clash_finish_ms[1] else 1
					_resolve_power_clash_winner(winner)
				elif not _grace_active:
					_grace_active = true
					_grace_timer = CLASH_VERIFY_GRACE_SEC
		elif current_phase == GameTypes.RoundPhase.SPECIAL_ATTACK and sessions[player_idx].completed:
			_resolve_special_attack()

	return true


func _start_next_round() -> void:
	round_number += 1

	for i in 2:
		if players[i]["charge"] >= GameTypes.SPECIAL_CHARGE_MAX:
			special_executor = i
			var phrase := word_pool.pick_special_phrase(players[i]["character"])
			current_words = [phrase]
			sessions[0].setup(TypingSession.Mode.SPECIAL, current_words)
			sessions[1].setup(TypingSession.Mode.SPECIAL, current_words)
			_enter_phase(GameTypes.RoundPhase.SPECIAL_ATTACK, GameTypes.SPECIAL_DURATION)
			return

	special_executor = -1
	var yin_lives := _get_character_lives(GameTypes.Character.YIN)
	var yang_lives := _get_character_lives(GameTypes.Character.YANG)
	current_words = word_pool.pick_round_words(yin_lives, yang_lives)
	sessions[0].setup(TypingSession.Mode.NORMAL, current_words)
	sessions[1].setup(TypingSession.Mode.NORMAL, current_words)
	_enter_phase(GameTypes.RoundPhase.NORMAL_TYPING, GameTypes.NORMAL_DURATION)


func _resolve_normal_round() -> void:
	var any_p1 := sessions[0].any_input
	var any_p2 := sessions[1].any_input

	if not any_p1 and not any_p2:
		afk_rounds += 1
		if afk_rounds >= GameTypes.AFK_ROUNDS_FOR_DRAW:
			last_resolution_text = "Empate por inactividad (3 rondas sin escribir)."
			_enter_phase(GameTypes.RoundPhase.MATCH_END, 0.0)
			match_finished.emit(-1, true, last_resolution_text)
			return
	else:
		afk_rounds = 0

	var p1_done := sessions[0].completed
	var p2_done := sessions[1].completed

	if not p1_done and not p2_done:
		_adjust_charge(0, -1)
		_adjust_charge(1, -1)
		last_resolution_text = "Ninguno completó su palabra. Sin daño."
		round_resolved.emit({"winner": -1, "text": last_resolution_text})
		_enter_phase(GameTypes.RoundPhase.ROUND_ANIMATION, GameTypes.ANIMATION_DURATION)
		return

	if p1_done and not p2_done:
		_apply_normal_win(0, 1, "J1 gana por tiempo (J2 no terminó).")
		return

	if p2_done and not p1_done:
		_apply_normal_win(1, 0, "J2 gana por tiempo (J1 no terminó).")
		return

	var p1_perf := sessions[0].is_perfect()
	var p2_perf := sessions[1].is_perfect()

	if p1_perf and not p2_perf:
		_apply_normal_win(0, 1, "J1 escribió perfecto y J2 falló.")
		return
	if p2_perf and not p1_perf:
		_apply_normal_win(1, 0, "J2 escribió perfecto y J1 falló.")
		return

	var atk1 := sessions[0].get_selected_attack_type()
	var atk2 := sessions[1].get_selected_attack_type()
	var cmp := GameTypes.rps_compare(atk1, atk2)

	if cmp == 0:
		if not p1_perf:
			_adjust_charge(0, -1)
		if not p2_perf:
			_adjust_charge(1, -1)
		var clash_word := word_pool.pick_clash_word()
		current_words = [clash_word]
		sessions[0].setup(TypingSession.Mode.POWER_CLASH, current_words)
		sessions[1].setup(TypingSession.Mode.POWER_CLASH, current_words)
		last_resolution_text = "¡POWER CLASH! (%s vs %s)" % [GameTypes.attack_name(atk1), GameTypes.attack_name(atk2)]
		_enter_phase(GameTypes.RoundPhase.POWER_CLASH, GameTypes.POWER_CLASH_DURATION)
	elif cmp == 1:
		_apply_normal_win(0, 1, "J1 gana con %s vs %s." % [GameTypes.attack_name(atk1), GameTypes.attack_name(atk2)])
	else:
		_apply_normal_win(1, 0, "J2 gana con %s vs %s." % [GameTypes.attack_name(atk2), GameTypes.attack_name(atk1)])


func _apply_normal_win(winner: int, loser: int, reason: String) -> void:
	var w_perf := sessions[winner].is_perfect()
	var l_done := sessions[loser].completed
	var l_perf := l_done and sessions[loser].is_perfect()

	if w_perf:
		_adjust_charge(winner, 1)
	else:
		_adjust_charge(winner, -1)

	if not l_perf:
		_adjust_charge(loser, -1)

	_transfer_lives(winner, loser, 1)
	last_resolution_text = reason
	round_resolved.emit({"winner": winner, "text": reason})
	_check_set_or_continue()


func _resolve_power_clash_after_grace() -> void:
	if _clash_finish_ms[0] >= 0 and _clash_finish_ms[1] >= 0:
		var winner := 0 if _clash_finish_ms[0] <= _clash_finish_ms[1] else 1
		_resolve_power_clash_winner(winner)
	elif _clash_finish_ms[0] >= 0:
		_resolve_power_clash_winner(0)
	elif _clash_finish_ms[1] >= 0:
		_resolve_power_clash_winner(1)
	else:
		_resolve_power_clash_timeout()


func _resolve_power_clash_winner(winner: int) -> void:
	var loser := 1 - winner
	_adjust_charge(winner, 1)
	_adjust_charge(loser, -1)
	_transfer_lives(winner, loser, 1)
	last_resolution_text = "J%d ganó el Power Clash!" % (winner + 1)
	round_resolved.emit({"winner": winner, "text": last_resolution_text})
	_check_set_or_continue()


func _resolve_power_clash_timeout() -> void:
	_adjust_charge(0, -1)
	_adjust_charge(1, -1)
	last_resolution_text = "Power Clash empatado por tiempo."
	round_resolved.emit({"winner": -1, "text": last_resolution_text})
	_enter_phase(GameTypes.RoundPhase.ROUND_ANIMATION, GameTypes.ANIMATION_DURATION)


func _resolve_special_attack() -> void:
	var exec := special_executor
	var opp := 1 - exec
	var errors := sessions[exec].get_total_special_errors()

	var amount := 1
	if errors == 0:
		amount = 3
	elif errors < 6:
		amount = 2
	else:
		amount = 1

	_transfer_lives(exec, opp, amount)
	players[0]["charge"] = 0
	players[1]["charge"] = 0

	last_resolution_text = "Ataque Especial de %s: %d errores → ±%d vidas." % [
		GameTypes.character_name(players[exec]["character"]),
		errors,
		amount
	]
	round_resolved.emit({"winner": exec, "text": last_resolution_text})
	_check_set_or_continue()


func _check_set_or_continue() -> void:
	if players[0]["lives"] >= GameTypes.MAX_LIVES or players[1]["lives"] <= GameTypes.MIN_LIVES:
		players[0]["sets_won"] += 1
		_enter_phase(GameTypes.RoundPhase.SET_END, GameTypes.SET_END_DURATION)
	elif players[1]["lives"] >= GameTypes.MAX_LIVES or players[0]["lives"] <= GameTypes.MIN_LIVES:
		players[1]["sets_won"] += 1
		_enter_phase(GameTypes.RoundPhase.SET_END, GameTypes.SET_END_DURATION)
	else:
		_enter_phase(GameTypes.RoundPhase.ROUND_ANIMATION, GameTypes.ANIMATION_DURATION)


func _start_next_set() -> void:
	if players[0]["sets_won"] >= GameTypes.SETS_TO_WIN:
		_enter_phase(GameTypes.RoundPhase.MATCH_END, 0.0)
		match_finished.emit(0, false, "¡J1 (%s) gana la partida!" % GameTypes.character_name(players[0]["character"]))
		return
	if players[1]["sets_won"] >= GameTypes.SETS_TO_WIN:
		_enter_phase(GameTypes.RoundPhase.MATCH_END, 0.0)
		match_finished.emit(1, false, "¡J2 (%s) gana la partida!" % GameTypes.character_name(players[1]["character"]))
		return

	set_number += 1
	round_number = 0
	players[0]["lives"] = GameTypes.STARTING_LIVES
	players[1]["lives"] = GameTypes.STARTING_LIVES
	players[0]["charge"] = 0
	players[1]["charge"] = 0
	_start_next_round()


func _transfer_lives(winner: int, loser: int, amount: int) -> void:
	var actual := mini(amount, players[loser]["lives"])
	players[winner]["lives"] = clampi(players[winner]["lives"] + actual, GameTypes.MIN_LIVES, GameTypes.MAX_LIVES)
	players[loser]["lives"] = clampi(players[loser]["lives"] - actual, GameTypes.MIN_LIVES, GameTypes.MAX_LIVES)


func _adjust_charge(player_idx: int, delta_val: int) -> void:
	players[player_idx]["charge"] = clampi(players[player_idx]["charge"] + delta_val, 0, GameTypes.SPECIAL_CHARGE_MAX)


func _get_character_lives(c: GameTypes.Character) -> int:
	for p in players:
		if p["character"] == c:
			return p["lives"]
	return GameTypes.STARTING_LIVES


func _enter_phase(phase: GameTypes.RoundPhase, duration: float) -> void:
	current_phase = phase
	phase_timer = duration
	round_start_ticks_ms = Time.get_ticks_msec()
	_grace_active = false
	_grace_timer = 0.0
	_clash_finish_ms = [-1, -1]
	state_changed.emit()
	phase_started.emit(phase, export_snapshot())


func export_snapshot() -> Dictionary:
	return {
		"set_number": set_number,
		"round_number": round_number,
		"afk_rounds": afk_rounds,
		"current_phase": current_phase,
		"phase_timer": phase_timer,
		"special_executor": special_executor,
		"last_resolution_text": last_resolution_text,
		"current_words": current_words.duplicate(),
		"players": players.duplicate(true),
		"sessions": [sessions[0].export_state(), sessions[1].export_state()]
	}


func import_snapshot(snap: Dictionary) -> void:
	set_number = int(snap.get("set_number", 1))
	round_number = int(snap.get("round_number", 0))
	afk_rounds = int(snap.get("afk_rounds", 0))
	var new_phase := int(snap.get("current_phase", GameTypes.RoundPhase.NONE)) as GameTypes.RoundPhase
	var phase_changed := (new_phase != current_phase)
	current_phase = new_phase
	phase_timer = float(snap.get("phase_timer", 0.0))
	if phase_changed:
		round_start_ticks_ms = Time.get_ticks_msec()
	special_executor = int(snap.get("special_executor", -1))
	last_resolution_text = str(snap.get("last_resolution_text", ""))

	current_words.clear()
	for w in snap.get("current_words", []):
		current_words.append(str(w))

	players = snap.get("players", []).duplicate(true)

	var s_mode := TypingSession.Mode.NORMAL
	if current_phase == GameTypes.RoundPhase.POWER_CLASH:
		s_mode = TypingSession.Mode.POWER_CLASH
	elif current_phase == GameTypes.RoundPhase.SPECIAL_ATTACK:
		s_mode = TypingSession.Mode.SPECIAL

	var sess_arr: Array = snap.get("sessions", [])
	for i in mini(2, sess_arr.size()):
		if phase_changed:
			sessions[i].setup(s_mode, current_words)
		elif i == local_player_idx and current_phase in [GameTypes.RoundPhase.NORMAL_TYPING, GameTypes.RoundPhase.POWER_CLASH, GameTypes.RoundPhase.SPECIAL_ATTACK]:
			# Keep local client-side prediction if ahead of or equal to host snapshot
			var host_cursor := int(sess_arr[i].get("cursor", 0))
			if sessions[i].cursor >= host_cursor:
				continue
		sessions[i].import_state(sess_arr[i])

	state_changed.emit()
	if phase_changed:
		phase_started.emit(current_phase, snap)

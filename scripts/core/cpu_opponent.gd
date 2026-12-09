class_name CpuOpponent
extends Node

var match_controller: MatchController
var cpu_player_idx: int = 1

var _active: bool = false
var _next_char_timer: float = 0.0
var _target_option: int = 0
var _error_rate: float = 0.03


func setup(controller: MatchController, player_idx: int = 1) -> void:
	match_controller = controller
	cpu_player_idx = player_idx
	if not match_controller.phase_started.is_connected(_on_phase_started):
		match_controller.phase_started.connect(_on_phase_started)


func _on_phase_started(phase: GameTypes.RoundPhase, info: Dictionary) -> void:
	_active = false
	if match_controller.mode != GameTypes.GameMode.VS_CPU:
		return

	match phase:
		GameTypes.RoundPhase.NORMAL_TYPING:
			_active = true
			_target_option = randi() % 3
			_error_rate = randf_range(0.0, 0.05)
			_next_char_timer = randf_range(0.35, 0.65)
		GameTypes.RoundPhase.POWER_CLASH:
			_active = true
			_target_option = 0
			_error_rate = randf_range(0.0, 0.05)
			_next_char_timer = randf_range(0.30, 0.55)
		GameTypes.RoundPhase.SPECIAL_ATTACK:
			if int(info.get("special_executor", -1)) == cpu_player_idx:
				_active = true
				_target_option = 0
				_error_rate = randf_range(0.0, 0.05)
				_next_char_timer = randf_range(0.35, 0.60)


func _process(delta: float) -> void:
	if not _active or match_controller == null:
		return

	var session := match_controller.sessions[cpu_player_idx]
	if session.completed:
		_active = false
		return

	_next_char_timer -= delta
	if _next_char_timer > 0.0:
		return

	_type_next_char(session)
	_next_char_timer = _pick_next_delay(match_controller.current_phase)


func _type_next_char(session: TypingSession) -> void:
	var opt_idx := _target_option if session.selected_index == -1 else session.selected_index
	if opt_idx < 0 or opt_idx >= session.normalized_targets.size():
		_active = false
		return

	var target := session.normalized_targets[opt_idx]
	if session.cursor >= target.length():
		_active = false
		return

	var expected := target[session.cursor]
	var chosen := expected

	# First char in NORMAL mode must match an initial, otherwise simulate 0-5% error
	var can_err := not (session.mode == TypingSession.Mode.NORMAL and session.selected_index == -1)
	if can_err and randf() < _error_rate:
		chosen = _pick_wrong_letter(expected)

	match_controller.submit_char(cpu_player_idx, chosen)


func _pick_wrong_letter(expected: String) -> String:
	const LETTERS := "abcdefghijklmnopqrstuvwxyz"
	var ch := expected
	while ch == expected:
		ch = LETTERS[randi() % LETTERS.length()]
	return ch


func _pick_next_delay(phase: GameTypes.RoundPhase) -> float:
	match phase:
		GameTypes.RoundPhase.POWER_CLASH:
			return randf_range(0.11, 0.27)
		GameTypes.RoundPhase.SPECIAL_ATTACK:
			return randf_range(0.10, 0.22)
		_:
			return randf_range(0.12, 0.24)

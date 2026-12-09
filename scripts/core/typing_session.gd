class_name TypingSession
extends RefCounted

enum Mode { NORMAL, POWER_CLASH, SPECIAL }

var mode: Mode = Mode.NORMAL
var options: Array[String] = []
var normalized_targets: Array[String] = []

var selected_index: int = -1
var cursor: int = 0
var char_results: Array[bool] = []
var error_count: int = 0
var completed: bool = false
var any_input: bool = false


func setup(p_mode: Mode, p_options: Array[String]) -> void:
	mode = p_mode
	options = p_options.duplicate()
	normalized_targets.clear()
	for opt in options:
		normalized_targets.append(GameTypes.normalize_text(opt, true))

	selected_index = 0 if mode != Mode.NORMAL else -1
	cursor = 0
	char_results.clear()
	error_count = 0
	completed = false
	any_input = false


## Processes a single typed character. Returns true if the input changed state.
func process_char(raw_char: String) -> bool:
	if completed:
		return false
	if not GameTypes.is_valid_letter(raw_char):
		return false

	var norm_ch := GameTypes.normalize_char(raw_char)

	if mode == Mode.NORMAL and selected_index == -1:
		for i in normalized_targets.size():
			var target := normalized_targets[i]
			if not target.is_empty() and target[0] == norm_ch:
				selected_index = i
				any_input = true
				char_results.append(true)
				cursor = 1
				if cursor >= target.length():
					completed = true
				return true
		# Does not match any of the 3 initials: ignore
		return false

	if selected_index < 0 or selected_index >= normalized_targets.size():
		return false

	var target := normalized_targets[selected_index]
	if cursor >= target.length():
		return false

	any_input = true
	var is_correct := (norm_ch == target[cursor])

	if mode == Mode.POWER_CLASH and not is_correct:
		# Power Clash resets progress on any mistake
		cursor = 0
		char_results.clear()
		error_count += 1
		return true

	char_results.append(is_correct)
	if not is_correct:
		error_count += 1
	cursor += 1
	if cursor >= target.length():
		completed = true
	return true


func is_perfect() -> bool:
	if not completed:
		return false
	for ok in char_results:
		if not ok:
			return false
	return true


func get_total_special_errors() -> int:
	if selected_index < 0 or selected_index >= normalized_targets.size():
		return 999
	var remaining := maxi(0, normalized_targets[selected_index].length() - cursor)
	return error_count + remaining


func get_selected_attack_type() -> GameTypes.AttackType:
	match selected_index:
		0:
			return GameTypes.AttackType.ROCK
		1:
			return GameTypes.AttackType.PAPER
		2:
			return GameTypes.AttackType.SCISSORS
	return GameTypes.AttackType.ROCK


func render_bbcode(option_idx: int) -> String:
	if option_idx < 0 or option_idx >= options.size():
		return ""
	var display_text := options[option_idx]
	var letter_idx := 0
	var out := ""
	var show_progress := (selected_index == option_idx)

	for i in display_text.length():
		var ch := display_text[i]
		if ch == " ":
			out += " "
			continue
		if show_progress and letter_idx < char_results.size():
			if char_results[letter_idx]:
				out += "[color=#4ade80]%s[/color]" % ch
			else:
				out += "[color=#f87171]%s[/color]" % ch
		else:
			out += ch
		letter_idx += 1

	return out


func export_state() -> Dictionary:
	return {
		"selected_index": selected_index,
		"cursor": cursor,
		"char_results": char_results.duplicate(),
		"error_count": error_count,
		"completed": completed,
		"any_input": any_input
	}


func import_state(data: Dictionary) -> void:
	selected_index = int(data.get("selected_index", -1))
	cursor = int(data.get("cursor", 0))
	char_results.clear()
	for r in data.get("char_results", []):
		char_results.append(bool(r))
	error_count = int(data.get("error_count", 0))
	completed = bool(data.get("completed", false))
	any_input = bool(data.get("any_input", false))

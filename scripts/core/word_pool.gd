class_name WordPool
extends RefCounted

var yin_normal: Array[String] = []
var yin_special: Array[String] = []
var yang_normal: Array[String] = []
var yang_special: Array[String] = []
var clash_words: Array[String] = []


func load_from_file(path: String = "res://words_pool.json") -> bool:
	if not FileAccess.file_exists(path):
		push_error("WordPool: file not found at %s" % path)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("WordPool: failed to open %s" % path)
		return false

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("WordPool: invalid JSON root in %s" % path)
		return false

	yin_normal.clear()
	yin_special.clear()
	yang_normal.clear()
	yang_special.clear()
	clash_words.clear()

	var yin_dict: Dictionary = parsed.get("yin", {})
	for w in yin_dict.get("normal", []):
		yin_normal.append(str(w))
	for s in yin_dict.get("special", []):
		yin_special.append(str(s))

	var yang_dict: Dictionary = parsed.get("yang", {})
	for w in yang_dict.get("normal", []):
		yang_normal.append(str(w))
	for s in yang_dict.get("special", []):
		yang_special.append(str(s))

	for c in parsed.get("clash", []):
		clash_words.append(str(c))

	return true


## Picks 3 words (index 0=Rock, 1=Paper, 2=Scissors) with unique normalized initials.
## If a character has < 3 lives, 80% chance to use only that character's pool.
func pick_round_words(yin_lives: int, yang_lives: int) -> Array[String]:
	var pool: Array[String] = []
	var combined: Array[String] = []
	combined.append_array(yin_normal)
	combined.append_array(yang_normal)

	if yin_lives < 3 and randf() < 0.8:
		pool.append_array(yin_normal)
	elif yang_lives < 3 and randf() < 0.8:
		pool.append_array(yang_normal)
	else:
		pool.append_array(combined)

	var picked := _pick_three_unique_initials(pool)
	if picked.size() < 3:
		# Fallback to combined pool if a single character pool lacks 3 unique initials
		picked = _pick_three_unique_initials(combined)
	return picked


func _pick_three_unique_initials(source_pool: Array[String]) -> Array[String]:
	var shuffled := source_pool.duplicate()
	shuffled.shuffle()

	var chosen: Array[String] = []
	var used_initials: Dictionary = {}

	for word in shuffled:
		var norm := GameTypes.normalize_text(word, true)
		if norm.is_empty():
			continue
		var initial := norm[0]
		if not used_initials.has(initial):
			used_initials[initial] = true
			chosen.append(word)
			if chosen.size() == 3:
				break
	return chosen


func pick_clash_word() -> String:
	if clash_words.is_empty():
		return "equilibrio"
	return clash_words[randi() % clash_words.size()]


func pick_special_phrase(character: GameTypes.Character) -> String:
	var list := yin_special if character == GameTypes.Character.YIN else yang_special
	if list.is_empty():
		return "el silencio habla"
	return list[randi() % list.size()]

class_name GameTypes
extends RefCounted

enum Character { YIN, YANG }
enum AttackType { ROCK, PAPER, SCISSORS }
enum GameMode { VS_CPU, ONLINE_PVP }

enum RoundPhase {
	NONE,
	INTRO,
	NORMAL_TYPING,
	ROUND_ANIMATION,
	POWER_CLASH,
	SPECIAL_ATTACK,
	SET_END,
	MATCH_END
}

const STARTING_LIVES := 5
const MIN_LIVES := 0
const MAX_LIVES := 10
const SETS_TO_WIN := 2

const INTRO_DURATION := 2.0
const NORMAL_DURATION := 4.0
const ANIMATION_DURATION := 2.0
const POWER_CLASH_DURATION := 6.0
const SPECIAL_DURATION := 10.0
const SET_END_DURATION := 2.5

const SPECIAL_CHARGE_MAX := 4
const AFK_ROUNDS_FOR_DRAW := 3

const ACCENT_MAP := {
	"á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u", "ü": "u",
	"Á": "a", "É": "e", "Í": "i", "Ó": "o", "Ú": "u", "Ü": "u",
	"Ñ": "ñ"
}


static func normalize_char(ch: String) -> String:
	if ACCENT_MAP.has(ch):
		return ACCENT_MAP[ch]
	return ch.to_lower()


static func normalize_text(text: String, strip_spaces: bool = true) -> String:
	var result := ""
	for i in text.length():
		var ch := text[i]
		if strip_spaces and ch == " ":
			continue
		result += normalize_char(ch)
	return result


static func is_valid_letter(ch: String) -> bool:
	if ch.length() != 1:
		return false
	var lower := normalize_char(ch)
	var code := lower.unicode_at(0)
	# a-z (97-122) or ñ (241)
	return (code >= 97 and code <= 122) or code == 241


## Returns 1 if attack_a beats attack_b, -1 if attack_b beats attack_a, 0 on tie.
static func rps_compare(attack_a: AttackType, attack_b: AttackType) -> int:
	if attack_a == attack_b:
		return 0
	match attack_a:
		AttackType.ROCK:
			return 1 if attack_b == AttackType.SCISSORS else -1
		AttackType.PAPER:
			return 1 if attack_b == AttackType.ROCK else -1
		AttackType.SCISSORS:
			return 1 if attack_b == AttackType.PAPER else -1
	return 0


static func character_name(c: Character) -> String:
	return "Yin" if c == Character.YIN else "Yang"


static func attack_name(a: AttackType) -> String:
	match a:
		AttackType.ROCK:
			return "Piedra"
		AttackType.PAPER:
			return "Papel"
		AttackType.SCISSORS:
			return "Tijeras"
	return ""

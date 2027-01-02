class_name MoveHistory
extends RefCounted
## The player's moves in one room, the turns they fall into and the
## abilities they triggered. Answers which patterns are complete
## (DESIGN.md section 6.1).

## Successful player moves, each the grid offset (y down) the player moved
## by; (0, 0) for standing still. Never altered by anything else.
var moves: Array[Vector2i] = []
## Completed turns.
var turn_count := 0
## Steps of the current turn that are over.
var turn_step := 0
var _rules: GameRules
var _step_is_running := false
var _step_ends_turn := false
## Index of the current turn's first move.
var _turn_start := 0
## AbilityDef -> index of the last move of its last trigger.
var _last_trigger: Dictionary = {}


func _init(rules: GameRules) -> void:
	_rules = rules


## The moves of the current turn so far (a running step's move included).
func turn_moves() -> Array[Vector2i]:
	return moves.slice(_turn_start)


## Steps the player takes before the world reacts once.
func turn_length() -> int:
	return maxi(1, _rules.player_moves_per_turn)


## Steps taken in the current turn, a running one included.
func steps_used() -> int:
	return turn_step + int(_step_is_running)


## Whether a turn ends with the last of the next `steps` steps.
func ends_turn(steps: int) -> bool:
	return (steps_used() + steps) % turn_length() == 0


## Starts a step and returns whether the turn ends with it. Every step that
## began must be finished.
func begin_step() -> bool:
	_step_ends_turn = turn_step + 1 >= turn_length()
	_step_is_running = true
	return _step_ends_turn


func finish_step() -> void:
	_step_is_running = false
	turn_step += 1
	if _step_ends_turn:
		turn_count += 1
		turn_step = 0
		_turn_start = moves.size()


## Matches completed by the last move; they count as triggered.
func trigger(abilities: Array[AbilityDef]) -> Array[PatternMatcher.Match]:
	var matches := _matches(moves, _turn_start, abilities)
	for m in matches:
		_last_trigger[m.ability] = moves.size() - 1
	return matches


## Matches a move by `offset` that takes `steps` steps would complete.
func preview(offset: Vector2i, steps: int, abilities: Array[AbilityDef]) -> Array[PatternMatcher.Match]:
	if _rules.abilities_only_at_turn_end and not ends_turn(steps):
		return []
	# A move that spills over into a later turn (slow terrain) starts that turn.
	var turn_start := _turn_start if steps_used() + steps <= turn_length() else moves.size()
	return _matches(moves + ([offset] as Array[Vector2i]), turn_start, abilities)


## How many moves of `ability`'s pattern the player has walked so far (see
## PatternMatcher.progress). For display only. `ability` must be the entry
## from the player's loadout, not its original in data/.
func progress(ability: AbilityDef) -> int:
	var turn_is_over := _step_is_running and _step_ends_turn
	var turn_start := moves.size() if turn_is_over else _turn_start
	var step := 0 if turn_is_over else steps_used()
	return PatternMatcher.progress(moves, ability, _last_trigger.get(ability, -1), turn_start, step, _pattern_window())


func _matches(made: Array[Vector2i], turn_start: int, abilities: Array[AbilityDef]) -> Array[PatternMatcher.Match]:
	return PatternMatcher.find_matches(made, abilities, _last_trigger, turn_start, _pattern_window())


func _pattern_window() -> int:
	return turn_length() if _rules.abilities_only_at_turn_end else 0

class_name LeadInCondition
extends AbilityCondition
## Looks at the moves just before and inside the pattern:
## - `needs_different_move_before`: the move right before the pattern exists
##   and differs from the pattern's first move: any other move counts, the
##   opposite step, a diagonal step, a knight jump and standing still
##   included.
## - `inside_one_turn`: every move of the pattern belongs to the current turn.


@export var needs_different_move_before := true
@export var inside_one_turn := true


func kind() -> StringName:
	return &"lead_in"


func is_met(_state: GameState, check: ConditionCheck) -> bool:
	if inside_one_turn and check.start_index < check.turn_start:
		return false
	if needs_different_move_before:
		var before := check.start_index - 1
		if before < 0:
			return false
		# Moves are compared as offsets, so every kind of move works alike;
		# "the first move of the pattern" is the history entry at start_index.
		if check.history[before] == check.history[check.start_index]:
			return false
	return true


func describe() -> String:
	var parts: PackedStringArray = []
	if needs_different_move_before:
		parts.append("a different move first")
	if inside_one_turn:
		parts.append("pattern inside one turn")
	return ", ".join(parts) if not parts.is_empty() else "no lead-in rule"

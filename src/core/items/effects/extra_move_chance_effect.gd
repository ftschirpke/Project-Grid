class_name ExtraMoveChanceEffect
extends ItemEffect
## At the start of every turn, a chance of more moves in that turn.

@export_range(0.0, 1.0, 0.01) var chance := 0.1
@export_range(1, 9) var moves := 1


func on_turn_start(state: GameState, item: ItemDef) -> void:
	if state.rng.randf() < chance:
		state.turn_moves += moves
		state.item_note(item, "%d extra step%s this turn" % [moves, "" if moves == 1 else "s"])


func describe() -> String:
	return "%d%% chance every turn to start with %d extra step%s" % [roundi(chance * 100), moves, "" if moves == 1 else "s"]

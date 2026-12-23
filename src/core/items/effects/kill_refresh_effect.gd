class_name KillRefreshEffect
extends ItemEffect
## The first kill of a turn refreshes the player's moves: as many moves left
## as the turn started with (GameState.turn_max_moves). Every further kill
## in the same turn adds `later_moves`. It stays the same turn: the enemies
## act once, after the last move. A kill in the enemy phase (a parry, a
## hazard) follows the same rule, but its moves are added to the next turn.

@export_range(0, 9) var later_moves := 1


func on_enemy_killed(state: GameState, item: ItemDef, _enemy: Unit) -> void:
	if state.status != GameState.Status.PLAYING:
		return
	var key := "kill_refresh:%s" % item.id
	var count: int = state.turn_memory.get(key, 0)
	state.turn_memory[key] = count + 1
	if state.enemy_phase_started:
		var extra := state.turn_max_moves if count == 0 else later_moves
		state.extra_moves_next_turn += extra
		state.item_note(item, "+%d move%s next turn" % [extra, "" if extra == 1 else "s"])
	elif count == 0:
		state.refresh_moves()
		state.item_note(item, "moves refreshed")
	elif later_moves > 0:
		state.turn_moves += later_moves
		state.item_note(item, "+%d move" % later_moves)


func describe() -> String:
	return "a kill refreshes your moves; every further kill in the same turn gives +%d move" % later_moves

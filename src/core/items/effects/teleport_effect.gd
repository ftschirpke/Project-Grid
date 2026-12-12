class_name TeleportEffect
extends ItemEffect
## Moves the player to a random free tile (GameState.random_free_tile). The
## move history stays as it is, so it neither completes nor breaks a pattern.


func can_use(state: GameState) -> bool:
	return state.random_free_tile() != GameState.NO_TILE


func on_use(state: GameState) -> void:
	var from := state.player.pos
	var to := state.random_free_tile()
	if to == GameState.NO_TILE:
		return
	state.player.pos = to
	state.player.prev_pos = to
	state.trail.append(to)
	state.emit_event(&"teleported", {"from": from, "to": to})


func describe() -> String:
	return "teleports you to a random free tile"

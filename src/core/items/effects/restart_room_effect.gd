class_name RestartRoomEffect
extends ItemEffect
## Puts the room back to how it was when the player entered it: enemies,
## tiles, health and the whole inventory, except the item used for it.
## Carried out by Game (see Game.use_item), as GameState cannot rebuild
## itself.


func on_use(state: GameState) -> void:
	state.restart_requested = true


func describe() -> String:
	return "restarts the room as you entered it, items included"

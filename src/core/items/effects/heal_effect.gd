class_name HealEffect
extends ItemEffect
## Restores health when the item is used. Not usable at full health.

@export_range(1, 99) var amount := 2


func can_use(state: GameState) -> bool:
	return state.player.hp < state.player.max_hp


func on_use(state: GameState) -> void:
	state.heal_player(amount)


func describe() -> String:
	return "restores %d health" % amount

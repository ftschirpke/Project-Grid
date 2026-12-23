class_name LastStandEffect
extends ItemEffect
## Hard to finish off. In a turn in which the player had more than 1 health,
## nothing takes them below 1. While at 1 health the first hit of each turn
## is ignored, and the player's own damage is multiplied by `damage_factor`.
## Works on the hit itself, before the shield: an ignored hit costs no shield.

@export_range(1, 9) var damage_factor := 2


func on_player_strikes(state: GameState, item: ItemDef, hit: Hit) -> void:
	if state.player.hp == 1:
		hit.multiply(damage_factor, item)


func on_player_hurt(state: GameState, item: ItemDef, hit: Hit) -> void:
	var hp := state.player.hp
	var safe_key := "last_stand_safe:%s" % item.id
	var ignored_key := "last_stand_ignored:%s" % item.id
	if hp > 1:
		state.turn_memory[safe_key] = true
	elif not state.turn_memory.has(ignored_key):
		state.turn_memory[ignored_key] = true
		hit.cancelled = true
		state.item_note(item, "hit ignored")
		return
	if state.turn_memory.has(safe_key) and hit.total() >= hp:
		hit.limit = hp - 1
		state.item_note(item, "you can't fall this turn")


func describe() -> String:
	return "you can't drop from above 1 health to 0 within one turn. At 1 health you deal x%d damage and the first hit each turn is ignored" % damage_factor

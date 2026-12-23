class_name WalkHealEffect
extends ItemEffect
## Heals after every `steps` moves the player makes (standing still does not
## count). The count runs on from room to room (RunState.counters). A heal at
## full health is lost.

@export_range(1, 999) var steps := 40
@export_range(1, 99) var amount := 1


func on_player_moved(state: GameState, item: ItemDef, _from: Vector2i, _to: Vector2i) -> void:
	var walked := state.run.counter(item.id) + 1
	if walked < steps:
		state.run.counters[item.id] = walked
		return
	state.run.counters[item.id] = 0
	if state.heal_player(amount) > 0:
		state.item_note(item, "you heal %d" % amount)
	else:
		state.item_note(item, "already at full health")


func status_text(state: GameState, item: ItemDef) -> String:
	return "%d/%d" % [state.run.counter(item.id), steps]


func describe() -> String:
	return "every %d steps you heal %d (standing still does not count)" % [steps, amount]

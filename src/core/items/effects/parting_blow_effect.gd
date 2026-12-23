class_name PartingBlowEffect
extends ItemEffect
## The first enemy each turn that walks away from the player, from one of the
## 8 tiles around them to a tile outside, takes melee damage.

@export_range(1, 99) var amount := 2


func on_enemy_moved(state: GameState, item: ItemDef, enemy: Unit, from: Vector2i, to: Vector2i) -> void:
	var center := state.player.pos
	if not Grid.within(center, from, 1, Grid.Metric.CHEBYSHEV) or Grid.within(center, to, 1, Grid.Metric.CHEBYSHEV):
		return
	var key := "parting_blow:%s" % item.id
	if state.turn_memory.has(key):
		return
	state.turn_memory[key] = true
	state.item_note(item, "you strike the %s as it leaves" % enemy.display_name())
	var hit := Hit.new(enemy, amount, state.player)
	hit.melee = true
	state.deal(hit)


func describe() -> String:
	return "the first enemy each turn to walk away from beside you takes %d damage (melee)" % amount

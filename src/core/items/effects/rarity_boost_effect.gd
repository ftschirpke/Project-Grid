class_name RarityBoostEffect
extends ItemEffect
## Every roll of the next `uses` reward offers (items and weapons) lands
## `tiers` rarity tiers higher than it would have (RarityPool.roll). The item
## stays in the inventory with a counter of the uses left (RunState.counters),
## which drops to 0 once it is used up.

@export_range(1, 9) var tiers := 1
@export_range(1, 9) var uses := 1


func uses_left(state: GameState, item: ItemDef) -> int:
	return uses - state.run.counter(item.id)


func reward_tier_boost(state: GameState, item: ItemDef) -> int:
	return tiers if uses_left(state, item) > 0 else 0


func on_reward_offered(state: GameState, item: ItemDef) -> void:
	if uses_left(state, item) <= 0:
		return
	state.run.counters[item.id] = state.run.counter(item.id) + 1
	state.item_note(item, "this offer rolled a rarity higher (%d left)" % uses_left(state, item))


func status_text(state: GameState, item: ItemDef) -> String:
	return str(uses_left(state, item))


func describe() -> String:
	return "the next reward offer rolls %d rarit%s higher, up to Legendary" % [tiers, "y" if tiers == 1 else "ies"]

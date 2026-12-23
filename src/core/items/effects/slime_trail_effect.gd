class_name SlimeTrailEffect
extends ItemEffect
## Every tile the player steps off becomes trail (GameState.slime_trail). A
## tile left in turn N lasts through the enemy phases of turn N and of the
## `turns` turns after it. An enemy that walks from one trail tile onto
## another is stunned. A tile can stun again and again while it lasts.

@export_range(0, 9) var turns := 2
## Actions the enemy skips.
@export_range(1, 9) var stun := 1


func on_player_moved(state: GameState, _item: ItemDef, from: Vector2i, _to: Vector2i) -> void:
	state.slime_trail[from] = state.turn_count + turns


func on_enemy_moved(state: GameState, item: ItemDef, enemy: Unit, from: Vector2i, to: Vector2i) -> void:
	if not state.slime_trail.has(from) or not state.slime_trail.has(to):
		return
	state.stun_unit(enemy, stun)
	if state.is_visible(to):
		state.item_note(item, "%s slips and is stunned" % enemy.display_name())


func on_turn_end(state: GameState, _item: ItemDef) -> void:
	for pos: Vector2i in state.slime_trail.keys():
		if state.slime_trail[pos] <= state.turn_count:
			state.slime_trail.erase(pos)


func describe() -> String:
	return "you leave a trail for %d turns; an enemy walking along it is stunned for %d turn" % [turns, stun]

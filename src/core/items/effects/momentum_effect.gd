class_name MomentumEffect
extends ItemEffect
## Melee hits deal more damage while the whole turn so far went in one
## direction: `per_move` for every move of the turn beyond the first. Only
## moves to a neighbouring tile build momentum, diagonal ones included;
## standing still and jumps never do.

@export_range(1, 99) var per_move := 1


func on_player_strikes(state: GameState, item: ItemDef, hit: Hit) -> void:
	var amount := bonus(state)
	if hit.melee and amount > 0:
		hit.add(amount, item)


func bonus(state: GameState) -> int:
	var made := state.moves_this_turn()
	if made.is_empty() or maxi(absi(made[0].x), absi(made[0].y)) != 1:
		return 0
	for offset in made:
		if offset != made[0]:
			return 0
	return per_move * (made.size() - 1)


func describe() -> String:
	return "while the whole turn goes in one direction, melee hits deal +%d damage per move after the first" % per_move

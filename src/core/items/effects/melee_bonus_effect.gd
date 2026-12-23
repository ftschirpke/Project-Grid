class_name MeleeBonusEffect
extends ItemEffect
## Every melee hit deals more damage, on each enemy it hits.

@export_range(1, 99) var amount := 1


func on_player_strikes(_state: GameState, item: ItemDef, hit: Hit) -> void:
	if hit.melee:
		hit.add(amount, item)


func describe() -> String:
	return "+%d damage on melee hits" % amount

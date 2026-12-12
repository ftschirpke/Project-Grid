class_name MaxHealthEffect
extends ItemEffect
## More maximum health. The new points arrive filled.

@export_range(1, 99) var amount := 1


func on_gain(state: GameState) -> void:
	state.player.max_hp += amount
	state.player.hp += amount


func describe() -> String:
	return "+%d max health" % amount

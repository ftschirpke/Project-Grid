class_name AreaStunEffect
extends ItemEffect
## Stuns every enemy around the player when the item is used.

## Number of actions each enemy skips.
@export_range(1, 9) var turns := 2
## Tiles around the player, diagonals included.
@export_range(1, 9) var radius := 2
@export var color := Color(1.0, 0.9, 0.2)


func on_use(state: GameState) -> void:
	var center := state.player.pos
	state.emit_event(&"area_hit", {"tiles": state.tiles_around(center, radius), "color": color})
	for e in state.enemies_around(center, radius):
		state.stun_unit(e, turns)


func describe() -> String:
	return "stuns every enemy within %d tiles for %d turns" % [radius, turns]

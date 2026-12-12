class_name AreaDamageEffect
extends ItemEffect
## Damages every enemy around the player when the item is used.

@export_range(1, 99) var amount := 1
## Tiles around the player, diagonals included.
@export_range(1, 9) var radius := 1
@export var color := Color(1.0, 0.55, 0.1)


func on_use(state: GameState) -> void:
	var center := state.player.pos
	state.emit_event(&"area_hit", {"tiles": state.tiles_around(center, radius), "color": color})
	for e in state.enemies_around(center, radius):
		state.damage_unit(e, amount, state.player)


func describe() -> String:
	var area := "next to you" if radius == 1 else "within %d tiles" % radius
	return "%d damage to every enemy %s" % [amount, area]

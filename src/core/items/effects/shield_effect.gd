class_name ShieldEffect
extends ItemEffect
## Shield points. Each one blocks one point of damage before health. Shield
## cannot be recovered: once used up it is gone, and what is left carries
## over to the next room. `every_room` gives the points at the start of every
## room (they add up); otherwise once, when the item is gained.

@export_range(1, 99) var amount := 1
@export var every_room := false


func on_gain(state: GameState) -> void:
	if not every_room:
		state.player.shield += amount


func on_room_start(state: GameState) -> void:
	if every_room:
		state.player.shield += amount


func describe() -> String:
	if every_room:
		return "+%d shield at the start of every room" % amount
	return "+%d shield" % amount

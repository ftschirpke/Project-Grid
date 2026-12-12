class_name ShieldEffect
extends ItemEffect
## Shield points at the start of every room. Each one blocks one point of
## damage; they do not carry over to the next room.

@export_range(1, 99) var amount := 1


func on_gain(state: GameState) -> void:
	state.player.shield += amount


func on_room_start(state: GameState) -> void:
	state.player.shield += amount


func describe() -> String:
	return "%d shield in every room" % amount

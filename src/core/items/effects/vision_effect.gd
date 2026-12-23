class_name VisionEffect
extends ItemEffect
## A larger vision radius. Walls still block sight as before.

@export_range(1, 99) var amount := 6


func on_gain(state: GameState) -> void:
	state.vision_radius += amount
	state.update_vision()


func on_room_start(state: GameState) -> void:
	state.vision_radius += amount


func describe() -> String:
	return "+%d vision range" % amount

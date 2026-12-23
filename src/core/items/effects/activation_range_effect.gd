class_name ActivationRangeEffect
extends ItemEffect
## Changes the range at which idle enemies notice the player (negative:
## they notice later). Never below 0. Enemies the player damages wake up
## anyway (rule `damage_activates_enemies`).

@export_range(-99, 99) var amount := -2


func on_gain(state: GameState) -> void:
	state.activation_range_bonus += amount


func on_room_start(state: GameState) -> void:
	state.activation_range_bonus += amount


func describe() -> String:
	if amount < 0:
		return "enemies notice you %d tiles later" % -amount
	return "enemies notice you %d tiles earlier" % amount

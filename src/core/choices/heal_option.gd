class_name HealOption
extends ChoiceOption
## Restores health, up to the maximum.

@export_range(1, 99) var amount := 2


func get_label(_state: GameState) -> String:
	return label if label != "" else "Heal %d" % amount


func get_description(_state: GameState) -> String:
	return description if description != "" else "Restore up to %d health." % amount


func is_available(state: GameState) -> bool:
	return state.player.hp < state.player.max_hp


func apply(state: GameState) -> void:
	state.player.hp = mini(state.player.max_hp, state.player.hp + amount)


func get_kind() -> StringName:
	return &"heal"


func get_color(_state: GameState) -> Color:
	return Color(0.95, 0.3, 0.4)

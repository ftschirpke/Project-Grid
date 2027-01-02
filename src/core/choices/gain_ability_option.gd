class_name GainAbilityOption
extends ChoiceOption
## The player's weapon gains an ability (Loadout.learn).

@export var ability: AbilityDef


func get_label(_state: GameState) -> String:
	return label if label != "" else "New ability: %s" % ability.display_name


func get_description(_state: GameState) -> String:
	if description != "":
		return description
	return "%s  (%s)" % [ability.describe(), ability.sequence_text()]


func is_available(state: GameState) -> bool:
	return state.loadout.can_learn(ability) and state.is_in_pool(ability)


func apply(state: GameState) -> void:
	state.loadout.learn(ability)


func get_kind() -> StringName:
	return &"ability"


func get_color(_state: GameState) -> Color:
	return ability.color

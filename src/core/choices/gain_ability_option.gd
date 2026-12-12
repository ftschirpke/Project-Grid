class_name GainAbilityOption
extends ChoiceOption
## Adds a new ability to the end of the player's ability list.

@export var ability: AbilityDef


func get_label(_state: GameState) -> String:
	return label if label != "" else "New ability: %s" % ability.display_name


func get_description(_state: GameState) -> String:
	if description != "":
		return description
	return "%s  (%s)" % [ability.describe(), ability.sequence_text()]


func is_available(state: GameState) -> bool:
	return ability != null and state.find_ability(ability.id) == null and state.is_in_pool(ability)


func apply(state: GameState) -> void:
	state.abilities.append(ability.instantiate())

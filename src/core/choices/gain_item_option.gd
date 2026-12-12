class_name GainItemOption
extends ChoiceOption
## Puts an item into the player's inventory.

@export var item: ItemDef


func get_label(_state: GameState) -> String:
	if label != "":
		return label
	return "%s (%s)" % [item.display_name, String(item.rarity).capitalize()]


func get_description(_state: GameState) -> String:
	return description if description != "" else item.describe()


func is_available(_state: GameState) -> bool:
	return item != null


func apply(state: GameState) -> void:
	state.gain_item(item)

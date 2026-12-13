class_name GainItemOption
extends ChoiceOption
## Puts an item into the player's inventory.

@export var item: ItemDef


func get_label(_state: GameState) -> String:
	if label != "":
		return label
	# The rarity shows on the card.
	return item.display_name


func get_description(_state: GameState) -> String:
	return description if description != "" else item.describe()


func is_available(_state: GameState) -> bool:
	return item != null


func apply(state: GameState) -> void:
	state.gain_item(item)


func get_kind() -> StringName:
	return ItemDef.kind_id(item.kind)


func get_rarity() -> StringName:
	return item.rarity


func get_color(_state: GameState) -> Color:
	return item.color

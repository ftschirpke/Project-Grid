class_name ChoiceOption
extends Resource
## Base class for one option of a pickup choice. A new kind of reward is one
## new script extending this.

@export var label := ""
@export var description := ""


func get_label(_state: GameState) -> String:
	return label


func get_description(_state: GameState) -> String:
	return description


## How the choice view shows the option: what kind of reward it is
## (&"item_passive", &"item_active", &"item_consumable", &"weapon",
## &"ability", &"upgrade", &"heal" or &"other").
func get_kind() -> StringName:
	return &"other"


## Id of the option's Rarity (data/rarities), or &"" if it has none.
func get_rarity() -> StringName:
	return &""


func get_color(_state: GameState) -> Color:
	return Color(0.7, 0.7, 0.72)


## Options that make no sense right now are not offered.
func is_available(_state: GameState) -> bool:
	return true


func apply(_state: GameState) -> void:
	pass

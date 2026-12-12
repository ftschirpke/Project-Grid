class_name ItemDef
extends Resource
## An item is data: a name, a rarity and a list of composable effects. New
## items are new .tres files in data/items. The player keeps items for the
## whole run (RunState.items).

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
## Id of a Rarity in data/rarities, as for weapons.
@export var rarity: StringName = &"common"
@export var color := Color(0.6, 0.6, 0.65)
@export var effects: Array[ItemEffect] = []


## The description, or the effects' own texts if there is none.
func describe() -> String:
	if description != "":
		return description
	var parts: PackedStringArray = []
	for effect in effects:
		if effect != null and effect.describe() != "":
			parts.append(effect.describe())
	return ", ".join(parts)

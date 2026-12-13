class_name WeaponDef
extends Resource

@export var id: StringName
@export var display_name := ""
@export var rarity: StringName = &"common"
## Order matters: abilities triggered by the same move resolve in this order.
@export var abilities: Array[AbilityDef] = []


func is_walkable_with(move_offsets: Array[Vector2i]) -> bool:
	return abilities.all(func(ability: AbilityDef) -> bool: return ability.is_walkable_with(move_offsets))


## Colour to show the weapon by: that of its first ability.
func color() -> Color:
	return abilities[0].color if not abilities.is_empty() and abilities[0] != null else Color(0.6, 0.6, 0.65)


func describe() -> String:
	var names: PackedStringArray = []
	for ability in abilities:
		names.append(ability.display_name)
	return ", ".join(names)

class_name WeaponDef
extends Resource

@export var id: StringName
@export var display_name := ""
@export var rarity: StringName = &"common"
## Order matters only between equal priorities (AbilityDef.priority): then
## abilities triggered by the same move resolve in this order.
@export var abilities: Array[AbilityDef] = []
## Ammo that comes with the weapon and is shared by all its abilities, e.g.
## the 5 knives of the Fan of Knives; 0 for none. Effects and conditions that
## use ammo name the weapon by its `id`. The pool is full at the start of
## every room and leaves with the weapon.
@export_range(0, 99) var ammo := 0
## What one unit of ammo is called, for the panel and the log ("Knives").
@export var ammo_name := ""


func is_walkable_with(move_offsets: Array[Vector2i]) -> bool:
	return abilities.all(func(ability: AbilityDef) -> bool: return ability.is_walkable_with(move_offsets))


func describe() -> String:
	var names: PackedStringArray = []
	for ability in abilities:
		names.append(ability.display_name)
	return ", ".join(names)

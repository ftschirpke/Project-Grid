class_name EquipWeaponOption
extends ChoiceOption

@export var weapon: WeaponDef


func get_label(_state: GameState) -> String:
	return label if label != "" else "Weapon: %s" % weapon.display_name


func get_description(_state: GameState) -> String:
	return description if description != "" else weapon.describe()


func is_available(state: GameState) -> bool:
	return weapon != null and not state.weapons.has(weapon) and state.is_in_pool(weapon)


func apply(state: GameState) -> void:
	state.equip(weapon)

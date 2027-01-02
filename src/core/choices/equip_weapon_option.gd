class_name EquipWeaponOption
extends ChoiceOption

@export var weapon: WeaponDef


func get_label(_state: GameState) -> String:
	# The card says it is a weapon.
	return label if label != "" else weapon.display_name


func get_description(_state: GameState) -> String:
	return description if description != "" else weapon.describe()


func is_available(state: GameState) -> bool:
	return weapon != null and not state.loadout.weapons.has(weapon) and state.is_in_pool(weapon)


func apply(state: GameState) -> void:
	state.equip(weapon)


func get_kind() -> StringName:
	return &"weapon"


func get_rarity() -> StringName:
	return weapon.rarity


func get_color(_state: GameState) -> Color:
	return weapon.color()

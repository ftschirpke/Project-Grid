class_name AmmoCondition
extends AbilityCondition
## Needs at least `minimum` ammo of a weapon's pool in the player's hand.

## Id of the weapon whose ammo is checked (WeaponDef.ammo).
@export var weapon: StringName = &"fan_of_knives"
@export_range(1, 99) var minimum := 1


func kind() -> StringName:
	return &"ammo"


func ammo_pool() -> StringName:
	return weapon


func is_met(_state: GameState, check: ConditionCheck) -> bool:
	return int(check.ammo.get(weapon, 0)) >= minimum


func describe() -> String:
	return "needs a knife" if weapon == &"fan_of_knives" and minimum == 1 else "needs %d %s ammo" % [minimum, weapon]

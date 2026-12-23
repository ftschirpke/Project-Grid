class_name KnifeStabEffect
extends AbilityEffect
## Damages each enemy in the area for `base_damage` plus `damage_per_stuck`
## for every knife already in it, then leaves one knife from the player's
## hand stuck in it.

## Id of the weapon whose ammo the knives are (WeaponDef.ammo).
@export var weapon: StringName = &"fan_of_knives"
@export var base_damage := 1
@export var damage_per_stuck := 1


func ammo_pool() -> StringName:
	return weapon


func kind() -> StringName:
	return &"knife_stab"


func ammo_use(weapon_id: StringName) -> int:
	return 1 if weapon_id == weapon else 0


func apply(state: GameState, source: Unit, tiles: Array[Vector2i]) -> void:
	for unit in state.targets_on(tiles, source):
		if not unit.is_player:
			strike(state, source, unit, weapon, base_damage, damage_per_stuck)


## One knife hitting `unit`: damage counts the knives already in it, then the
## knife sticks. Shared with KnifeThrowEffect.
static func strike(state: GameState, source: Unit, unit: Unit, weapon_id: StringName, base: int, per_stuck: int) -> void:
	var amount := base + per_stuck * unit.stuck_count(weapon_id)
	state.stick_ammo(unit, weapon_id)
	state.damage_unit(unit, amount, source)


func describe() -> String:
	return "%d damage +%d per stuck knife" % [base_damage, damage_per_stuck]

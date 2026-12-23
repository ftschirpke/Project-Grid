class_name KnifePullEffect
extends AbilityEffect
## Pulls every knife out of each enemy in the area back into the player's
## hand and deals `damage_per_stuck` for each. The knives are back in hand
## before the damage, so an enemy killed this way drops none.

## Id of the weapon whose ammo the knives are (WeaponDef.ammo).
@export var weapon: StringName = &"fan_of_knives"
@export var damage_per_stuck := 3


func ammo_pool() -> StringName:
	return weapon


func kind() -> StringName:
	return &"knife_pull"


func apply(state: GameState, source: Unit, tiles: Array[Vector2i]) -> void:
	for unit in state.targets_on(tiles, source):
		if unit.is_player:
			continue
		var count := state.pull_ammo(unit, weapon)
		state.damage_unit(unit, damage_per_stuck * count, source)


func describe() -> String:
	return "%d damage per stuck knife, pulls" % damage_per_stuck

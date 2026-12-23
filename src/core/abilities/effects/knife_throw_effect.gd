class_name KnifeThrowEffect
extends AbilityEffect
## Throws one knife in a straight line. It flies until the first enemy (any
## enemy, also one hidden in fog), which it hits like a knife stab and sticks
## in; or until a wall, where it drops on the last free tile; or for at most
## `max_range` tiles, where it drops. Next to a wall it never leaves the hand.
## The ability's own area is ignored; it is only the hint in the panel.

## Id of the weapon whose ammo the knife is (WeaponDef.ammo).
@export var weapon: StringName = &"fan_of_knives"
@export var base_damage := 1
@export var damage_per_stuck := 1
@export_range(1, 40) var max_range := 10
## Direction of the throw, written like an area offset (x right, y UP); it
## turns and mirrors with the pattern.
@export var direction := Vector2i(0, 1)


func ammo_pool() -> StringName:
	return weapon


func kind() -> StringName:
	return &"knife_throw"


func ammo_use(weapon_id: StringName) -> int:
	return 1 if weapon_id == weapon else 0


## The tiles the knife passes, ending on the enemy it hits or the tile it
## drops on. Empty if a wall is right in front.
func board_tiles(state: GameState, anchor: Vector2i, rotation: int, mirrored: bool) -> Variant:
	var step := Grid.orient(direction, rotation, mirrored)
	var path: Array[Vector2i] = []
	for distance in range(1, max_range + 1):
		var pos := anchor + step * distance
		if not state.in_bounds(pos) or state.tile_at(pos).blocks_movement:
			break
		path.append(pos)
		if state.enemy_at(pos) != null:
			break
	return path


func apply(state: GameState, source: Unit, tiles: Array[Vector2i]) -> void:
	if tiles.is_empty():
		return
	var end: Vector2i = tiles[-1]
	var enemy := state.enemy_at(end)
	if enemy != null:
		KnifeStabEffect.strike(state, source, enemy, weapon, base_damage, damage_per_stuck)
	else:
		state.throw_ammo_to(end, weapon)


func describe() -> String:
	return "throw: %d dmg +%d per stuck knife" % [base_damage, damage_per_stuck]

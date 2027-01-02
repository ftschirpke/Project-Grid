class_name ChargeAttack
extends BossAttack
## A charge along the player's row or column: the boss marks up to `length`
## tiles in front of it, then runs them on its next action, hitting whoever
## stands in the way (and stopping there). If it runs into a wall or the room
## edge it is stunned for `stun_on_crash` actions and takes
## `stunned_damage_factor` times the damage meanwhile.

@export_range(1, 20) var length := 4
@export_range(0, 9) var stun_on_crash := 2
@export_range(1, 5) var stunned_damage_factor := 2


func in_reach(unit: Unit, state: GameState) -> bool:
	var dir := LineAttack.direction(unit.pos, state.player.pos)
	return dir != Vector2i.ZERO and _path(unit.pos, dir, state).has(state.player.pos)


func tiles(unit: Unit, state: GameState) -> Array[Vector2i]:
	var dir := LineAttack.direction(unit.pos, state.player.pos)
	return _path(unit.pos, dir, state) if dir != Vector2i.ZERO else [] as Array[Vector2i]


func strike(unit: Unit, _state: GameState) -> UnitAction:
	return UnitActions.Charge.new(unit.telegraph.duplicate(), damage_for(unit), stun_on_crash, stunned_damage_factor)


## Up to `length` tiles from `from` in `dir`, stopping before a blocking tile.
func _path(from: Vector2i, dir: Vector2i, state: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var pos := from
	for i in length:
		pos += dir
		if not state.in_bounds(pos) or state.tile_at(pos).blocks_movement:
			break
		out.append(pos)
	return out

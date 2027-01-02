class_name TurretBehavior
extends EnemyBehavior

const READY_TURN := "ready_turn"

@export var max_range := 8
@export_range(1, 99) var fire_interval := 3
@export_range(1, 99) var projectile_speed := 1
@export var projectile_damage := 1


func decide(unit: Unit, state: GameState) -> UnitAction:
	var ready_turn: int = unit.memory.get(READY_TURN, 0)
	var dir := _firing_direction(unit.pos, state.player.pos, state)
	if dir >= 0 and state.history.turn_count >= ready_turn:
		unit.memory[READY_TURN] = state.history.turn_count + fire_interval
		return UnitActions.Shoot.new(dir, projectile_speed, projectile_damage)

	var next := _reposition(unit, state, dir >= 0)
	if next != unit.pos:
		return UnitActions.Move.new(next)
	return null


func firing_range() -> int:
	return max_range


func _reposition(unit: Unit, _state: GameState, _lined_up: bool) -> Vector2i:
	return unit.pos


func _firing_direction(from: Vector2i, to: Vector2i, state: GameState) -> int:
	var delta := to - from
	if (delta.x != 0) == (delta.y != 0):
		return -1
	if absi(delta.x) + absi(delta.y) > max_range:
		return -1
	var step := Vector2i(signi(delta.x), signi(delta.y))
	var pos := from + step
	while pos != to:
		if state.tile_at(pos).blocks_projectiles:
			return -1
		pos += step
	return Grid.VECTORS.find(step)

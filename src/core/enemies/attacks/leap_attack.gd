class_name LeapAttack
extends BossAttack
## The boss jumps at the player: the square of `radius` around the player is
## marked, and on its next action the boss lands in the middle (or on a free
## marked tile), hitting everyone there; then it rests `rest` actions.

@export_range(1, 9) var radius := 1
@export_range(1, 40) var reach := 12
@export_range(0, 9) var rest := 1


func in_reach(unit: Unit, state: GameState) -> bool:
	return Grid.manhattan(unit.pos, state.player.pos) <= reach


func tiles(_unit: Unit, state: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var center := state.player.pos
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var pos := center + Vector2i(dx, dy)
			if state.in_bounds(pos) and not state.tile_at(pos).blocks_movement:
				out.append(pos)
	return out


func strike(unit: Unit, _state: GameState) -> UnitAction:
	return UnitActions.Leap.new(unit.telegraph.duplicate(), damage_for(unit), rest)

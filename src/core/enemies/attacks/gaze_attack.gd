class_name GazeAttack
extends BossAttack
## The boss looks into the quarter of the room the player is in (a 90 degree
## cone along the axis the player is farther off on) and marks every tile it
## can see there; the shadows behind pillars stay free. On its next action
## everyone still in sight takes `damage`. A player who hid in the shadow of
## a tile that breaks (a pillar) cracks that tile instead: each pillar saves
## them only so often. From `opposite_below_health_percent` of its health on
## it also looks the opposite way at the same time.

## unit.memory key: step of the last gaze (PillarCrackAttack follows it).
const GAZED_AT := "gazed_at"

@export_range(0, 100) var opposite_below_health_percent := 50


func _init() -> void:
	interval = 2
	damage = 2
	windup = 2


## The eye sees the whole room: it always looks.
func in_reach(_unit: Unit, _state: GameState) -> bool:
	return true


func tiles(unit: Unit, state: GameState) -> Array[Vector2i]:
	var dir := ShockwaveAttack.axis_toward(unit.pos, state.player.pos)
	if dir == Vector2i.ZERO:
		return [] as Array[Vector2i]
	var dirs: Array[Vector2i] = [dir]
	if unit.hp * 100 <= unit.max_hp * opposite_below_health_percent:
		dirs.append(-dir)
	var out: Array[Vector2i] = []
	for y in state.height:
		for x in state.width:
			var pos := Vector2i(x, y)
			if pos == unit.pos or state.tile_at(pos).blocks_movement:
				continue
			if dirs.any(func(d: Vector2i) -> bool: return in_cone(unit.pos, pos, d)) and state.has_line_of_sight(unit.pos, pos):
				out.append(pos)
	return out


func strike(unit: Unit, _state: GameState) -> UnitAction:
	unit.memory[GAZED_AT] = true
	return UnitActions.Gaze.new(unit.telegraph.duplicate(), damage_for(unit))


## True if `pos` lies in the 90 degree cone from `from` along `dir`.
static func in_cone(from: Vector2i, pos: Vector2i, dir: Vector2i) -> bool:
	var rel := pos - from
	var ahead := rel.x * dir.x + rel.y * dir.y
	var aside := absi(rel.x * dir.y) + absi(rel.y * dir.x)
	return ahead > 0 and aside <= ahead


## The breaking tile (a pillar) between `from` and `to` that blocks the
## sight, or NO_TILE.
static func shelter(state: GameState, from: Vector2i, to: Vector2i) -> Vector2i:
	for points: Array[Vector2i] in [Grid.line(from, to), Grid.line(to, from)]:
		for i in range(1, points.size() - 1):
			var tile := state.tile_at(points[i])
			if tile.blocks_sight:
				if tile.breaks_after_hits > 0:
					return points[i]
				break
	return GameState.NO_TILE

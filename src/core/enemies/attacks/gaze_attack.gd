class_name GazeAttack
extends BossAttack
## The boss looks towards the player and marks every tile it can see in a
## sector of `angle` degrees around that direction (the axis the player is
## farther off on): 90 is the quarter, 180 the half of the room including the
## boss's own row or column, 270 everything but the quarter behind it. The
## shadows behind pillars stay free. When it strikes, everyone still in sight
## takes `damage`. A player who hid in the shadow of a tile that breaks (a
## pillar) cracks that tile instead: each pillar saves them only so often.
## From `wide_below_health_percent` of its health on it uses `wide_angle`.

## unit.memory key: step of the last gaze (PillarCrackAttack follows it).
const GAZED_AT := "gazed_at"

@export_range(90, 270, 90) var angle := 180
@export_range(90, 270, 90) var wide_angle := 270
@export_range(0, 100) var wide_below_health_percent := 50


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
	var sector := wide_angle if unit.hp * 100 <= unit.max_hp * wide_below_health_percent else angle
	var out: Array[Vector2i] = []
	for y in state.height:
		for x in state.width:
			var pos := Vector2i(x, y)
			if pos == unit.pos or state.tile_at(pos).blocks_movement:
				continue
			if in_sector(unit.pos, pos, dir, sector) and state.has_line_of_sight(unit.pos, pos):
				out.append(pos)
	return out


func strike(unit: Unit, _state: GameState) -> UnitAction:
	unit.memory[GAZED_AT] = true
	return UnitActions.Gaze.new(unit.telegraph.duplicate(), damage_for(unit))


## True if `pos` lies in the sector of `degrees` (90, 180 or 270) from
## `from` around `dir`. 180 includes the row or column of `from` itself.
static func in_sector(from: Vector2i, pos: Vector2i, dir: Vector2i, degrees: int) -> bool:
	var rel := pos - from
	var ahead := rel.x * dir.x + rel.y * dir.y
	var aside := absi(rel.x * dir.y) + absi(rel.y * dir.x)
	if degrees <= 90:
		return ahead > 0 and aside <= ahead
	if degrees <= 180:
		return ahead >= 0
	return not (ahead < 0 and aside <= -ahead)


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

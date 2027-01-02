class_name AlignBehavior
extends EnemyBehavior
## For a boss that fights by pushing: between attacks it steps one tile
## towards the best spot nearby. Best is a spot from which its push (`push`
## tiles, reaching `reach` tiles) would slam the player into a wall or pillar
## or throw them over the abyss; next best one in line with the player for
## its line attacks (`line_reach`). It keeps `keep_away` tiles from the player
## and otherwise prefers to be close.

const SLAM_SCORE := 100.0
const FALL_SCORE := 80.0
const LINE_SCORE := 40.0
const TOO_CLOSE_SCORE := -60.0

@export_range(1, 9) var push := 3
@export_range(1, 20) var reach := 3
@export_range(1, 30) var line_reach := 8
@export_range(0, 9) var keep_away := 2


func decide(unit: Unit, state: GameState) -> UnitAction:
	var best := unit.pos
	var best_score := score(unit.pos, unit, state)
	for offset: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var spot := unit.pos + offset
		if not may_step(spot, unit, state, true):
			continue
		var spot_score := score(spot, unit, state)
		if spot_score > best_score:
			best = spot
			best_score = spot_score
	return UnitActions.Move.new(best) if best != unit.pos else null


func search(unit: Unit, state: GameState) -> UnitAction:
	return walk_toward(unit, state, unit.last_seen, true)


## How good `spot` is to stand on, for the boss `unit`.
func score(spot: Vector2i, unit: Unit, state: GameState) -> float:
	var target := state.player.pos
	var distance := Grid.manhattan(spot, target)
	var out := -float(distance)
	if distance < keep_away:
		out += TOO_CLOSE_SCORE
	var dir := ShockwaveAttack.axis_toward(spot, target)
	if dir != Vector2i.ZERO and distance <= reach + 1:
		var preview := state.push_preview(target, dir, push)
		if preview.slams != GameState.NO_TILE:
			out += SLAM_SCORE
		elif preview.falls != GameState.NO_TILE:
			out += FALL_SCORE
	if distance >= 2 and distance <= line_reach and _clear_line(spot, target, unit, state):
		out += LINE_SCORE
	return out


func _clear_line(from: Vector2i, to: Vector2i, unit: Unit, state: GameState) -> bool:
	if from.x != to.x and from.y != to.y:
		return false
	var step := Vector2i(signi(to.x - from.x), signi(to.y - from.y))
	var pos := from + step
	while pos != to:
		if state.tile_at(pos).blocks_movement or (state.unit_at(pos) != null and state.unit_at(pos) != unit):
			return false
		pos += step
	return true

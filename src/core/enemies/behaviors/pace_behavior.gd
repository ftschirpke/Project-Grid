class_name PaceBehavior
extends EnemyBehavior

const HEADING := "pace_heading"
const REST := "pace_rest"
const HALF_TURN := 2

@export_range(1, 99) var reach := 2
@export_range(0, 99) var rest_steps := 1
@export var avoid_hazards := true


func decide(unit: Unit, state: GameState) -> UnitAction:
	if not unit.memory.has(HEADING):
		unit.memory[HEADING] = _first_heading(unit, state)
	var heading: int = unit.memory[HEADING]
	if not _on_line(unit, heading):
		return walk_toward(unit, state, unit.post, avoid_hazards)
	var rest: int = unit.memory.get(REST, 0)
	if rest > 0:
		unit.memory[REST] = rest - 1
		return null
	var next := unit.pos + Grid.vec(heading)
	if Grid.manhattan(next, unit.post) > reach or not may_step(next, unit, state, avoid_hazards):
		unit.memory[HEADING] = Grid.rotate_dir(heading, HALF_TURN)
		unit.memory[REST] = rest_steps
		return null
	return UnitActions.Move.new(next)


func _on_line(unit: Unit, heading: int) -> bool:
	var offset := unit.pos - unit.post
	var along := Grid.vec(heading)
	var across := offset.x if along.x == 0 else offset.y
	return across == 0 and Grid.manhattan(unit.pos, unit.post) <= reach


func _first_heading(unit: Unit, state: GameState) -> int:
	var row := _free_tiles(unit, state, Grid.Dir.RIGHT) + _free_tiles(unit, state, Grid.Dir.LEFT)
	var column := _free_tiles(unit, state, Grid.Dir.DOWN) + _free_tiles(unit, state, Grid.Dir.UP)
	return Grid.Dir.RIGHT if row >= column else Grid.Dir.DOWN


func _free_tiles(unit: Unit, state: GameState, dir: int) -> int:
	var free := 0
	var pos := unit.post + Grid.vec(dir)
	while free < reach and state.in_bounds(pos) and not state.tile_at(pos).blocks_movement and not avoids(pos, state, avoid_hazards):
		free += 1
		pos += Grid.vec(dir)
	return free

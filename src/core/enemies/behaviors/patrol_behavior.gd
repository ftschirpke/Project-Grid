class_name PatrolBehavior
extends EnemyBehavior

const ROUTE := "patrol_route"
const NEXT_STOP := "patrol_next_stop"
const REST := "patrol_rest"

@export_range(2, 9) var stops := 3
@export_range(1, 99) var radius := 3
@export_range(0, 99) var rest_steps := 1
@export var around_exit := false
@export var avoid_hazards := true


func decide(unit: Unit, state: GameState) -> UnitAction:
	if not unit.memory.has(ROUTE):
		unit.memory[ROUTE] = _route(unit, state)
	var route: Array[Vector2i] = unit.memory[ROUTE]
	if route.is_empty():
		return null
	var next_stop: int = unit.memory.get(NEXT_STOP, 0)
	if unit.pos == route[next_stop]:
		next_stop = (next_stop + 1) % route.size()
		unit.memory[NEXT_STOP] = next_stop
		unit.memory[REST] = rest_steps
	var rest: int = unit.memory.get(REST, 0)
	if rest > 0:
		unit.memory[REST] = rest - 1
		return null
	var step := walk_toward(unit, state, route[next_stop], avoid_hazards)
	if step == null and unit.pos != route[next_stop]:
		unit.memory[NEXT_STOP] = (next_stop + 1) % route.size()
	return step


func _route(unit: Unit, state: GameState) -> Array[Vector2i]:
	var avoid := avoid_hazards and state.rules.terrain_affects_enemies
	var candidates := _candidates(unit, state, avoid)
	var route: Array[Vector2i] = []
	if candidates.is_empty():
		return route
	var from_post := Pathing.distance_map(state, unit.post, avoid)
	var first := candidates[0]
	for pos in candidates:
		if Pathing.steps(from_post, pos) < Pathing.steps(from_post, first):
			first = pos
	route.append(first)
	while route.size() < stops:
		var from_route := Pathing.distances_from(state, route, avoid)
		var farthest := first
		for pos in candidates:
			if Pathing.steps(from_route, pos) > Pathing.steps(from_route, farthest):
				farthest = pos
		if route.has(farthest):
			break
		route.append(farthest)
	return route


func _candidates(unit: Unit, state: GameState, avoid: bool) -> Array[Vector2i]:
	var exits := state.exit_tiles()
	var centers: Array[Vector2i] = [unit.post]
	if around_exit and not exits.is_empty():
		centers = exits
	var reach := Pathing.distances_from(state, centers, avoid)
	var reachable_by_unit := Pathing.distance_map(state, unit.post, avoid)
	var out: Array[Vector2i] = []
	for pos: Vector2i in reach:
		if not state.in_bounds(pos) or state.tile_at(pos).is_exit():
			continue
		if reach[pos] <= radius and reachable_by_unit.has(pos):
			out.append(pos)
	return out

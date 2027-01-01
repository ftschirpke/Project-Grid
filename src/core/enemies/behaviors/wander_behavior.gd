class_name WanderBehavior
extends EnemyBehavior

const GOAL := "wander_goal"
const REST := "wander_rest"

@export_range(0, 99) var leash := 0
@export_range(0, 99) var rest_steps := 2
@export var avoid_hazards := true


func decide(unit: Unit, state: GameState) -> UnitAction:
	var goal: Vector2i = unit.memory.get(GOAL, GameState.NO_TILE)
	if goal == unit.pos:
		unit.memory[GOAL] = GameState.NO_TILE
		unit.memory[REST] = rest_steps
		goal = GameState.NO_TILE
	var rest: int = unit.memory.get(REST, 0)
	if rest > 0:
		unit.memory[REST] = rest - 1
		return null
	if goal == GameState.NO_TILE:
		goal = _pick_goal(unit, state)
		unit.memory[GOAL] = goal
	var step := walk_toward(unit, state, goal, avoid_hazards)
	if step == null:
		unit.memory[GOAL] = GameState.NO_TILE
	return step


func _pick_goal(unit: Unit, state: GameState) -> Vector2i:
	var avoid := avoid_hazards and state.rules.terrain_affects_enemies
	var origin := unit.post if leash > 0 else unit.pos
	var reach := Pathing.distance_map(state, origin, avoid)
	var candidates: Array[Vector2i] = []
	for pos: Vector2i in reach:
		var too_far: bool = leash > 0 and reach[pos] > leash
		if pos == unit.pos or too_far or not state.in_bounds(pos) or state.tile_at(pos).is_exit():
			continue
		candidates.append(pos)
	if candidates.is_empty():
		return GameState.NO_TILE
	return candidates[state.idle_rng.randi_range(0, candidates.size() - 1)]

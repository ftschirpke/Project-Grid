class_name WallShapeRule
extends RoomRule

const TILES_PER_SEED_RATE := 100.0

@export var wall_tile := &"wall"
@export var seeds_per_100_tiles_min := 1.6
@export var seeds_per_100_tiles_max := 2.4
@export var seed_weight := 1000000.0
@export var line_weight := 2.5
@export var branch_weight := 0.1
@export var corner_weight := 0.3
@export var max_segment := 6
@export var overlong_weight := 0.1
@export_range(0.0, 1.0) var max_share := 0.2
@export var edge_margin := 1
@export var near_edge_weight := 0.25


func prepare(grid: PossibilityGrid, generation: RoomGeneration) -> void:
	var seed_rate_units := grid.width * grid.height / TILES_PER_SEED_RATE
	var seeds_per_unit := generation.rng.randf_range(seeds_per_100_tiles_min, seeds_per_100_tiles_max)
	generation.wall_seeds_left = roundi(seed_rate_units * seeds_per_unit)


func on_changed(grid: PossibilityGrid, pos: Vector2i, generation: RoomGeneration) -> void:
	var wall := generation.symbol_of(wall_tile)
	if grid.is_symbol(pos, wall) and _wall_neighbours(grid, pos, wall).is_empty():
		generation.wall_seeds_left -= 1


func weight(grid: PossibilityGrid, pos: Vector2i, symbol: String, generation: RoomGeneration) -> float:
	var wall := generation.symbol_of(wall_tile)
	if symbol != wall:
		return 1.0
	if grid.count(wall) >= max_share * grid.width * grid.height:
		return 0.0
	var edge_distance := mini(mini(pos.x, pos.y), mini(grid.width - 1 - pos.x, grid.height - 1 - pos.y))
	var near_edge := edge_distance <= edge_margin
	var near_edge_factor := near_edge_weight if near_edge else 1.0
	var neighbours := _wall_neighbours(grid, pos, wall)
	if neighbours.is_empty():
		var may_seed := generation.wall_seeds_left > 0 and not near_edge
		return seed_weight if may_seed else 0.0
	if neighbours.size() > 1:
		return corner_weight * near_edge_factor
	var step: Vector2i = neighbours[0]
	var touched := pos + step
	var segment := 0
	var cursor := touched
	while grid.is_symbol(cursor, wall):
		segment += 1
		cursor += step
	var sideways := Vector2i(step.y, step.x)
	var starts_branch := segment == 1 and (grid.is_symbol(touched + sideways, wall) or grid.is_symbol(touched - sideways, wall))
	if starts_branch:
		return branch_weight * near_edge_factor
	if segment >= max_segment:
		return overlong_weight * near_edge_factor
	return line_weight * near_edge_factor


func urgency(grid: PossibilityGrid, pos: Vector2i, generation: RoomGeneration) -> int:
	var wall := generation.symbol_of(wall_tile)
	for step: Vector2i in Grid.VECTORS:
		if grid.is_symbol(pos + step, wall):
			return URGENT
	return NOT_URGENT


func _wall_neighbours(grid: PossibilityGrid, pos: Vector2i, wall: String) -> Array[Vector2i]:
	var steps: Array[Vector2i] = []
	for step: Vector2i in Grid.VECTORS:
		if grid.is_symbol(pos + step, wall):
			steps.append(step)
	return steps

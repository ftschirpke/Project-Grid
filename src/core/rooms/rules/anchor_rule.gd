class_name AnchorRule
extends RoomRule

const QUARTER_TURN := 1
const HALF_TURN := 2

@export var floor_tile := &"floor"
@export var wall_tile := &"wall"
@export var hazard_tile := &"hazard"
@export var exit_tile := &"exit"
@export var exit_length := 3
@export var exit_depth := 2
@export_range(0.0, 1.0) var exit_depth_room_share := 0.25


func prepare(grid: PossibilityGrid, generation: RoomGeneration) -> void:
	var rng := generation.rng
	var side := rng.randi_range(0, Grid.VECTORS.size() - 1)
	var along := rng.randi_range(0, _wall_length(grid, side) - 1)
	generation.start = _edge_cell(grid, side, along, 0)
	generation.start_side = side
	var start_sides := _sides_of(grid, generation.start)
	var chosen_start_side: int = start_sides[rng.randi_range(0, start_sides.size() - 1)]
	generation.exit_side = Grid.rotate_dir(chosen_start_side, HALF_TURN)
	generation.exit_cells = _exit_cells(grid, generation)

	var start_only: Array[String] = [generation.context.config.player_symbol]
	grid.overwrite(generation.start, start_only)
	var exit_only: Array[String] = [generation.symbol_of(exit_tile)]
	for cell: Vector2i in generation.exit_cells:
		grid.overwrite(cell, exit_only)
	var floor_only: Array[String] = [generation.symbol_of(floor_tile)]
	for offset: Vector2i in PossibilityGrid.AROUND:
		var beside := generation.start + offset
		if grid.inside(beside) and not generation.exit_cells.has(beside):
			grid.restrict(beside, floor_only)
	var blocking: Array[String] = [generation.symbol_of(wall_tile), generation.symbol_of(hazard_tile)]
	for cell: Vector2i in generation.exit_cells:
		for step: Vector2i in Grid.VECTORS:
			var apron := cell + step
			if grid.inside(apron) and not generation.exit_cells.has(apron) and apron != generation.start:
				grid.remove(apron, blocking)


func _exit_cells(grid: PossibilityGrid, generation: RoomGeneration) -> Array[Vector2i]:
	var side := generation.exit_side
	var wall_length := _wall_length(grid, side)
	var room_depth := _wall_length(grid, Grid.rotate_dir(side, QUARTER_TURN))
	var length := mini(exit_length, wall_length)
	var depth := mini(exit_depth, maxi(1, int(room_depth * exit_depth_room_share)))
	var start_sides := _sides_of(grid, generation.start)
	var block_count := wall_length - length + 1
	var blocks_off_start_sides: Array[int] = []
	for first in block_count:
		if not _touches_sides(grid, _exit_block(grid, side, first, length, depth), start_sides):
			blocks_off_start_sides.append(first)
	if blocks_off_start_sides.is_empty():
		return _exit_block(grid, side, generation.rng.randi_range(0, block_count - 1), length, depth)
	var chosen: int = blocks_off_start_sides[generation.rng.randi_range(0, blocks_off_start_sides.size() - 1)]
	return _exit_block(grid, side, chosen, length, depth)


static func _exit_block(grid: PossibilityGrid, side: int, first: int, length: int, depth: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i in length:
		for j in depth:
			cells.append(_edge_cell(grid, side, first + i, j))
	return cells


static func _sides_of(grid: PossibilityGrid, pos: Vector2i) -> Array[int]:
	var sides: Array[int] = []
	for side in Grid.VECTORS.size():
		if _is_on_side(grid, pos, side):
			sides.append(side)
	return sides


static func _touches_sides(grid: PossibilityGrid, cells: Array[Vector2i], sides: Array[int]) -> bool:
	for cell: Vector2i in cells:
		for side: int in sides:
			if _is_on_side(grid, cell, side):
				return true
	return false


static func _wall_length(grid: PossibilityGrid, side: int) -> int:
	if side == Grid.Dir.UP or side == Grid.Dir.DOWN:
		return grid.width
	return grid.height


static func _edge_cell(grid: PossibilityGrid, side: int, along: int, depth: int) -> Vector2i:
	match side:
		Grid.Dir.UP:
			return Vector2i(along, depth)
		Grid.Dir.DOWN:
			return Vector2i(along, grid.height - 1 - depth)
		Grid.Dir.LEFT:
			return Vector2i(depth, along)
	return Vector2i(grid.width - 1 - depth, along)


static func _is_on_side(grid: PossibilityGrid, pos: Vector2i, side: int) -> bool:
	match side:
		Grid.Dir.UP:
			return pos.y == 0
		Grid.Dir.DOWN:
			return pos.y == grid.height - 1
		Grid.Dir.LEFT:
			return pos.x == 0
	return pos.x == grid.width - 1

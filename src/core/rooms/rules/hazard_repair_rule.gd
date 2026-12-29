class_name HazardRepairRule
extends RoomRule

@export var floor_tile := &"floor"
@export var wall_tile := &"wall"
@export var hazard_tile := &"hazard"


func finish(grid: PossibilityGrid, generation: RoomGeneration) -> void:
	var wall := generation.symbol_of(wall_tile)
	var hazard := generation.symbol_of(hazard_tile)
	var blocked: Array[String] = [wall, hazard]
	var floor_only: Array[String] = [generation.symbol_of(floor_tile)]
	var start_only: Array[Vector2i] = [generation.start]
	while true:
		var safe := grid.walking_distances(start_only, blocked)
		if not _is_tile_cut_off(grid, safe, wall, hazard):
			return
		if not _open_way_to_nearest_cut_off_tile(grid, safe, wall, hazard, floor_only):
			return


func _is_tile_cut_off(grid: PossibilityGrid, safe: Dictionary, wall: String, hazard: String) -> bool:
	for pos: Vector2i in grid.positions():
		if not safe.has(pos) and not grid.is_symbol(pos, wall) and not grid.is_symbol(pos, hazard):
			return true
	return false


func _open_way_to_nearest_cut_off_tile(grid: PossibilityGrid, safe: Dictionary, wall: String, hazard: String, floor_only: Array[String]) -> bool:
	var came_from := {}
	var queue: Array[Vector2i] = []
	for x in grid.width:
		for y in grid.height:
			var safe_tile := Vector2i(x, y)
			if safe.has(safe_tile):
				came_from[safe_tile] = PossibilityGrid.NOWHERE
				queue.append(safe_tile)

	var target := PossibilityGrid.NOWHERE
	var head := 0
	while head < queue.size() and target == PossibilityGrid.NOWHERE:
		var pos: Vector2i = queue[head]
		head += 1
		for step: Vector2i in Grid.VECTORS:
			var next := pos + step
			if came_from.has(next) or not grid.inside(next) or grid.is_symbol(next, wall):
				continue
			came_from[next] = pos
			if not grid.is_symbol(next, hazard):
				target = next
				break
			queue.append(next)
	if target == PossibilityGrid.NOWHERE:
		return false

	var opened := false
	var cursor: Vector2i = came_from[target]
	while cursor != PossibilityGrid.NOWHERE and grid.is_symbol(cursor, hazard):
		grid.overwrite(cursor, floor_only)
		opened = true
		cursor = came_from[cursor]
	return opened

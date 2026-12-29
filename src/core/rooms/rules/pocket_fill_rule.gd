class_name PocketFillRule
extends RoomRule

const DOOR_STEPS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0)]
const WIDENING_STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

@export var floor_tile := &"floor"
@export var wall_tile := &"wall"
@export var largest_filled_pocket := 0
@export var door_width := 2


func finish(grid: PossibilityGrid, generation: RoomGeneration) -> void:
	var wall := generation.symbol_of(wall_tile)
	var walls: Array[String] = [wall]
	var floor_only: Array[String] = [generation.symbol_of(floor_tile)]
	var start_only: Array[Vector2i] = [generation.start]
	while true:
		var reached := grid.walking_distances(start_only, walls)
		var sealed := _first_sealed(grid, reached, wall)
		if sealed == PossibilityGrid.NOWHERE:
			return
		var sealed_only: Array[Vector2i] = [sealed]
		var pocket := grid.walking_distances(sealed_only, walls)
		var doors: Array[Vector2i] = []
		if pocket.size() > largest_filled_pocket:
			doors = _doors(grid, pocket, reached, wall)
		if not doors.is_empty():
			var door: Vector2i = doors[generation.rng.randi_range(0, doors.size() - 1)]
			for opened: Vector2i in _widened(door, doors):
				grid.overwrite(opened, floor_only)
			generation.doors_opened += 1
			continue
		for pos: Vector2i in pocket:
			grid.overwrite(pos, walls)
			generation.pocket_tiles_filled += 1


func _first_sealed(grid: PossibilityGrid, reached: Dictionary, wall: String) -> Vector2i:
	for pos: Vector2i in grid.positions():
		if not reached.has(pos) and not grid.is_symbol(pos, wall):
			return pos
	return PossibilityGrid.NOWHERE


func _widened(door: Vector2i, doors: Array[Vector2i]) -> Array[Vector2i]:
	var opened: Array[Vector2i] = [door]
	for step: Vector2i in WIDENING_STEPS:
		var cursor := door + step
		while opened.size() < door_width and doors.has(cursor):
			opened.append(cursor)
			cursor += step
	return opened


func _doors(grid: PossibilityGrid, pocket: Dictionary, reached: Dictionary, wall: String) -> Array[Vector2i]:
	var doors: Array[Vector2i] = []
	for pos: Vector2i in grid.positions():
		if not grid.is_symbol(pos, wall):
			continue
		for step: Vector2i in DOOR_STEPS:
			var ahead := pos + step
			var behind := pos - step
			if (pocket.has(ahead) and reached.has(behind)) or (reached.has(ahead) and pocket.has(behind)):
				doors.append(pos)
	return doors

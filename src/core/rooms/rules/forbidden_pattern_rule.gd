class_name ForbiddenPatternRule
extends RoomRule

const WALL_MARK := "W"
const OPEN_MARK := "O"
const OUTSIDE_MARK := "outside"
const UNDECIDED_MARK := "undecided"

@export var wall_tile := &"wall"
@export var pattern: PackedStringArray = []
@export var outside_is_wall := false


func on_changed(grid: PossibilityGrid, pos: Vector2i, generation: RoomGeneration) -> void:
	var wall := generation.symbol_of(wall_tile)
	for y in pattern.size():
		for x in pattern[y].length():
			_keep_from_forming(grid, pos - Vector2i(x, y), wall)


func _keep_from_forming(grid: PossibilityGrid, anchor: Vector2i, wall: String) -> void:
	var undecided_count := 0
	var undecided_cell := PossibilityGrid.NOWHERE
	var undecided_mark := ""
	for y in pattern.size():
		var row: String = pattern[y]
		for x in row.length():
			var cell := anchor + Vector2i(x, y)
			var mark: String = row[x]
			var kind := _kind(grid, cell, wall)
			if kind == UNDECIDED_MARK:
				undecided_count += 1
				undecided_cell = cell
				undecided_mark = mark
			elif kind != mark:
				return
	if undecided_count != 1:
		return
	if undecided_mark == WALL_MARK:
		var walls: Array[String] = [wall]
		grid.remove(undecided_cell, walls)
	else:
		grid.fix(undecided_cell, wall)


func _kind(grid: PossibilityGrid, pos: Vector2i, wall: String) -> String:
	if not grid.inside(pos):
		return WALL_MARK if outside_is_wall else OUTSIDE_MARK
	if grid.is_symbol(pos, wall):
		return WALL_MARK
	if not grid.has_option(pos, wall):
		return OPEN_MARK
	return UNDECIDED_MARK

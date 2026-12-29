class_name SpacingRule
extends RoomRule


func on_changed(grid: PossibilityGrid, pos: Vector2i, generation: RoomGeneration) -> void:
	if not grid.is_fixed(pos) or not generation.objects.has(grid.symbol(pos)):
		return
	for offset: Vector2i in PossibilityGrid.AROUND:
		var neighbour := pos + offset
		if grid.inside(neighbour) and not grid.is_fixed(neighbour):
			grid.remove(neighbour, generation.objects)

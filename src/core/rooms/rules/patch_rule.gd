class_name PatchRule
extends RoomRule

@export var tile: StringName
@export var min_tiles := 0
@export var max_tiles := 0
@export var bonus_beside_patch := 200.0


func prepare(_grid: PossibilityGrid, generation: RoomGeneration) -> void:
	generation.caps[generation.symbol_of(tile)] = generation.rng.randi_range(min_tiles, max_tiles)


func weight(grid: PossibilityGrid, pos: Vector2i, symbol: String, generation: RoomGeneration) -> float:
	if symbol != generation.symbol_of(tile):
		return 1.0
	var cap: int = generation.caps.get(symbol, 0)
	if grid.count(symbol) >= cap:
		return 0.0
	return bonus_beside_patch if _touches_patch(grid, pos, symbol) else 1.0


func urgency(grid: PossibilityGrid, pos: Vector2i, generation: RoomGeneration) -> int:
	return URGENT if _touches_patch(grid, pos, generation.symbol_of(tile)) else NOT_URGENT


func _touches_patch(grid: PossibilityGrid, pos: Vector2i, patch_symbol: String) -> bool:
	for step: Vector2i in Grid.VECTORS:
		if grid.is_symbol(pos + step, patch_symbol):
			return true
	return false

class_name RoomRule
extends Resource

const URGENT := 1
const NOT_URGENT := 0


func prepare(_grid: PossibilityGrid, _generation: RoomGeneration) -> void:
	pass


func on_changed(_grid: PossibilityGrid, _pos: Vector2i, _generation: RoomGeneration) -> void:
	pass


func weight(_grid: PossibilityGrid, _pos: Vector2i, _symbol: String, _generation: RoomGeneration) -> float:
	return 1.0


# RoomGeneration.urgency_of caches the result per tile and forgets it only
# when the options of the tile or of one of its four neighbours change, so
# the result may depend on nothing else.
func urgency(_grid: PossibilityGrid, _pos: Vector2i, _generation: RoomGeneration) -> int:
	return NOT_URGENT


func finish(_grid: PossibilityGrid, _generation: RoomGeneration) -> void:
	pass

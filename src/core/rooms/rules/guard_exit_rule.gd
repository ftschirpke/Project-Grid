class_name GuardExitRule
extends RoomRule

@export var radius := 5
@export var elsewhere_weight := 0.000001


func weight(_grid: PossibilityGrid, pos: Vector2i, symbol: String, generation: RoomGeneration) -> float:
	var enemy := generation.enemy_of(symbol)
	if enemy == null or not enemy.boss_room_only:
		return 1.0
	if not generation.exit_distance.has(pos):
		return elsewhere_weight
	var steps_from_exit: int = generation.exit_distance[pos]
	return 1.0 if steps_from_exit <= radius else elsewhere_weight

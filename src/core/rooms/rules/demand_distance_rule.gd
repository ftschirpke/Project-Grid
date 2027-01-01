class_name DemandDistanceRule
extends RoomRule

const UNREACHABLE := -1


func weight(_grid: PossibilityGrid, pos: Vector2i, symbol: String, generation: RoomGeneration) -> float:
	var demand := generation.demand
	if demand == null:
		return 1.0
	var steps_from_start: int = generation.distance.get(pos, UNREACHABLE)
	if steps_from_start < demand.min_distance:
		return 0.0
	var enemy := generation.enemy_of(symbol)
	if demand.hidden and enemy != null:
		var config := generation.context.config
		var sight_range := maxf(enemy.activation_range, config.player.vision_radius)
		if Grid.within(pos, generation.start, sight_range, config.rules.distance_metric):
			return 0.0
	return 1.0

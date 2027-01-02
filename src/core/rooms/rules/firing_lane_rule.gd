class_name FiringLaneRule
extends RoomRule

@export var wall_tile := &"wall"


func prepare(grid: PossibilityGrid, generation: RoomGeneration) -> void:
	var wall := generation.symbol_of(wall_tile)
	for enemy in generation.context.content.enemies:
		if enemy == null or enemy.behavior == null:
			continue
		var firing_range := enemy.behavior.firing_range()
		if firing_range <= 0:
			continue
		var shooter: Array[String] = [enemy.symbol]
		for step: Vector2i in Grid.VECTORS:
			var pos := generation.start + step
			var travelled := 1
			while grid.inside(pos) and not grid.is_symbol(pos, wall) and travelled <= firing_range:
				if grid.has_option(pos, enemy.symbol):
					grid.remove(pos, shooter)
				pos += step
				travelled += 1

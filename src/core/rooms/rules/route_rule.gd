class_name RouteRule
extends RoomRule

@export var floor_tile := &"floor"
@export var exit_tile := &"exit"
@export_range(0.0, 1.0) var wander := 0.35
@export var wander_steps_per_tile_of_half_perimeter := 4


func prepare(grid: PossibilityGrid, generation: RoomGeneration) -> void:
	if generation.exit_cells.is_empty():
		return
	var start := generation.start
	var target: Vector2i = generation.exit_cells[0]
	for cell: Vector2i in generation.exit_cells:
		if Grid.manhattan(cell, start) < Grid.manhattan(target, start):
			target = cell

	# Steps to the target are counted around the exit block, not with
	# Grid.manhattan: beside the block every Manhattan-closer step can lead
	# into it, which leaves the walk without a step to take.
	var target_only: Array[Vector2i] = [target]
	var exit_only: Array[String] = [generation.symbol_of(exit_tile)]
	var steps_to_target := grid.walking_distances(target_only, exit_only)
	if not steps_to_target.has(start):
		return

	var floor_only: Array[String] = [generation.symbol_of(floor_tile)]
	var wander_steps_left := wander_steps_per_tile_of_half_perimeter * (grid.width + grid.height)
	var pos := start
	generation.route.clear()
	generation.route.append(pos)
	while pos != target:
		var wanders := wander_steps_left > 0 and generation.rng.randf() < wander
		wander_steps_left -= 1
		var steps_from_here: int = steps_to_target[pos]
		var options: Array[Vector2i] = []
		for step: Vector2i in Grid.VECTORS:
			var next := pos + step
			if not steps_to_target.has(next):
				continue
			var steps_from_next: int = steps_to_target[next]
			if wanders or steps_from_next < steps_from_here:
				options.append(next)
		pos = options[generation.rng.randi_range(0, options.size() - 1)]
		generation.route.append(pos)
		if pos != target and pos != start:
			grid.restrict(pos, floor_only)

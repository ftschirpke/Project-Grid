class_name RoomValidator
extends RefCounted

const HALF_TURN := 2


static func problems(text: String, context: RoomContext, recipe: GeneratedRoomSource, unplaced: Array[String] = []) -> PackedStringArray:
	var found: PackedStringArray = []
	for left_out: String in unplaced:
		found.append("unplaced %s" % [left_out])
	var rows := RoomLoader.parse_rows(text)
	if rows.is_empty():
		found.append("no rows")
		return found
	var floor_symbol := context.tile_symbol(recipe.floor_tile)
	var wall := context.tile_symbol(recipe.wall_tile)
	var hazard := context.tile_symbol(recipe.hazard_tile)
	var exit_symbol := context.tile_symbol(recipe.exit_tile)
	var pickup_symbols: Array[String] = []
	for tile_id: StringName in recipe.pickups:
		pickup_symbols.append(context.tile_symbol(tile_id))

	var width := rows[0].length()
	var height := rows.size()
	var ragged := false
	var cells := {}
	var starts: Array[Vector2i] = []
	var exits: Array[Vector2i] = []
	var enemies: Array[Vector2i] = []
	var pickups: Array[Vector2i] = []
	var walkable := 0
	for y in height:
		var row: String = rows[y]
		if row.length() != width:
			ragged = true
		for x in row.length():
			var pos := Vector2i(x, y)
			var symbol: String = row[x]
			cells[pos] = symbol
			if symbol != wall:
				walkable += 1
			if symbol == context.config.player_symbol:
				starts.append(pos)
			elif symbol == exit_symbol:
				exits.append(pos)
			elif pickup_symbols.has(symbol):
				pickups.append(pos)
			elif context.enemy_by_symbol(symbol) != null:
				enemies.append(pos)

	if starts.size() != 1:
		found.append("%d starts" % [starts.size()])
		return found
	var start: Vector2i = starts[0]
	if exits.is_empty():
		found.append("no exit")
	if enemies.is_empty():
		found.append("no enemy")
	if ragged:
		found.append("ragged rows")

	var walls: Array[String] = [wall]
	var reach := _walking_distances(cells, start, walls)
	if reach.size() != walkable:
		found.append("%d enclosed tiles" % [walkable - reach.size()])
	var walls_and_hazards: Array[String] = [wall, hazard]
	var safe := _walking_distances(cells, start, walls_and_hazards)
	for pos: Vector2i in cells:
		if cells[pos] != wall and cells[pos] != hazard and not safe.has(pos):
			found.append("%s at %s only reachable through hazard" % [cells[pos], pos])
			break

	for offset: Vector2i in PossibilityGrid.AROUND:
		var beside := start + offset
		if cells.has(beside) and cells[beside] != floor_symbol:
			found.append("start is not surrounded by floor")
			break

	var start_sides := _sides_of(start, width, height)
	var exit_sides := _sides_with_most(exits, width, height)
	if start_sides.is_empty():
		found.append("start is not on a wall")
	var exit_is_opposite := false
	for side: int in start_sides:
		if exit_sides.has(Grid.rotate_dir(side, HALF_TURN)):
			exit_is_opposite = true
	if not exit_is_opposite:
		found.append("exit is not on a wall opposite the start")

	var vision_radius := context.config.player.vision_radius
	var metric: int = context.config.rules.distance_metric
	var far := 0
	var hidden := 0
	for pos: Vector2i in enemies:
		if not reach.has(pos):
			continue
		var enemy := context.enemy_by_symbol(cells[pos])
		var steps: int = reach[pos]
		if steps < recipe.close_distance:
			found.append("enemy %s at %s is %d steps from the start" % [cells[pos], pos, steps])
		if steps >= recipe.far_distance:
			far += 1
		if not Grid.within(pos, start, maxf(enemy.activation_range, vision_radius), metric):
			hidden += 1
		var firing_range := enemy.behavior.firing_range() if enemy.behavior != null else 0
		if firing_range > 0 and _has_clear_lane(cells, pos, start, firing_range, wall):
			found.append("shooter at %s has a clear line onto the start" % [pos])
	if not enemies.is_empty() and far < ceili(recipe.far_share * enemies.size()):
		found.append("only %d of %d enemies are far" % [far, enemies.size()])
	if not enemies.is_empty() and hidden == 0:
		found.append("every enemy is in sight at the start")
	for pos: Vector2i in pickups:
		var steps: int = reach.get(pos, 0)
		if steps < recipe.pickup_distance:
			found.append("pickup at %s is too close" % [pos])
	return found


static func _walking_distances(cells: Dictionary, start: Vector2i, blocked: Array[String]) -> Dictionary:
	var distances := {}
	distances[start] = 0
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var pos: Vector2i = queue[head]
		head += 1
		var one_step_further: int = distances[pos] + 1
		for step: Vector2i in Grid.VECTORS:
			var next := pos + step
			if not cells.has(next) or distances.has(next) or blocked.has(cells[next]):
				continue
			distances[next] = one_step_further
			queue.append(next)
	return distances


static func _sides_of(pos: Vector2i, width: int, height: int) -> Array[int]:
	var sides: Array[int] = []
	if pos.y == 0:
		sides.append(Grid.Dir.UP)
	if pos.x == width - 1:
		sides.append(Grid.Dir.RIGHT)
	if pos.y == height - 1:
		sides.append(Grid.Dir.DOWN)
	if pos.x == 0:
		sides.append(Grid.Dir.LEFT)
	return sides


static func _sides_with_most(tiles: Array[Vector2i], width: int, height: int) -> Array[int]:
	var tiles_on_side: Array[int] = []
	tiles_on_side.resize(Grid.VECTORS.size())
	tiles_on_side.fill(0)
	var most := 0
	for pos: Vector2i in tiles:
		for side: int in _sides_of(pos, width, height):
			tiles_on_side[side] += 1
			most = maxi(most, tiles_on_side[side])
	var sides: Array[int] = []
	for side in tiles_on_side.size():
		if most > 0 and tiles_on_side[side] == most:
			sides.append(side)
	return sides


static func _has_clear_lane(cells: Dictionary, from: Vector2i, to: Vector2i, max_range: int, wall: String) -> bool:
	var delta := to - from
	if (delta.x != 0) == (delta.y != 0):
		return false
	if absi(delta.x) + absi(delta.y) > max_range:
		return false
	var step := Vector2i(signi(delta.x), signi(delta.y))
	var pos := from + step
	while pos != to:
		if cells.get(pos, "") == wall:
			return false
		pos += step
	return true

class_name GeneratedRoomSource
extends RoomSource

const SMALLEST_WORKABLE_SIDE := 3
const TILES_PER_BUDGET_RATE := 100.0

@export var width := 16
@export var height := 16
@export var min_size := 9
@export var floor_tile := &"floor"
@export var wall_tile := &"wall"
@export var hazard_tile := &"hazard"
@export var exit_tile := &"exit"
@export var terrain_weights := {&"floor": 1.0, &"wall": 1.0, &"hazard": 0.012, &"slow": 0.012}
@export var terrain_rules: Array[RoomRule] = []
@export var placement_rules: Array[RoomRule] = []

@export_group("Enemies")
@export var base_budget := 10
@export var budget_per_room := 4
@export var budget_max := 26
@export var budget_max_per_100_tiles := 20.0
@export_range(0.0, 1.0) var far_share := 0.6
@export var far_distance := 8
@export var close_distance := 4

@export_group("Pickups")
@export var pickups: Array[StringName] = [&"upgrade", &"new_ability"]
@export var pickup_distance := 6
@export var pickups_min := 1
@export var pickups_max := 2

@export_group("Safety net")
@export_range(1, 20) var max_attempts := 5
@export var fallback: RoomSource

var last_attempts := 0
var last_contradictions := 0
var last_unplaced := 0


func make_room(context: RoomContext) -> String:
	last_attempts = 0
	last_contradictions = 0
	last_unplaced = 0
	last_used_fallback = false
	var obstacle := _obstacle(context)
	if obstacle != "":
		push_warning("GeneratedRoomSource: %s" % [obstacle])
		return _fallback_room(context)
	if context.is_last_room and not _has_boss(context):
		push_warning("GeneratedRoomSource: no enemy type for boss rooms has a threat, the last room gets no boss")
	for attempt in max_attempts:
		var generation := generate(context, attempt)
		last_attempts = attempt + 1
		last_contradictions = generation.grid.contradictions
		last_unplaced = generation.unplaced.size()
		var text := generation.grid.text()
		var found := RoomValidator.problems(text, context, self, generation.unplaced)
		if found.is_empty():
			return text
		push_warning("GeneratedRoomSource: run seed %d, room %d, attempt %d: %s" % [context.run_seed, context.room_number, last_attempts, ", ".join(found)])
	return _fallback_room(context)


func generate(context: RoomContext, attempt := 0) -> RoomGeneration:
	var generation := RoomGeneration.new(context, attempt)
	for enemy in context.content.enemies:
		if enemy != null:
			generation.objects.append(enemy.symbol)
	for pickup_symbol: String in _pickup_symbols(generation):
		generation.objects.append(pickup_symbol)

	var terrain: Array[String] = []
	var base_weights := {}
	for tile_id in terrain_weights:
		var terrain_symbol := generation.symbol_of(tile_id)
		if terrain_symbol == "" or base_weights.has(terrain_symbol):
			continue
		terrain.append(terrain_symbol)
		base_weights[terrain_symbol] = terrain_weights[tile_id]
	var size := room_size()
	generation.use_grid(PossibilityGrid.new(size.x, size.y, terrain, generation.symbol_of(floor_tile)))

	_terrain_pass(generation, _without_gaps(terrain_rules), base_weights)
	var demands := _enemy_demands(generation)
	demands.append_array(_pickup_demands(generation))
	_placement_pass(generation, _without_gaps(placement_rules), demands)
	return generation


func room_size() -> Vector2i:
	return Vector2i(maxi(min_size, width), maxi(min_size, height))


func enemy_budget(room_number: int) -> int:
	var size := room_size()
	var budget_of_size := int(budget_max_per_100_tiles * size.x * size.y / TILES_PER_BUDGET_RATE)
	var budget_of_room_number := base_budget + budget_per_room * (room_number - 1)
	return mini(budget_of_room_number, mini(budget_max, budget_of_size))


func _obstacle(context: RoomContext) -> String:
	var size := room_size()
	if mini(size.x, size.y) < SMALLEST_WORKABLE_SIDE:
		return "a room needs at least %d tiles per side" % [SMALLEST_WORKABLE_SIDE]
	for tile_id: StringName in [floor_tile, wall_tile, exit_tile]:
		if context.tile_symbol(tile_id) == "":
			return "no tile type has the id %s" % [tile_id]
	for enemy in context.content.enemies:
		if enemy != null and enemy.threat > 0 and not enemy.boss_room_only:
			return ""
	return "no enemy type outside boss rooms has a threat"


func _has_boss(context: RoomContext) -> bool:
	for enemy in context.content.enemies:
		if enemy != null and enemy.threat > 0 and enemy.boss_room_only:
			return true
	return false


func _fallback_room(context: RoomContext) -> String:
	if fallback == null:
		push_warning("GeneratedRoomSource: no fallback source, no room made")
		return ""
	push_warning("GeneratedRoomSource: using the fallback source")
	last_used_fallback = true
	return fallback.make_room(context)


func _without_gaps(rules: Array[RoomRule]) -> Array[RoomRule]:
	var out: Array[RoomRule] = []
	for rule in rules:
		if rule != null:
			out.append(rule)
	return out


func _terrain_pass(generation: RoomGeneration, rules: Array[RoomRule], base_weights: Dictionary) -> void:
	var grid := generation.grid
	for rule in rules:
		rule.prepare(grid, generation)
	_propagate(generation, rules)
	while true:
		var undecided := grid.undecided()
		if undecided.is_empty():
			break
		var pos := _next_tile_to_decide(generation, rules, undecided)
		var symbols := grid.ordered_options(pos)
		var weights: Array[float] = []
		var total := 0.0
		for option: String in symbols:
			var base_weight: float = base_weights.get(option, 1.0)
			var option_weight := base_weight * _combined_weight(generation, rules, pos, option)
			weights.append(option_weight)
			total += option_weight
		var picked := maxi(0, symbols.find(grid.fallback))
		if total > 0.0:
			picked = _weighted_index(generation.rng, weights, total)
		grid.fix(pos, symbols[picked])
		_propagate(generation, rules)
	for rule in rules:
		rule.finish(grid, generation)
	grid.clear_changes()
	generation.forget_urgencies()


func _next_tile_to_decide(generation: RoomGeneration, rules: Array[RoomRule], undecided: Array[Vector2i]) -> Vector2i:
	var grid := generation.grid
	var fewest_options := grid.option_count(undecided[0])
	for candidate: Vector2i in undecided:
		fewest_options = mini(fewest_options, grid.option_count(candidate))
	var most_urgent: Array[Vector2i] = []
	var highest_urgency := 0
	for candidate: Vector2i in undecided:
		if grid.option_count(candidate) != fewest_options:
			continue
		var candidate_urgency := generation.urgency_of(candidate, rules)
		if most_urgent.is_empty() or candidate_urgency > highest_urgency:
			most_urgent.clear()
			highest_urgency = candidate_urgency
		if candidate_urgency == highest_urgency:
			most_urgent.append(candidate)
	return most_urgent[generation.rng.randi_range(0, most_urgent.size() - 1)]


func _placement_pass(generation: RoomGeneration, rules: Array[RoomRule], demands: Array[RoomGeneration.Demand]) -> void:
	var grid := generation.grid
	var floor_symbol := generation.symbol_of(floor_tile)
	var walls: Array[String] = [generation.symbol_of(wall_tile)]
	var walls_and_hazards: Array[String] = [generation.symbol_of(wall_tile), generation.symbol_of(hazard_tile)]
	var start_only: Array[Vector2i] = [generation.start]
	generation.distance = grid.walking_distances(start_only, walls)
	generation.safe_tiles = grid.walking_distances(start_only, walls_and_hazards)
	generation.exit_distance = grid.walking_distances(generation.exit_cells, walls)
	var floor_or_object: Array[String] = [floor_symbol]
	floor_or_object.append_array(generation.objects)
	for pos: Vector2i in grid.positions():
		if grid.is_symbol(pos, floor_symbol) and generation.safe_tiles.has(pos):
			grid.overwrite(pos, floor_or_object)
	grid.clear_changes()
	generation.forget_urgencies()

	for rule in rules:
		rule.prepare(grid, generation)
	_propagate(generation, rules)
	var pending: Array[RoomGeneration.Demand] = []
	pending.assign(demands)
	while not pending.is_empty():
		var demand: RoomGeneration.Demand = pending.pop_front()
		generation.demand = demand
		var cells: Array[Vector2i] = []
		var weights: Array[float] = []
		var total := 0.0
		for pos: Vector2i in grid.undecided():
			if not grid.has_option(pos, demand.symbol):
				continue
			var cell_weight := _combined_weight(generation, rules, pos, demand.symbol)
			if cell_weight > 0.0:
				cells.append(pos)
				weights.append(cell_weight)
				total += cell_weight
		if cells.is_empty():
			generation.unplaced.append(demand.symbol)
			if demand.hidden:
				_drop_last_close_enemy(generation, pending)
			continue
		grid.fix(cells[_weighted_index(generation.rng, weights, total)], demand.symbol)
		_propagate(generation, rules)
	generation.demand = null
	for pos: Vector2i in grid.undecided():
		grid.fix(pos, floor_symbol)
	grid.clear_changes()
	generation.forget_urgencies()


func _drop_last_close_enemy(generation: RoomGeneration, pending: Array[RoomGeneration.Demand]) -> void:
	for i in range(pending.size() - 1, -1, -1):
		var later: RoomGeneration.Demand = pending[i]
		if later.is_enemy and not later.hidden:
			generation.unplaced.append(later.symbol)
			pending.remove_at(i)
			return


func _enemy_demands(generation: RoomGeneration) -> Array[RoomGeneration.Demand]:
	var context := generation.context
	var rng := generation.rng
	var budget := enemy_budget(context.room_number)
	var bosses: Array[EnemyDef] = []
	var regulars: Array[EnemyDef] = []
	for enemy in context.content.enemies:
		if enemy == null or enemy.threat <= 0:
			continue
		if enemy.boss_room_only:
			bosses.append(enemy)
		else:
			regulars.append(enemy)

	var chosen: Array[EnemyDef] = []
	if context.is_last_room and not bosses.is_empty():
		var boss: EnemyDef = bosses[rng.randi_range(0, bosses.size() - 1)]
		chosen.append(boss)
		budget -= boss.threat
	while true:
		var affordable: Array[EnemyDef] = []
		for enemy in regulars:
			if enemy.threat <= budget:
				affordable.append(enemy)
		if affordable.is_empty():
			break
		var pick: EnemyDef = affordable[rng.randi_range(0, affordable.size() - 1)]
		chosen.append(pick)
		budget -= pick.threat
	if chosen.is_empty() and not regulars.is_empty():
		chosen.append(_least_threatening(regulars))

	var far_count := ceili(far_share * chosen.size())
	var demands: Array[RoomGeneration.Demand] = []
	for i in chosen.size():
		var far := i < far_count
		demands.append(RoomGeneration.Demand.new(chosen[i].symbol, far_distance if far else close_distance, far, true))
	return demands


func _least_threatening(enemies: Array[EnemyDef]) -> EnemyDef:
	var least: EnemyDef = enemies[0]
	for enemy in enemies:
		if enemy.threat < least.threat:
			least = enemy
	return least


func _pickup_symbols(generation: RoomGeneration) -> Array[String]:
	var out: Array[String] = []
	for tile_id: StringName in pickups:
		var pickup_symbol := generation.symbol_of(tile_id)
		if pickup_symbol != "" and not out.has(pickup_symbol):
			out.append(pickup_symbol)
	return out


func _pickup_demands(generation: RoomGeneration) -> Array[RoomGeneration.Demand]:
	var available := _pickup_symbols(generation)
	var wanted := mini(available.size(), generation.rng.randi_range(pickups_min, pickups_max))
	var demands: Array[RoomGeneration.Demand] = []
	for i in wanted:
		var pick := generation.rng.randi_range(0, available.size() - 1)
		demands.append(RoomGeneration.Demand.new(available[pick], pickup_distance, false, false))
		available.remove_at(pick)
	return demands


func _propagate(generation: RoomGeneration, rules: Array[RoomRule]) -> void:
	var grid := generation.grid
	while grid.has_changes():
		var pos := grid.next_change()
		generation.forget_urgency_around(pos)
		for rule in rules:
			rule.on_changed(grid, pos, generation)


func _combined_weight(generation: RoomGeneration, rules: Array[RoomRule], pos: Vector2i, symbol: String) -> float:
	var combined := 1.0
	for rule in rules:
		combined *= rule.weight(generation.grid, pos, symbol, generation)
	return combined


func _weighted_index(rng: RandomNumberGenerator, weights: Array[float], total: float) -> int:
	var roll := rng.randf() * total
	var last_possible := 0
	for i in weights.size():
		if weights[i] <= 0.0:
			continue
		roll -= weights[i]
		if roll < 0.0:
			return i
		last_possible = i
	return last_possible

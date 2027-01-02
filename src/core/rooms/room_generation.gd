class_name RoomGeneration
extends RefCounted


class Demand extends RefCounted:
	var symbol := ""
	var min_distance := 0
	var hidden := false
	var is_enemy := false

	func _init(demanded_symbol: String, distance_from_start: int, starts_hidden: bool, demands_enemy: bool) -> void:
		symbol = demanded_symbol
		min_distance = distance_from_start
		hidden = starts_hidden
		is_enemy = demands_enemy


var context: RoomContext
var rng := RandomNumberGenerator.new()
var grid: PossibilityGrid
var objects: Array[String] = []
var start := Vector2i.ZERO
var start_side := 0
var exit_side := 0
var exit_cells: Array[Vector2i] = []
var route: Array[Vector2i] = []
var caps: Dictionary = {}
var wall_seeds_left := 0
var pocket_tiles_filled := 0
var doors_opened := 0
var distance: Dictionary = {}
var safe_tiles: Dictionary = {}
var exit_distance: Dictionary = {}
var demand: Demand
var unplaced: Array[String] = []
var _urgencies: PackedInt32Array = PackedInt32Array()
var _urgency_known: Array[bool] = []
var _symbols: Dictionary = {}
var _enemies: Dictionary = {}


func _init(room_context: RoomContext, attempt: int) -> void:
	context = room_context
	rng.seed = context.room_seed(attempt)
	for tile in context.content.tiles:
		if tile != null and not _symbols.has(tile.id):
			_symbols[tile.id] = tile.symbol
	for enemy in context.content.enemies:
		if enemy != null and not _enemies.has(enemy.symbol):
			_enemies[enemy.symbol] = enemy


func use_grid(new_grid: PossibilityGrid) -> void:
	grid = new_grid
	_urgencies.resize(grid.width * grid.height)
	_urgency_known.resize(grid.width * grid.height)
	forget_urgencies()


func urgency_of(pos: Vector2i, rules: Array[RoomRule]) -> int:
	var index := _tile_index(pos)
	if not _urgency_known[index]:
		var highest := RoomRule.NOT_URGENT
		for rule in rules:
			highest = maxi(highest, rule.urgency(grid, pos, self))
		_urgencies[index] = highest
		_urgency_known[index] = true
	return _urgencies[index]


func forget_urgencies() -> void:
	_urgency_known.fill(false)


func forget_urgency_around(pos: Vector2i) -> void:
	_urgency_known[_tile_index(pos)] = false
	for step: Vector2i in Grid.VECTORS:
		var beside := pos + step
		if grid.inside(beside):
			_urgency_known[_tile_index(beside)] = false


func _tile_index(pos: Vector2i) -> int:
	return pos.y * grid.width + pos.x


func symbol_of(tile_id: StringName) -> String:
	var found: String = _symbols.get(tile_id, "")
	return found


func enemy_of(enemy_symbol: String) -> EnemyDef:
	var found: EnemyDef = _enemies.get(enemy_symbol)
	return found

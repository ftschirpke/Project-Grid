class_name Design
extends Resource
## Everything the sandbox layer can edit, as one self-contained resource: the
## room, the ability list, the player, and its own copies of the enemy and
## tile types. Built from the defaults in `data/` and never writes back to
## them. A Game is started from a design with make_config() and room_text().

const MIN_SIZE := 3
const MAX_SIZE := 40
## Format of a saved design. 2 added move types; older files are upgraded
## when they are loaded (see upgrade()).
const VERSION := 2

## The room, one string per row and one character per tile, in the format of
## the room files (symbols of tiles and enemies, plus the player symbol).
@export var rows: PackedStringArray = []
## Every ability that exists in this design, whether the player has it or not.
@export var abilities: Array[AbilityDef] = []
## Every kind of move that exists in this design, whether the player has it
## or not.
@export var moves: Array[MoveDef] = []
## `player.starting_abilities` holds entries of `abilities`, `player.moves`
## entries of `moves`.
@export var player: PlayerConfig
@export var version := 0
@export var enemies: Array[EnemyDef] = []
@export var tiles: Array[TileDef] = []
@export var floor_symbol := "."
@export var player_symbol := "P"

@export_group("Testing aids")
@export var fog_off := false
@export var invulnerable := false


# --- Building, saving, loading -----------------------------------------------

## A design equal to the shipped game, made of independent copies.
static func from_defaults(base: GameConfig) -> Design:
	var design := Design.new()
	# One memo for everything, so references between the parts (a starting
	# ability, an ability offered by a pickup tile) point at the design's copy.
	var memo := {}
	for res in ContentLoader.load_dir(base.abilities_dir):
		if res is AbilityDef:
			design.abilities.append(deep_copy(res, memo) as AbilityDef)
	for res in ContentLoader.load_dir(base.moves_dir):
		if res is MoveDef:
			design.moves.append(deep_copy(res, memo) as MoveDef)
	design.player = deep_copy(base.player, memo) as PlayerConfig
	for ability in design.player.starting_abilities:
		if ability != null and not design.abilities.has(ability):
			design.abilities.append(ability)
	for move in design.player.moves:
		if move != null and not design.moves.has(move):
			design.moves.append(move)
	design.version = VERSION
	for res in ContentLoader.load_dir(base.tiles_dir):
		if res is TileDef:
			design.tiles.append(deep_copy(res, memo) as TileDef)
	for res in ContentLoader.load_dir(base.enemies_dir):
		if res is EnemyDef:
			design.enemies.append(deep_copy(res, memo) as EnemyDef)
	design.floor_symbol = base.default_tile_symbol
	design.player_symbol = base.player_symbol
	design.set_room_text(FileAccess.get_file_as_string(base.room_file))
	return design


## Copy of `res` that shares nothing with it except scripts. Resources reached
## twice are copied once; `memo` maps original -> copy.
static func deep_copy(res: Resource, memo: Dictionary = {}) -> Resource:
	if res == null or res is Script:
		return res
	if memo.has(res):
		return memo[res]
	var copy := res.duplicate()
	memo[res] = copy
	for property in res.get_property_list():
		if not property.usage & PROPERTY_USAGE_STORAGE:
			continue
		var value: Variant = res.get(property.name)
		if value is Resource:
			copy.set(property.name, deep_copy(value, memo))
		elif value is Array:
			var array: Array = value.duplicate()
			for i in array.size():
				if array[i] is Resource:
					array[i] = deep_copy(array[i], memo)
			copy.set(property.name, array)
	return copy


## The saved design at `path`, or null if there is none or it is unusable.
## A design saved by an older version is upgraded; `base` supplies the
## defaults for what it lacks.
static func load_saved(path: String, base: GameConfig = null) -> Design:
	if not FileAccess.file_exists(path):
		return null
	var design := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Design
	if design == null or design.player == null:
		push_warning("Sandbox: %s could not be used, starting from the defaults" % path)
		return null
	design.upgrade(base)
	if not design.is_usable():
		push_warning("Sandbox: %s could not be used, starting from the defaults" % path)
		return null
	return design


## Brings a design saved by an older version up to date, keeping every edit.
## Before version 2 there were no move types: such a design gets the default
## ones and a player who can step, as before. (Its ability patterns, stored
## as directions, are converted by AbilityDef itself.)
func upgrade(base: GameConfig = null) -> void:
	if version >= VERSION:
		return
	if version < 2:
		if moves.is_empty() and base != null:
			for res in ContentLoader.load_dir(base.moves_dir):
				if res is MoveDef:
					moves.append(deep_copy(res) as MoveDef)
		var step := move_by_id(&"step")
		if step == null:
			step = MoveDef.step()
			moves.insert(0, step)
		if player.moves.is_empty():
			player.moves = [step] as Array[MoveDef]
	version = VERSION


func save(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return ResourceSaver.save(self, path)


func is_usable() -> bool:
	if player == null or rows.is_empty() or width() == 0:
		return false
	if tile_by_symbol(floor_symbol) == null or player_pos() == GameState.NO_TILE:
		return false
	for row in rows:
		if row.length() != width():
			return false
	if abilities.has(null) or tiles.has(null) or enemies.has(null):
		return false
	return not moves.has(null) and not player.moves.has(null)


## The configuration a Game runs this design with. `base` supplies the rules.
func make_config(base: GameConfig) -> GameConfig:
	var config: GameConfig = base.duplicate()
	config.rules = base.rules.duplicate()
	apply_testing_aids(config.rules, base.rules)
	config.player = player
	return config


## Sets the switches of the testing aids on `rules`, a copy of `base_rules`.
func apply_testing_aids(rules: GameRules, base_rules: GameRules) -> void:
	rules.fog_enabled = base_rules.fog_enabled and not fog_off
	rules.player_invulnerable = base_rules.player_invulnerable or invulnerable


# --- Room --------------------------------------------------------------------

func width() -> int:
	return rows[0].length() if not rows.is_empty() else 0


func height() -> int:
	return rows.size()


func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < width() and pos.y < height()


func cell(pos: Vector2i) -> String:
	return rows[pos.y][pos.x]


## Puts a tile, an enemy or the player start on a cell. The player start
## moves (there is always exactly one) and cannot be painted over. Returns
## true if the room changed.
func set_cell(pos: Vector2i, symbol: String) -> bool:
	if not in_bounds(pos) or symbol.length() != 1 or cell(pos) == symbol:
		return false
	if cell(pos) == player_symbol:
		return false
	if symbol == player_symbol:
		var old := player_pos()
		if old != GameState.NO_TILE:
			_write(old, floor_symbol)
	_write(pos, symbol)
	return true


func player_pos() -> Vector2i:
	for y in rows.size():
		var x := rows[y].find(player_symbol)
		if x >= 0:
			return Vector2i(x, y)
	return GameState.NO_TILE


## Grows or shrinks the room at its right and bottom edges. A player start
## that would be cut off moves to the nearest remaining cell.
func resize(new_width: int, new_height: int) -> void:
	new_width = clampi(new_width, MIN_SIZE, MAX_SIZE)
	new_height = clampi(new_height, MIN_SIZE, MAX_SIZE)
	var start := player_pos()
	var out: PackedStringArray = []
	for y in new_height:
		var row := rows[y] if y < rows.size() else ""
		out.append(row.substr(0, new_width).rpad(new_width, floor_symbol))
	rows = out
	if player_pos() == GameState.NO_TILE:
		if start == GameState.NO_TILE:
			start = Vector2i.ZERO
		_write(Vector2i(mini(start.x, new_width - 1), mini(start.y, new_height - 1)), player_symbol)


## The room in the text format RoomLoader reads.
func room_text() -> String:
	return "\n".join(rows)


## Reads a room file: comment and empty lines are dropped, short rows padded.
func set_room_text(text: String) -> void:
	var out: PackedStringArray = []
	var widest := 0
	for raw in text.split("\n"):
		var row := raw.strip_edges(false, true)
		if row == "" or row.begins_with(";"):
			continue
		out.append(row)
		widest = maxi(widest, row.length())
	for y in out.size():
		out[y] = out[y].rpad(widest, floor_symbol)
	rows = out
	if not rows.is_empty() and player_pos() == GameState.NO_TILE:
		_write(Vector2i.ZERO, player_symbol)


func tile_by_symbol(symbol: String) -> TileDef:
	for tile in tiles:
		if tile != null and tile.symbol == symbol:
			return tile
	return null


func enemy_by_symbol(symbol: String) -> EnemyDef:
	for enemy in enemies:
		if enemy != null and enemy.symbol == symbol:
			return enemy
	return null


func _write(pos: Vector2i, symbol: String) -> void:
	var row := rows[pos.y]
	rows[pos.y] = row.substr(0, pos.x) + symbol + row.substr(pos.x + 1)


# --- Abilities ---------------------------------------------------------------

func is_starting(ability: AbilityDef) -> bool:
	return player.starting_abilities.has(ability)


## Starting abilities keep the order of the ability list, which is the order
## they resolve in when one move triggers several.
func set_starting(ability: AbilityDef, starting: bool) -> void:
	var list: Array[AbilityDef] = []
	for a in abilities:
		if (starting and a == ability) or (a != ability and is_starting(a)):
			list.append(a)
	player.starting_abilities = list


func add_ability(ability: AbilityDef, starting := true) -> void:
	abilities.append(ability)
	if starting:
		set_starting(ability, true)


func remove_ability(ability: AbilityDef) -> void:
	set_starting(ability, false)
	abilities.erase(ability)


## An id no ability of this design uses yet, e.g. &"custom_3".
func free_ability_id(prefix := "custom") -> StringName:
	return _free_id(abilities, prefix)


# --- Moves -------------------------------------------------------------------

func has_move(move: MoveDef) -> bool:
	return player.moves.has(move)


## The player's moves keep the order of the move list.
func set_move(move: MoveDef, owned: bool) -> void:
	var list: Array[MoveDef] = []
	for m in moves:
		if (owned and m == move) or (m != move and has_move(m)):
			list.append(m)
	player.moves = list


func add_move(move: MoveDef, owned := true) -> void:
	moves.append(move)
	if owned:
		set_move(move, true)


func remove_move(move: MoveDef) -> void:
	set_move(move, false)
	moves.erase(move)


func move_by_id(id: StringName) -> MoveDef:
	for move in moves:
		if move != null and move.id == id:
			return move
	return null


## An id no move of this design uses yet, e.g. &"move_2".
func free_move_id(prefix := "move") -> StringName:
	return _free_id(moves, prefix)


## True if the player's moves offer this offset (as written in the data, y up).
func player_can_move_by(offset: Vector2i) -> bool:
	for move in player.moves:
		if move.offsets.has(offset):
			return true
	return false


func _free_id(list: Array, prefix: String) -> StringName:
	var n := 1
	while true:
		var id := StringName("%s_%d" % [prefix, n])
		var taken := false
		for item: Resource in list:
			if item.get(&"id") == id:
				taken = true
		if not taken:
			return id
		n += 1
	return &""

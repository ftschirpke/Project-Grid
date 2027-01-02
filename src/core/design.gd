class_name Design
extends Resource
## Everything the sandbox layer can edit, as one self-contained resource: the
## room, the ability list, the player, and its own copies of the enemy and
## tile types. Built from the defaults in `data/` and never writes back to
## them. make_game() plays it.

const MIN_SIZE := 3
const MAX_SIZE := 40
## Format of a saved design. 2 added move types, 3 classes, 4 weapons, 5 made
## weapons the only source of abilities, 6 added rarities, 7 generated rooms,
## 8 idle patterns and the turret and kiter, 9 the boss plan, 10 the first
## main boss; older files are upgraded when they are loaded (see upgrade()).
const VERSION := 10
const UPGRADED_CLASS_NAME := "Custom"
const UPGRADED_WEAPON_NAME := "Custom"

## The room, one string per row and one character per tile, in the format of
## the room files (symbols of tiles and enemies, plus the player symbol).
@export var rows: PackedStringArray = []
@export var generated_rooms := true
## Every ability that exists in this design, whether the player has it or not.
@export var abilities: Array[AbilityDef] = []
## Every kind of move that exists in this design, whether the player has it
## or not.
@export var moves: Array[MoveDef] = []
## Every class that exists in this design; their moves are entries of `moves`.
@export var classes: Array[ClassDef] = []
## Every weapon that exists in this design; their abilities are entries of
## `abilities`.
@export var weapons: Array[WeaponDef] = []
@export var rarities: Array[Rarity] = []
## `player.classes` holds entries of `classes`, `player.weapons` entries of
## `weapons`.
@export var player: PlayerConfig
@export var version := 0
@export var enemies: Array[EnemyDef] = []
## Enemy id of the boss of each room of a run (see GameConfig.boss_plan).
@export var boss_plan: Array[StringName] = []
@export var tiles: Array[TileDef] = []
@export var floor_symbol := "."
@export var player_symbol := "P"

@export_group("Testing aids")
@export var fog_off := false
@export var invulnerable := false

## The rule switch of the config the design was made from; not saved.
var moves_limit_pools := true


# --- Building, saving, loading -----------------------------------------------

## A design equal to the shipped game, made of independent copies.
static func from_defaults(base: GameConfig) -> Design:
	var design := Design.new()
	design.moves_limit_pools = base.rules.moves_limit_pools
	# One memo for everything, so references between the parts (a starting
	# ability, an ability offered by a pickup tile) point at the design's copy.
	var memo := {}
	for res in ContentLoader.load_dir(base.abilities_dir, AbilityDef):
		design.abilities.append(deep_copy(res, memo))
	for res in ContentLoader.load_dir(base.moves_dir, MoveDef):
		design.moves.append(deep_copy(res, memo))
	for res in ContentLoader.load_dir(base.classes_dir, ClassDef):
		design.classes.append(deep_copy(res, memo))
	for res in ContentLoader.load_dir(base.weapons_dir, WeaponDef):
		design.weapons.append(deep_copy(res, memo))
	for res in ContentLoader.load_dir(base.rarities_dir, Rarity):
		design.rarities.append(deep_copy(res, memo))
	design.player = deep_copy(base.player, memo) as PlayerConfig
	_list_missing(design.classes, design.player.classes)
	_list_missing(design.weapons, design.player.weapons)
	for listed_class in design.classes:
		_list_missing(design.moves, listed_class.moves)
	for listed_weapon in design.weapons:
		_list_missing(design.abilities, listed_weapon.abilities)
	design.version = VERSION
	for res in ContentLoader.load_dir(base.tiles_dir, TileDef):
		design.tiles.append(deep_copy(res, memo))
	for res in ContentLoader.load_dir(base.enemies_dir, EnemyDef):
		design.enemies.append(deep_copy(res, memo))
	design.boss_plan = base.boss_plan.duplicate()
	design.floor_symbol = base.default_tile_symbol
	design.player_symbol = base.player_symbol
	design.set_room_text(FileAccess.get_file_as_string(base.room_file))
	return design


static func _list_missing(list: Array, used: Array) -> void:
	for item: Resource in used:
		if item != null and not list.has(item):
			list.append(item)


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
static func load_saved(path: String, base: GameConfig) -> Design:
	if not FileAccess.file_exists(path):
		return null
	var design := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Design
	if design == null or design.player == null:
		push_warning("Sandbox: %s could not be used, starting from the defaults" % path)
		return null
	design.moves_limit_pools = base.rules.moves_limit_pools
	design.upgrade(base)
	if not design.is_usable():
		push_warning("Sandbox: %s could not be used, starting from the defaults" % path)
		return null
	design._drop_deleted_abilities_from_pickups()
	return design


## Brings a design saved by an older version up to date, keeping every edit.
## Before version 2 there were no move types: such a design gets the default
## ones and a player who can step, as before. (Its ability patterns, stored
## as directions, are converted by AbilityDef itself.)
## Before version 3 the player owned moves directly: they become a class.
## Before version 4 there were no weapons: the default ones are added.
## Before version 5 the player could have abilities without a weapon: they
## become a weapon the player carries.
## Before version 6 there were no rarities: the default ones are added, with
## the default weapons that are new, and weapons known by id get their
## default rarity.
## Before version 7 every design played its own room: it keeps doing so.
## Its enemies had no threat: those known by id get their default one.
## Before version 8 enemies stood still until they noticed the player: those
## known by id get their default idle pattern, and the default enemy types
## the design lacks are added where their symbol is free.
## Before version 9 there was no boss plan: the design gets the default one.
## (Its boss, marked `boss_room_only`, becomes a mini boss by itself, see
## EnemyDef.)
## Before version 10 there was no main boss: the default enemy and tile types
## the design lacks (the Death Belladonna, the abyss of its chamber) are added
## where their symbol is free, and the design gets the default boss plan.
func upgrade(base: GameConfig) -> void:
	if version >= VERSION:
		return
	if version < 2:
		if moves.is_empty():
			for res in ContentLoader.load_dir(base.moves_dir, MoveDef):
				moves.append(deep_copy(res))
		var step := move_by_id(&"step")
		if step == null:
			step = MoveDef.step()
			moves.insert(0, step)
		if player.moves.is_empty():
			player.moves = [step] as Array[MoveDef]
	if version < 3:
		_adopt_defaults(base.classes_dir, ClassDef, classes, &"moves", moves)
		var owned_class := _class_with_moves(player.moves)
		if owned_class == null:
			owned_class = ClassDef.new()
			owned_class.id = free_class_id()
			owned_class.display_name = UPGRADED_CLASS_NAME
			owned_class.moves = player.moves.duplicate()
			classes.append(owned_class)
		player.classes = [owned_class] as Array[ClassDef]
		player.moves.clear()
	if version < 4:
		_adopt_defaults(base.weapons_dir, WeaponDef, weapons, &"abilities", abilities)
	if version < 5 and not player.starting_abilities.is_empty():
		var loose := _weapon_with_abilities(player.starting_abilities)
		if loose == null:
			loose = WeaponDef.new()
			loose.id = free_weapon_id()
			loose.display_name = UPGRADED_WEAPON_NAME
			loose.abilities = player.starting_abilities.duplicate()
			weapons.append(loose)
		if not has_weapon(loose):
			player.weapons.append(loose)
			player.max_weapons = maxi(player.max_weapons, player.weapons.size())
		player.starting_abilities.clear()
	if version < 6:
		for res in ContentLoader.load_dir(base.rarities_dir, Rarity):
			if rarity_by_id(res.id) == null:
				rarities.append(deep_copy(res))
		_adopt_defaults(base.weapons_dir, WeaponDef, weapons, &"abilities", abilities)
		for res in ContentLoader.load_dir(base.weapons_dir, WeaponDef):
			weapon_by_id(res.id).rarity = res.rarity
	if version < 7:
		generated_rooms = false
		for res in ContentLoader.load_dir(base.enemies_dir, EnemyDef):
			var own := _by_id(enemies, res.id) as EnemyDef
			if own != null:
				own.threat = res.threat
				own.boss = res.boss
	if version < 8:
		for res in ContentLoader.load_dir(base.enemies_dir, EnemyDef):
			var shipped := res as EnemyDef
			var own := _by_id(enemies, shipped.id) as EnemyDef
			if own != null:
				own.idle = deep_copy(shipped.idle) as EnemyBehavior
			elif _symbol_free(shipped.symbol):
				enemies.append(deep_copy(shipped))
		for tile in tiles:
			if tile != null and tile.is_exit():
				tile.enemies_avoid = true
	if version < 9:
		boss_plan = base.boss_plan.duplicate()
	if version < 10:
		for res in ContentLoader.load_dir(base.tiles_dir, TileDef):
			if _by_id(tiles, res.id) == null and _symbol_free(res.symbol):
				tiles.append(deep_copy(res))
		for res in ContentLoader.load_dir(base.enemies_dir, EnemyDef):
			if _by_id(enemies, res.id) == null and _symbol_free(res.symbol):
				enemies.append(deep_copy(res))
		boss_plan = base.boss_plan.duplicate()
	version = VERSION


func _weapon_with_abilities(wanted: Array[AbilityDef]) -> WeaponDef:
	for candidate in weapons:
		if candidate.abilities == wanted:
			return candidate
	return null


## Adds the default groups (classes, weapons) of `dir_path` to `groups`.
## Their parts (moves, abilities) are this design's own where it has one of
## the same id; the others are added to `parts`.
func _adopt_defaults(dir_path: String, type: Script, groups: Array, parts_property: StringName, parts: Array) -> void:
	for res in ContentLoader.load_dir(dir_path, type):
		if _by_id(groups, res.get(&"id")) != null:
			continue
		var adopted := deep_copy(res)
		var adopted_parts: Array = adopted.get(parts_property)
		for i in adopted_parts.size():
			var own := _by_id(parts, adopted_parts[i].id)
			if own == null:
				parts.append(adopted_parts[i])
			else:
				adopted_parts[i] = own
		groups.append(adopted)


func _class_with_moves(wanted: Array[MoveDef]) -> ClassDef:
	for candidate in classes:
		var has_move_of_candidate := func(move: MoveDef) -> bool: return candidate.moves.has(move)
		if candidate.moves.size() == wanted.size() and wanted.all(has_move_of_candidate):
			return candidate
	return null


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
	if moves.has(null) or classes.has(null) or player.classes.has(null):
		return false
	if weapons.has(null) or player.weapons.has(null) or rarities.has(null):
		return false
	return (classes.all(func(listed: ClassDef) -> bool: return not listed.moves.has(null))
			and weapons.all(func(listed: WeaponDef) -> bool: return not listed.abilities.has(null)))


## The configuration a Game runs this design with. `base` supplies the rules.
func make_config(base: GameConfig) -> GameConfig:
	var config: GameConfig = base.duplicate()
	config.rules = base.rules.duplicate()
	apply_testing_aids(config.rules, base.rules)
	config.player = player
	config.boss_plan = boss_plan.duplicate()
	return config


## The boss the plan names for room `number` (counted from 1), among this
## design's enemies; null for none and for a random entry (see plan_entry()).
func planned_boss(number: int) -> EnemyDef:
	var entry := plan_entry(number)
	if entry == &"" or entry.begins_with("@"):
		return null
	return _by_id(enemies, entry) as EnemyDef


## The plan's entry for room `number`: an enemy id, RoomContext.RANDOM_MINI,
## RoomContext.RANDOM_MAIN or empty.
func plan_entry(number: int) -> StringName:
	return boss_plan[number - 1] if number >= 1 and number <= boss_plan.size() else &""


func set_plan_entry(number: int, entry: StringName) -> void:
	if number < 1:
		return
	while boss_plan.size() < number:
		boss_plan.append(&"")
	boss_plan[number - 1] = entry


## Puts `enemy` (null for none) into the plan for room `number`, growing the
## plan as needed.
func set_planned_boss(number: int, enemy: EnemyDef) -> void:
	set_plan_entry(number, enemy.id if enemy != null else &"")


func bosses() -> Array[EnemyDef]:
	var out: Array[EnemyDef] = []
	for enemy in enemies:
		if enemy != null and enemy.is_boss():
			out.append(enemy)
	return out
## The design's own content. Items are not part of a design.
func make_content(base: GameConfig) -> GameContent:
	var content := GameContent.from_folders(base)
	content.tiles = tiles
	content.enemies = enemies
	content.weapons = weapons
	content.rarities = rarities
	return content


## Every room of the game is `room`; with "" the rooms come from `base`.
func make_game(base: GameConfig, room := room_text()) -> Game:
	return Game.new(make_config(base), room, make_content(base))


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
	var out := RoomLoader.parse_rows(text)
	var widest := 0
	for row in out:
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


func _symbol_free(symbol: String) -> bool:
	return symbol != player_symbol and tile_by_symbol(symbol) == null and enemy_by_symbol(symbol) == null


func _write(pos: Vector2i, symbol: String) -> void:
	var row := rows[pos.y]
	rows[pos.y] = row.substr(0, pos.x) + symbol + row.substr(pos.x + 1)


# --- Abilities ---------------------------------------------------------------

## True if a weapon the player carries has the ability.
func player_has_ability(ability: AbilityDef) -> bool:
	return player.weapons.any(func(carried: WeaponDef) -> bool: return carried.abilities.has(ability))


func weapons_with(ability: AbilityDef) -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for listed in weapons:
		if listed.abilities.has(ability):
			out.append(listed)
	return out


func add_ability(ability: AbilityDef, to_weapons: Array[WeaponDef] = []) -> void:
	abilities.append(ability)
	for weapon in to_weapons:
		set_weapon_ability(weapon, ability, true)


func remove_ability(ability: AbilityDef) -> void:
	for listed in weapons:
		listed.abilities.erase(ability)
	abilities.erase(ability)
	_drop_deleted_abilities_from_pickups()


func _drop_deleted_abilities_from_pickups() -> void:
	for tile in tiles:
		for effect in tile.on_enter:
			if effect is TilePickupEffect:
				effect.options = effect.options.filter(func(option: ChoiceOption) -> bool:
					return not option is GainAbilityOption or abilities.has(option.ability))


## An id no ability of this design uses yet, e.g. &"custom_3".
func free_ability_id(prefix := "custom") -> StringName:
	return _free_id(abilities, prefix)


# --- Moves -------------------------------------------------------------------

## True if one of the player's classes has the move.
func has_move(move: MoveDef) -> bool:
	return player.move_list().has(move)


func add_move(move: MoveDef) -> void:
	moves.append(move)


func remove_move(move: MoveDef) -> void:
	for listed in classes:
		listed.moves.erase(move)
	moves.erase(move)


func move_by_id(id: StringName) -> MoveDef:
	return _by_id(moves, id)


## An id no move of this design uses yet, e.g. &"move_2".
func free_move_id(prefix := "move") -> StringName:
	return _free_id(moves, prefix)


## Every offset the player's moves offer (as written in the data, y up).
func player_move_offsets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for move in player.move_list():
		out.append_array(move.offsets)
	return out


func player_can_move_by(offset: Vector2i) -> bool:
	return player_move_offsets().has(offset)


# --- Classes -----------------------------------------------------------------

func has_class(player_class: ClassDef) -> bool:
	return player.classes.has(player_class)


func can_take_class() -> bool:
	return player.classes.size() < player.max_classes


## The player's classes keep the order of the class list. Returns false if
## the player already has `player.max_classes`.
func set_class(player_class: ClassDef, owned: bool) -> bool:
	if owned and not has_class(player_class) and not can_take_class():
		return false
	player.classes.assign(_toggled(player_class, owned, player.classes, classes))
	return true


func add_class(player_class: ClassDef) -> void:
	classes.append(player_class)


func remove_class(player_class: ClassDef) -> void:
	set_class(player_class, false)
	classes.erase(player_class)


## A class's moves keep the order of the move list.
func set_class_move(player_class: ClassDef, move: MoveDef, included: bool) -> void:
	player_class.moves.assign(_toggled(move, included, player_class.moves, moves))


func class_by_id(id: StringName) -> ClassDef:
	return _by_id(classes, id)


func free_class_id(prefix := "class") -> StringName:
	return _free_id(classes, prefix)


# --- Weapons -----------------------------------------------------------------

func has_weapon(weapon: WeaponDef) -> bool:
	return player.weapons.has(weapon)


## The player's weapons keep the order they were taken in. With no room left,
## taking one drops the longest carried, as picking one up in the game does.
func set_weapon(weapon: WeaponDef, carried: bool) -> void:
	if not carried:
		player.weapons.erase(weapon)
	elif not has_weapon(weapon):
		while player.weapons.size() >= maxi(1, player.max_weapons):
			player.weapons.remove_at(0)
		player.weapons.append(weapon)


func add_weapon(weapon: WeaponDef) -> void:
	weapons.append(weapon)


func remove_weapon(weapon: WeaponDef) -> void:
	set_weapon(weapon, false)
	weapons.erase(weapon)


## A weapon's abilities keep the order of the ability list.
func set_weapon_ability(weapon: WeaponDef, ability: AbilityDef, included: bool) -> void:
	weapon.abilities.assign(_toggled(ability, included, weapon.abilities, abilities))


func weapon_by_id(id: StringName) -> WeaponDef:
	return _by_id(weapons, id)


func free_weapon_id(prefix := "weapon") -> StringName:
	return _free_id(weapons, prefix)


func rarity_by_id(id: StringName) -> Rarity:
	return _by_id(rarities, id)


func rollable_weapons() -> Array[WeaponDef]:
	var offered := player_move_offsets()
	var out: Array[WeaponDef] = []
	for listed in weapons:
		if not has_weapon(listed) and (not moves_limit_pools or listed.is_walkable_with(offered)):
			out.append(listed)
	return out


func weapon_roll_chances() -> Dictionary:
	return WeaponPool.chances(rollable_weapons(), rarities)


func roll_weapon(rng: RandomNumberGenerator) -> WeaponDef:
	return WeaponPool.roll(rollable_weapons(), rarities, rng)


static func _by_id(list: Array, id: StringName) -> Resource:
	for item: Resource in list:
		if item != null and item.get(&"id") == id:
			return item
	return null


## `subset` with `member` switched in or out, in the order of `all`.
static func _toggled(member: Variant, included: bool, subset: Array, all: Array) -> Array:
	return all.filter(func(item: Variant) -> bool:
		return included if item == member else subset.has(item))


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

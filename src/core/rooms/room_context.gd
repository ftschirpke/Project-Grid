class_name RoomContext
extends RefCounted

const RUN_SEED_FACTOR := 1000003
const ROOM_NUMBER_FACTOR := 7919
const ATTEMPT_FACTOR := 104729
const SEED_MASK := 0x7FFFFFFF
const BOSS_PICK_SALT := 7
## Boss plan entries that pick a boss of that kind at random for each run.
const RANDOM_MINI := &"@mini"
const RANDOM_MAIN := &"@main"

var run_seed := 0
var room_number := 1
var is_last_room := false
var tile_types: Array[TileDef] = []
var enemy_types: Array[EnemyDef] = []
var config: GameConfig
## The boss the run's plan puts into this room, or null.
var boss: EnemyDef


static func make(game_config: GameConfig, tiles: Array[TileDef], enemies: Array[EnemyDef], seed_of_run: int, number := 1, last_room := false) -> RoomContext:
	var context := RoomContext.new()
	context.config = game_config
	context.tile_types = tiles
	context.enemy_types = enemies
	context.run_seed = seed_of_run
	context.room_number = number
	context.is_last_room = last_room
	context.boss = planned_boss(game_config, enemies, number, seed_of_run)
	return context


## The boss `config.boss_plan` names for room `number` (counted from 1), found
## among `enemies` by id. RANDOM_MINI and RANDOM_MAIN pick a boss of that kind
## from the run's seed, one the run has not met yet while there are others.
## Null for no entry, an empty entry or an unknown id.
static func planned_boss(game_config: GameConfig, enemies: Array[EnemyDef], number: int, run_seed := 0) -> EnemyDef:
	if game_config == null or number < 1 or number > game_config.boss_plan.size():
		return null
	var met: Array[EnemyDef] = []
	var boss: EnemyDef = null
	for room in range(1, number + 1):
		boss = _resolve(game_config.boss_plan[room - 1], enemies, room, run_seed, met)
		if boss != null:
			met.append(boss)
	return boss


static func _resolve(id: StringName, enemies: Array[EnemyDef], number: int, run_seed: int, met: Array[EnemyDef]) -> EnemyDef:
	if id == &"":
		return null
	if id == RANDOM_MINI or id == RANDOM_MAIN:
		var kind := EnemyDef.BossKind.MINI if id == RANDOM_MINI else EnemyDef.BossKind.MAIN
		var of_kind := enemies.filter(func(e: EnemyDef) -> bool: return e != null and e.boss == kind)
		if of_kind.is_empty():
			return null
		var fresh := of_kind.filter(func(e: EnemyDef) -> bool: return not met.has(e))
		var pool := fresh if not fresh.is_empty() else of_kind
		var rng := RandomNumberGenerator.new()
		rng.seed = (run_seed * RUN_SEED_FACTOR + number * ROOM_NUMBER_FACTOR + BOSS_PICK_SALT) & SEED_MASK
		return pool[rng.randi_range(0, pool.size() - 1)]
	for enemy in enemies:
		if enemy != null and enemy.id == id:
			return enemy
	push_warning("RoomContext: the boss plan names %s for room %d, but no enemy type has that id" % [id, number])
	return null


func room_seed(attempt := 0) -> int:
	return (run_seed * RUN_SEED_FACTOR + room_number * ROOM_NUMBER_FACTOR + attempt * ATTEMPT_FACTOR) & SEED_MASK


func tile_symbol(id: StringName) -> String:
	for tile in tile_types:
		if tile != null and tile.id == id:
			return tile.symbol
	return ""


func enemy_by_symbol(symbol: String) -> EnemyDef:
	for enemy in enemy_types:
		if enemy != null and enemy.symbol == symbol:
			return enemy
	return null

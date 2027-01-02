class_name RoomContext
extends RefCounted

const RUN_SEED_FACTOR := 1000003
const ROOM_NUMBER_FACTOR := 7919
const ATTEMPT_FACTOR := 104729
const SEED_MASK := 0x7FFFFFFF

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
	context.boss = planned_boss(game_config, enemies, number)
	return context


## The boss `config.boss_plan` names for room `number` (counted from 1), found
## among `enemies` by id. Null for no entry, an empty entry or an unknown id.
static func planned_boss(game_config: GameConfig, enemies: Array[EnemyDef], number: int) -> EnemyDef:
	if game_config == null or number < 1 or number > game_config.boss_plan.size():
		return null
	var id := game_config.boss_plan[number - 1]
	if id == &"":
		return null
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

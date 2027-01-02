class_name RoomContext
extends RefCounted

const RUN_SEED_FACTOR := 1000003
const ROOM_NUMBER_FACTOR := 7919
const ATTEMPT_FACTOR := 104729
const SEED_MASK := 0x7FFFFFFF

var run_seed := 0
var room_number := 1
var is_last_room := false
var content: GameContent
var config: GameConfig


static func make(game_config: GameConfig, game_content: GameContent, seed_of_run: int, number := 1, last_room := false) -> RoomContext:
	var context := RoomContext.new()
	context.config = game_config
	context.content = game_content
	context.run_seed = seed_of_run
	context.room_number = number
	context.is_last_room = last_room
	return context


func room_seed(attempt := 0) -> int:
	return (run_seed * RUN_SEED_FACTOR + room_number * ROOM_NUMBER_FACTOR + attempt * ATTEMPT_FACTOR) & SEED_MASK


func tile_symbol(id: StringName) -> String:
	for tile in content.tiles:
		if tile != null and tile.id == id:
			return tile.symbol
	return ""


func enemy_by_symbol(symbol: String) -> EnemyDef:
	for enemy in content.enemies:
		if enemy != null and enemy.symbol == symbol:
			return enemy
	return null

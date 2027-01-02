class_name GameConfig
extends Resource
## Root configuration: points at everything a run needs. See data/game.tres.

@export var rules: GameRules
@export var player: PlayerConfig
## Offered after each cleared room except the last of a run. None: no rewards.
@export var rewards: RewardTable
## Enemy id of the boss of each room of a run, room 1 first; an empty entry
## (or none) means no boss. Used by generated rooms.
@export var boss_plan: Array[StringName] = []
@export_file("*.txt") var room_file := "res://data/rooms/room_01.txt"
@export var room_source: RoomSource
## Every TileDef / EnemyDef resource in these folders is loaded automatically
## and placed in rooms through its `symbol`.
## Every AbilityDef in this folder is listed in the sandbox's ability editor.
@export_dir var abilities_dir := "res://data/abilities"
## Every MoveDef in this folder is listed in the sandbox's move editor.
@export_dir var moves_dir := "res://data/moves"
@export_dir var weapons_dir := "res://data/weapons"
@export_dir var rarities_dir := "res://data/rarities"
@export_dir var classes_dir := "res://data/classes"
@export_dir var tiles_dir := "res://data/tiles"
@export_dir var enemies_dir := "res://data/enemies"
## Every ItemDef in this folder can be offered as a reward.
@export_dir var items_dir := "res://data/items"
## Tile placed under the player start, under enemies and for unknown symbols.
@export var default_tile_symbol := "."
@export var player_symbol := "P"
## 0 picks a different seed on every run.
@export var random_seed := 0

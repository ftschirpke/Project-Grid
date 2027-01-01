extends RefCounted
## Base of the rules tests: every file in tests/rules extends it, and every
## method of such a file that starts with test_ is one test.

const U := Grid.Dir.UP
const R := Grid.Dir.RIGHT
const D := Grid.Dir.DOWN
const L := Grid.Dir.LEFT
const HIDEOUT_ROOM := """
P#.......
##.......
.........
.........
"""

var current_test := ""
var checks := 0
var failures := 0
var _shipped: GameConfig
var _base: GameConfig
var _tiles: Array[TileDef] = []
var _enemies: Array[EnemyDef] = []


func _init() -> void:
	_shipped = load("res://data/game.tres")
	_base = _shipped.duplicate()
	_base.room_source = null
	_tiles.assign(ContentLoader.load_dir(_shipped.tiles_dir, TileDef))
	_enemies.assign(ContentLoader.load_dir(_shipped.enemies_dir, EnemyDef))


func check(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL  %s: %s" % [current_test, what])


func eq(actual: Variant, expected: Variant, what: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [what, expected, actual])


## Game on an inline room, with optional rule overrides.
func make(room: String, overrides: Dictionary = {}) -> Game:
	var cfg: GameConfig = _base.duplicate()
	cfg.rules = _base.rules.duplicate()
	cfg.random_seed = 1
	for key in overrides:
		cfg.rules.set(key, overrides[key])
	return Game.new(cfg, room)


## One move per turn and the original L-strike and loop: the engine tests
## below were written for that setup and still cover the shared mechanics.
func classic(room: String, overrides: Dictionary = {}) -> Game:
	var o := overrides.duplicate()
	o["player_moves_per_turn"] = 1
	var game := make(room, o)
	var list: Array[AbilityDef] = []
	for path in ["res://data/abilities/l_strike.tres", "res://data/abilities/loop.tres"]:
		list.append((load(path) as AbilityDef).instantiate())
	game.state.abilities = list
	return game


## Directions as an ability pattern (offsets as in the data files, y up).
func pat(dirs: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir: int in dirs:
		out.append(Grid.design_to_grid(Grid.vec(dir)))
	return out


## Directions as a move history (grid offsets, y down).
func hist(dirs: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir: int in dirs:
		out.append(Grid.vec(dir))
	return out


func moves(game: Game, sequence: String) -> void:
	for c in sequence:
		game.try_move("URDL".find(c))


## Records ability names per history length, e.g. {2: ["L-Strike"]}.
func record_abilities(game: Game) -> Dictionary:
	var fired := {}
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"ability_fired":
			var key := game.state.history.size()
			if not fired.has(key):
				fired[key] = []
			fired[key].append(data.ability.display_name))
	return fired


const OPEN_ROOM := """
.....
.....
.....
.P...
.....
"""
const NO_KILL_WIN := {"win_on_all_enemies_dead": false}


## One move per turn, no abilities, and a player who can stand still: only
## the enemies act. The player of HIDEOUT_ROOM is walled in where no enemy
## sees them.
func quiet(room: String, overrides: Dictionary = {}) -> Game:
	var o := overrides.duplicate()
	o["win_on_all_enemies_dead"] = false
	var game := classic(room, o)
	var none: Array[AbilityDef] = []
	game.state.abilities = none
	give(game, ["stay"])
	return game


func stand_still(game: Game, turns := 1) -> void:
	for i in turns:
		game.try_offset(Vector2i.ZERO)


## Adds move types from data/moves to the player of a running game.
func give(game: Game, ids: Array) -> void:
	for id: String in ids:
		game.state.moves.append(load("res://data/moves/%s.tres" % id) as MoveDef)


func rarity(id: StringName, roll_weight: float) -> Rarity:
	var out := Rarity.new()
	out.id = id
	out.roll_weight = roll_weight
	return out


func item(effect: ItemEffect, id := &"test_item") -> ItemDef:
	var def := ItemDef.new()
	def.id = id
	def.display_name = "Test Item"
	def.effects = [effect] as Array[ItemEffect]
	return def


func max_health(amount: int) -> MaxHealthEffect:
	var effect := MaxHealthEffect.new()
	effect.amount = amount
	return effect


func shield(amount: int) -> ShieldEffect:
	var effect := ShieldEffect.new()
	effect.amount = amount
	return effect


func usable(kind: ItemDef.Kind, effect: ItemEffect, id := &"usable", cooldown := 0) -> ItemDef:
	var def := item(effect, id)
	def.kind = kind
	def.cooldown = cooldown
	return def


func heal(amount: int) -> HealEffect:
	var effect := HealEffect.new()
	effect.amount = amount
	return effect

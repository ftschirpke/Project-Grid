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

const MOVES_PER_TURN := 2
const SLOW_COST := 2
const HAZARD_DAMAGE := 1
const CONSUMABLE_SLOTS := 3


## Carries out its planned actions one by one, whatever the player does.
class Scripted extends EnemyBehavior:
	var plan: Array[UnitAction] = []

	func decide(_unit: Unit, _state: GameState) -> UnitAction:
		return null if plan.is_empty() else plan.pop_front()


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
	_base.rules = _shipped.rules.duplicate()
	_base.rules.player_moves_per_turn = MOVES_PER_TURN
	_base.rules.consumable_slots = CONSUMABLE_SLOTS
	_tiles.assign(ContentLoader.load_dir(_shipped.tiles_dir, TileDef).map(_with_test_numbers))
	_enemies.assign(ContentLoader.load_dir(_shipped.enemies_dir, EnemyDef))


## Balance changes in data/ must not break tests of the mechanics.
func _with_test_numbers(shipped: TileDef) -> TileDef:
	var tile: TileDef = shipped.duplicate(true)
	if tile.id == &"slow":
		tile.move_cost = SLOW_COST
	elif tile.id == &"hazard":
		(tile.on_end_step[0] as TileDamageEffect).amount = HAZARD_DAMAGE
	return tile


func check(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL  %s: %s" % [current_test, what])


func eq(actual: Variant, expected: Variant, what: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [what, expected, actual])


## The one place that knows how own content gets into a game.
func build_game(cfg: GameConfig, room: String, tiles := _tiles, enemies := _enemies, pools: Dictionary = {}) -> Game:
	return Game.new(cfg, room, own_content(tiles, enemies, pools))


## Shipped content, except for the lists given. `pools` maps the names of
## further lists of GameContent to their content.
func own_content(tiles: Array[TileDef], enemies: Array[EnemyDef], pools: Dictionary = {}) -> GameContent:
	var content := GameContent.from_folders(_base)
	content.tiles = tiles
	content.enemies = enemies
	for pool: String in pools:
		content.set(pool, pools[pool])
	return content


## Game on an inline room, with optional rule overrides.
func make(room: String, overrides: Dictionary = {}) -> Game:
	var cfg: GameConfig = _base.duplicate()
	cfg.rules = _base.rules.duplicate()
	cfg.random_seed = 1
	for key in overrides:
		cfg.rules.set(key, overrides[key])
	return build_game(cfg, room)


## One move per turn and the original L-strike and loop: the engine tests
## below were written for that setup and still cover the shared mechanics.
func classic(room: String, overrides: Dictionary = {}) -> Game:
	var o := overrides.duplicate()
	o["player_moves_per_turn"] = 1
	var game := make(room, o)
	var list: Array[AbilityDef] = []
	for path in ["res://data/abilities/l_strike.tres", "res://data/abilities/loop.tres"]:
		list.append((load(path) as AbilityDef).instantiate())
	arm(game, list)
	return game


## Swaps what the player carries for one weapon with these abilities.
func arm(game: Game, abilities: Array[AbilityDef]) -> void:
	var weapon := WeaponDef.new()
	weapon.abilities = abilities
	game.state.loadout.max_weapons = 1
	game.state.equip(weapon)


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
			var key := game.state.history.moves.size()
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
	arm(game, [] as Array[AbilityDef])
	give(game, ["stay"])
	return game


func stand_still(game: Game, turns := 1) -> void:
	for i in turns:
		game.try_offset(Vector2i.ZERO)


## Adds move types from data/moves to the player of a running game.
func give(game: Game, ids: Array) -> void:
	for id: String in ids:
		game.state.loadout.moves.append(load("res://data/moves/%s.tres" % id) as MoveDef)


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


func damage(amount: int) -> DamageEffect:
	var effect := DamageEffect.new()
	effect.amount = amount
	return effect


func tile(id: StringName) -> TileDef:
	return _tiles.filter(func(def: TileDef) -> bool: return def.id == id)[0]


func scripted(unit: Unit, plan: Array, health := 1) -> Unit:
	var script := Scripted.new()
	script.plan.assign(plan)
	unit.def = EnemyDef.new()
	unit.def.idle = script
	unit.max_hp = health
	unit.hp = health
	return unit


func walk(target: Vector2i) -> UnitAction:
	return UnitActions.Move.new(target)


func record_events(game: Game, wanted: StringName) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == wanted:
			seen.append(data))
	return seen


func walk_to_exit(game: Game) -> void:
	for i in game.state.width:
		if game.state.status == GameState.Status.PLAYING:
			game.try_offset(Vector2i.RIGHT)
	check(game.state.status == GameState.Status.WON, "the exit is reached")

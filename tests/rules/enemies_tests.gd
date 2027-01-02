extends "res://tests/rules_test.gd"

const STURDY := 50
const FAR := 30.0
const BLIND := 0.0
const FENCE := "%"
const GLASS := "="
const CORNER_POCKET := """
.#####
.#####
P....e
"""
const OPEN_FIELD := """
.........
.........
.........
.........
....P....
.........
.........
.........
.........
"""


func enemy_type(behavior: EnemyBehavior, idle: EnemyBehavior = null, symbol := "e") -> EnemyDef:
	var def := EnemyDef.new()
	def.id = StringName("test_" + symbol)
	def.symbol = symbol
	def.max_health = STURDY
	def.sight_range = FAR
	def.pursuit_steps = 9
	def.behavior = behavior
	def.idle = idle
	return def


func idler(idle: EnemyBehavior) -> EnemyDef:
	var def := enemy_type(null, idle)
	def.sight_range = BLIND
	return def


## Stops movement, but not sight; glass also stops projectiles.
func see_through(symbol: String, blocks_projectiles: bool) -> TileDef:
	var tile := TileDef.new()
	tile.id = StringName("see_through_" + symbol)
	tile.symbol = symbol
	tile.blocks_movement = true
	tile.blocks_projectiles = blocks_projectiles
	return tile


## Room with own enemy types, an unarmed player who can stand still, and one
## move per turn.
func arena(room: String, types: Array[EnemyDef], overrides: Dictionary = {}, weapons: Array[WeaponDef] = []) -> Game:
	var cfg: GameConfig = _base.duplicate()
	cfg.random_seed = 1
	cfg.rules = _base.rules.duplicate()
	cfg.rules.player_moves_per_turn = 1
	cfg.rules.win_on_all_enemies_dead = false
	cfg.rules.terrain_affects_enemies = true
	for key in overrides:
		cfg.rules.set(key, overrides[key])
	cfg.player = _base.player.duplicate()
	cfg.player.max_health = STURDY
	cfg.player.vision_radius = FAR
	cfg.player.weapons = weapons
	var tiles := _tiles.duplicate()
	tiles.append_array([see_through(FENCE, false), see_through(GLASS, true)])
	var game := build_game(cfg, room, tiles, types)
	give(game, ["stay"])
	return game


func melee(damage := 1, attack_after_move := false) -> ChaseBehavior:
	var behavior := ChaseBehavior.new()
	behavior.damage = damage
	behavior.attack_after_move = attack_after_move
	return behavior


func ranged(behavior: TurretBehavior, max_range: int, fire_interval: int, speed := 1, damage := 1) -> TurretBehavior:
	behavior.max_range = max_range
	behavior.fire_interval = fire_interval
	behavior.projectile_speed = speed
	behavior.projectile_damage = damage
	return behavior


func guard(strike_reach: int, engage_distance: int, hold_distance: int, leash: int) -> GuardBehavior:
	var behavior := GuardBehavior.new()
	behavior.damage = 2
	behavior.strike_reach = strike_reach
	behavior.engage_distance = engage_distance
	behavior.hold_distance = hold_distance
	behavior.leash = leash
	return behavior


func slammer(slam_radius: int, slam_range: int, base: EnemyBehavior = null) -> BossBehavior:
	var behavior := BossBehavior.new()
	behavior.base = base
	behavior.slam_interval = 2
	behavior.slam_radius = slam_radius
	behavior.slam_range = slam_range
	behavior.slam_damage = 5
	return behavior


func wounds(unit: Unit) -> int:
	return STURDY - unit.hp


## Where the enemy stands after each of `turns` turns of a waiting player.
func watch(game: Game, turns: int, enemy := 0) -> Array[Vector2i]:
	var walked: Array[Vector2i] = []
	for i in turns:
		stand_still(game)
		walked.append(game.state.enemies[enemy].pos)
	return walked


func columns(walked: Array[Vector2i]) -> Array:
	var out := {}
	for pos in walked:
		out[pos.x] = true
	var sorted := out.keys()
	sorted.sort()
	return sorted


func count_events(game: Game, wanted: StringName) -> Array:
	var turns := []
	game.state.event.connect(func(type: StringName, _data: Dictionary) -> void:
		if type == wanted:
			turns.append(game.state.history.turn_count))
	return turns


# --- melee -------------------------------------------------------------------

func test_melee_strikes_adjacent_player_instead_of_moving() -> void:
	var game := arena("Pe", [enemy_type(melee(3))])
	var struck := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"attack":
			struck.append_array(data.tiles))
	stand_still(game)
	eq(struck, [Vector2i(0, 0)], "the attack is announced on the player's tile")
	eq([wounds(game.state.player), game.state.enemies[0].pos], [3, Vector2i(1, 0)], "strikes from its tile")
	var diagonal := arena("P.\n.e", [enemy_type(melee(3))])
	stand_still(diagonal)
	eq(wounds(diagonal.state.player), 0, "diagonal is not adjacent")
	eq(Grid.manhattan(diagonal.state.enemies[0].pos, Vector2i.ZERO), 1, "it steps beside the player first")


func test_melee_walks_around_walls() -> void:
	var game := arena("P%e\n.%.\n...", [enemy_type(melee())])
	eq(watch(game, 5), [Vector2i(2, 1), Vector2i(2, 2), Vector2i(1, 2), Vector2i(0, 2), Vector2i(0, 1)] as Array[Vector2i], "the single way round")
	eq(wounds(game.state.player), 0, "no strike on the way")
	stand_still(game)
	eq(wounds(game.state.player), 1, "then it strikes")


# --- terrain -----------------------------------------------------------------

func test_enemy_walks_around_hazard() -> void:
	var room := "P^e\n..."
	var game := arena(room, [enemy_type(melee())])
	var enemy := game.state.enemies[0]
	eq(watch(game, 3), [Vector2i(2, 1), Vector2i(1, 1), Vector2i(0, 1)] as Array[Vector2i], "three steps instead of one")
	eq(wounds(enemy), 0, "unharmed")
	var reckless := melee()
	reckless.avoid_hazards = false
	var straight := arena(room, [enemy_type(reckless)])
	stand_still(straight)
	eq(straight.state.enemies[0].pos, Vector2i(1, 0), "a type that ignores hazards walks straight")
	var harmless := arena(room, [enemy_type(melee())], {"terrain_affects_enemies": false})
	stand_still(harmless)
	eq([harmless.state.enemies[0].pos, wounds(harmless.state.enemies[0])], [Vector2i(1, 0), 0], "so does every enemy that terrain cannot harm")


func test_enemy_crosses_hazard_without_another_way() -> void:
	var game := arena("P^e", [enemy_type(melee())])
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(1, 0), "the only way leads over it")


# --- several enemies ---------------------------------------------------------

func test_enemies_decide_from_the_same_board() -> void:
	var game := arena("P...ee", [enemy_type(melee())])
	var places := func() -> Array: return game.state.enemies.map(func(e: Unit) -> int: return e.pos.x)
	stand_still(game)
	eq(places.call(), [3, 5], "the second saw the tile ahead still taken")
	stand_still(game)
	eq(places.call(), [2, 4], "a turn later it follows")


func test_crowd_never_shares_a_tile() -> void:
	var types: Array[EnemyDef] = [enemy_type(melee()), enemy_type(ranged(ShootBehavior.new(), 3, 2), null, "s"), enemy_type(ranged(KiteBehavior.new(), 4, 2), null, "k")]
	var game := arena("e.s.e.k\n.......\ns.%.%.e\n...P...\ne.%.%.s\n.......\nk.e.s.e", types)
	var shared := 0
	var moved := 0
	var before := {}
	for c in "URDDLLUURRDDLURD":
		moves(game, c)
		var taken := {}
		for unit in game.state.all_units():
			if taken.has(unit.pos):
				shared += 1
			if before.get(unit, unit.pos) != unit.pos:
				moved += 1
			before[unit] = unit.pos
			taken[unit.pos] = true
	check(moved > 20, "the crowd is on the move (%d)" % moved)
	eq(shared, 0, "one unit per tile at every turn end")


# --- ranged ------------------------------------------------------------------

func test_ranged_enemy_needs_a_clear_line_in_range() -> void:
	var shots_in := func(room: String) -> int:
		var game := arena(room, [enemy_type(ranged(TurretBehavior.new(), 4, 9))])
		var shots := count_events(game, &"projectile_spawned")
		stand_still(game, 2)
		return shots.size()
	eq(shots_in.call("P...e"), 1, "at its range")
	eq(shots_in.call("P....e"), 0, "one tile beyond")
	eq(shots_in.call("P.=.e"), 0, "through a tile that stops projectiles")
	eq(shots_in.call("P.%.e"), 1, "over a tile that does not")
	eq(shots_in.call("P..\n..e"), 0, "off the line")
	eq([shots_in.call("P\n.\n.\n.\ne"), shots_in.call("P\n.\n.\n.\n.\ne")], [1, 0], "the same range in a column")


func test_ranged_enemy_reloads() -> void:
	var game := arena("P.....e", [enemy_type(ranged(TurretBehavior.new(), 9, 3))])
	var shots := count_events(game, &"projectile_spawned")
	stand_still(game, 8)
	eq([shots.size(), shots[1] - shots[0], shots[2] - shots[1]], [3, 3, 3], "every third turn, the first at once")


func test_shooter_lines_up_then_fires() -> void:
	var game := arena("P...\n....\n...e", [enemy_type(ranged(ShootBehavior.new(), 6, 9))])
	stand_still(game, 2)
	eq([game.state.enemies[0].pos, game.state.projectiles.size()], [Vector2i(3, 0), 0], "two steps into the player's row")
	stand_still(game)
	eq(game.state.projectiles.size(), 1, "then it fires")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(3, 0), "stands still while it reloads")


func test_kiter_settles_at_its_distance() -> void:
	for start: Vector2i in [Vector2i(5, 5), Vector2i(3, 5), Vector2i(4, 6), Vector2i(2, 4), Vector2i(0, 0), Vector2i(8, 7)]:
		var kiter := KiteBehavior.new()
		kiter.keep_distance = 4
		var game := arena(OPEN_FIELD + "e", [enemy_type(ranged(kiter, 6, 3))])
		var unit := game.state.enemies[0]
		unit.pos = start
		stand_still(game, 4)
		var closest := STURDY
		for pos in watch(game, 8):
			closest = mini(closest, Grid.manhattan(pos, game.state.player.pos))
		eq(closest, 4, "from %s it ends up at its distance, no closer" % start)
		check(wounds(game.state.player) > 0, "and hits from there")


# --- guard -------------------------------------------------------------------

func test_guard_stands_between_player_and_exit() -> void:
	var game := arena("....E....\n.........\n.......e.\n.........\n.........\n.........\n.........\nP........", [enemy_type(guard(1, 0, 3, 9))])
	var exit := Vector2i(4, 0)
	for walk: String in ["", "RRRR", "RRRR"]:
		moves(game, walk)
		stand_still(game, 8)
		var player := game.state.player.pos
		var post := game.state.enemies[0].pos
		eq(Grid.manhattan(post, exit), 3, "three steps in front of the exit")
		eq(Grid.manhattan(player, post) + Grid.manhattan(post, exit), Grid.manhattan(player, exit), "on a shortest way of the player at %s" % player)


func test_guard_attacks_only_within_its_leash() -> void:
	var game := arena("E.e......P", [enemy_type(guard(1, 9, 1, 3))])
	eq(columns(watch(game, 8)).max(), 3, "goes for the player up to its leash")
	var loose := arena("E.e......P", [enemy_type(guard(1, 9, 1, 99))])
	stand_still(loose, 6)
	eq(loose.state.enemies[0].pos, Vector2i(8, 0), "a long leash lets it reach the player")
	var calm := arena("E.e......P", [enemy_type(guard(1, 6, 1, 99))])
	eq(columns(watch(calm, 6)), [1], "a player beyond its engage distance does not draw it out")


# --- telegraphed attack ------------------------------------------------------

func test_slam_marks_its_square_then_hits_it() -> void:
	var game := arena(".....\n.#e..\nP....\n.....\n.....", [enemy_type(slammer(1, 9))])
	var boss := game.state.enemies[0]
	stand_still(game)
	eq(boss.telegraph.size(), 0, "first counts down")
	stand_still(game)
	var marked := boss.telegraph.duplicate()
	marked.sort()
	eq(marked, [Vector2i(1, 0), Vector2i(1, 2), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2)] as Array[Vector2i], "the square around it without the wall")
	eq(game.state.threat_at(Vector2i(1, 2)), 5, "the warning tells the damage")
	moves(game, "R")
	eq([wounds(game.state.player), wounds(boss), boss.telegraph.size()], [5, 0, 0], "hits the player who walked in, not itself, and clears the warning")


func test_stun_delays_a_telegraphed_attack() -> void:
	var game := arena("Pe", [enemy_type(slammer(1, 9))])
	var boss := game.state.enemies[0]
	stand_still(game, 2)
	game.state.stun_unit(boss, 1)
	stand_still(game)
	eq([wounds(game.state.player), boss.telegraph.size()], [0, 2], "the warning stays")
	stand_still(game)
	eq([wounds(game.state.player), boss.telegraph.size()], [5, 0], "the attack follows")


# --- noticing and searching --------------------------------------------------

func test_hit_enemy_answers_in_the_same_turn() -> void:
	var lob := AbilityDef.new()
	lob.id = &"test_lob"
	lob.sequence = [Vector2i(1, 0)] as Array[Vector2i]
	lob.rotatable = false
	lob.area = [Vector2i(6, 0)] as Array[Vector2i]
	lob.effects = [DamageEffect.new()] as Array[AbilityEffect]
	var sling := WeaponDef.new()
	sling.id = &"test_sling"
	sling.abilities = [lob] as Array[AbilityDef]
	var type := enemy_type(melee())
	type.sight_range = 2.0
	var game := arena("P......e", [type], {"damage_alerts_enemies": true}, [sling])
	moves(game, "R")
	eq([wounds(game.state.enemies[0]), game.state.enemies[0].pos], [1, Vector2i(6, 0)], "hit from out of sight, it comes at once")


func test_hunters_walk_to_the_last_sighting_and_others_wait() -> void:
	var hunters: Array[EnemyBehavior] = [melee(), ranged(ShootBehavior.new(), 1, 9), slammer(1, 1, melee())]
	for hunter in hunters:
		var game := arena(CORNER_POCKET, [enemy_type(hunter)])
		moves(game, "U")
		stand_still(game)
		eq([game.state.enemies[0].unseen_steps, game.state.enemies[0].pos], [2, Vector2i(3, 2)], "%s goes looking" % hunter.get_script().get_global_name())
	for waiter: EnemyBehavior in [ranged(TurretBehavior.new(), 1, 9), ranged(KiteBehavior.new(), 1, 9)]:
		var game := arena(CORNER_POCKET, [enemy_type(waiter)])
		moves(game, "U")
		stand_still(game)
		eq([game.state.enemies[0].unseen_steps, game.state.enemies[0].pos], [2, Vector2i(5, 2)], "%s waits" % waiter.get_script().get_global_name())


func test_new_sighting_restarts_the_search() -> void:
	var type := enemy_type(ranged(TurretBehavior.new(), 1, 9))
	type.pursuit_steps = 2
	var game := arena(CORNER_POCKET, [type])
	var enemy := game.state.enemies[0]
	moves(game, "U")
	stand_still(game)
	moves(game, "DU")
	eq(enemy.last_seen, Vector2i(0, 2), "remembers the last place it saw the player")
	stand_still(game)
	eq(enemy.alerted, true, "two more actions after the second sighting")
	stand_still(game)
	eq(enemy.alerted, false, "then it gives up")


func test_enemy_that_gave_up_idles_again() -> void:
	var pace := PaceBehavior.new()
	pace.reach = 1
	pace.rest_steps = 0
	var type := enemy_type(ranged(TurretBehavior.new(), 1, 9), pace)
	type.pursuit_steps = 2
	var game := arena(CORNER_POCKET, [type])
	moves(game, "U")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(5, 2), "waits while it searches")
	eq(columns(watch(game, 6)), [4, 5], "then paces again")


# --- idle patterns -----------------------------------------------------------

func test_idle_enemy_never_heads_for_the_exit() -> void:
	for kind: GDScript in [WanderBehavior, PatrolBehavior]:
		var idle: EnemyBehavior = kind.new()
		idle.set("rest_steps", 0)
		var game := arena("P#.e..E", [idler(idle)], {"terrain_affects_enemies": false})
		eq(columns(watch(game, 60)).max(), 5, "%s stops in front of it" % kind.get_global_name())


func test_enemy_walks_around_the_exit() -> void:
	for terrain_rule: bool in [true, false]:
		var game := arena("PEe\n...", [enemy_type(melee())], {"terrain_affects_enemies": terrain_rule})
		eq(watch(game, 2), [Vector2i(2, 1), Vector2i(1, 1)] as Array[Vector2i], "terrain affects enemies: %s" % terrain_rule)

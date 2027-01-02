extends "res://tests/rules_test.gd"

# --- shipped content ---------------------------------------------------------

func test_shipped_room_loads() -> void:
	var game := Game.new(_base)
	eq(game.state.width, 16, "width")
	eq(game.state.height, 16, "height")
	eq(game.state.enemies.size(), 6, "six enemies")
	eq(game.state.player.pos, Vector2i(5, 15), "player start")
	eq(game.state.tile_at(Vector2i(13, 0)).id, &"exit", "exit tile")
	eq(game.state.loadout.abilities.size(), 2, "two starting abilities")
	eq(game.state.loadout.abilities[0].id, &"spear_throw", "spear throw")
	eq(game.state.loadout.abilities[1].id, &"spear_thrust", "spear thrust")
	eq(game.config.rules.player_moves_per_turn, 2, "two moves per turn")
	var hp := {}
	for e in game.state.enemies:
		hp[e.def.id] = e.max_hp
	eq(hp, {&"chaser": 2, &"turret": 2, &"kiter": 2, &"boss": 6}, "enemy health")
	eq(game.state.is_seen(Vector2i(14, 0)), true, "exit visible from the start")
	eq(game.state.is_visible(Vector2i(14, 0)), false, "but not in current vision")
	eq(game.try_move(U), true, "can move")


# --- generated rooms ---------------------------------------------------------

const ROOMS_PER_RUN := 3
const GENERATED_RUN_SEEDS := 20
const REPEATED_RUN_SEEDS := 3
const OTHER_SIZE_RUN_SEEDS := 2
const GAME_RUN_SEEDS := 2
const ENDLESS_RUN := 0
const SINGLE_ROOM_RUN := 1
const ENDLESS_RUN_SEEDS := 2
const LATE_ROOMS_OF_ENDLESS_RUN: Array[int] = [5, 9]
const LATE_BUDGET_OF_ROOM_SIZE := {Vector2i(9, 9): 16, Vector2i(12, 12): 26, Vector2i(16, 16): 26}
const SIDE_BELOW_MIN_SIZE := 4
const SOUND_ROOM := """
.....EEE....
............
..c.........
............
............
............
............
............
............
.....P......
"""
const ROOM_WITH_ENCLOSED_TILE := """
.....EEE....
............
..c...###...
......#.#...
......###...
............
............
............
............
.....P......
"""
const ROOM_WITH_SHORTCUT_THROUGH_HAZARD := """
...EEE...
.........
....c....
###^####.
.........
.........
.........
.........
...P.....
"""
const ROOM_WITH_EXIT_ON_ADJACENT_WALL := """
............
............
..c.........
E...........
E...........
E...........
............
............
............
.....P......
"""


func generated_source() -> GeneratedRoomSource:
	return _shipped.room_source as GeneratedRoomSource


func sized_source(width: int, height: int) -> GeneratedRoomSource:
	var source: GeneratedRoomSource = generated_source().duplicate()
	source.width = width
	source.height = height
	return source


## The generator tests play a plan with the warden in every room: a main boss
## brings its own chamber instead of a generated room.
const GENERATED_PLAN: Array[StringName] = [&"boss", &"boss", &"boss"]


func generated_config() -> GameConfig:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.boss_plan = GENERATED_PLAN.duplicate()
	return cfg


func room_context(run_seed: int, room_number: int) -> RoomContext:
	return RoomContext.make(generated_config(), own_content(_tiles, _enemies), run_seed, room_number, room_number == ROOMS_PER_RUN)


func room_problems(room: String) -> PackedStringArray:
	return RoomValidator.problems(room, room_context(1, 1), generated_source())


func mentions(found: PackedStringArray, part: String) -> bool:
	for problem in found:
		if problem.contains(part):
			return true
	return false


func first_attempt_room(source: GeneratedRoomSource, context: RoomContext, room: String) -> String:
	var text := source.make_room(context)
	eq([source.last_attempts, source.last_contradictions, source.last_unplaced, source.last_used_fallback], [1, 0, 0, false], "%s: one attempt, no rule conflict, nothing unplaced, no fallback" % room)
	eq(RoomValidator.problems(text, context, source), PackedStringArray(), "%s: no problem" % room)
	eq(Vector2i(text.find("\n"), RoomLoader.parse_rows(text).size()), source.room_size(), "%s: size" % room)
	return text


func generated_game(run_seed: int, rooms_per_run := ROOMS_PER_RUN) -> Game:
	var cfg := generated_config()
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = rooms_per_run
	cfg.rewards = null
	cfg.random_seed = run_seed
	return Game.new(cfg)


func boss_room_enemies(game: Game) -> int:
	var found := 0
	for enemy in game.state.enemies:
		if enemy.def.is_boss():
			found += 1
	return found


func threat_in(room_text: String) -> int:
	var threat := 0
	for character in room_text:
		for enemy in _enemies:
			if enemy.symbol == character:
				threat += enemy.threat
	return threat


func enter_next_room(game: Game) -> void:
	game.state.win("test")
	game.next_room()


func layout(game: Game) -> String:
	var rows: PackedStringArray = []
	for y in game.state.height:
		var row := ""
		for x in game.state.width:
			var pos := Vector2i(x, y)
			var enemy := game.state.enemy_at(pos)
			if pos == game.state.player.pos:
				row += game.config.player_symbol
			elif enemy != null:
				row += enemy.def.symbol
			else:
				row += game.state.tile_at(pos).symbol
		rows.append(row)
	return "\n".join(rows)


func test_generated_rooms_are_valid_on_the_first_attempt() -> void:
	var source := generated_source()
	check(source != null, "the shipped game has a generated room source")
	if source == null:
		return
	var texts := {}
	for run_seed in range(1, GENERATED_RUN_SEEDS + 1):
		for room_number in range(1, ROOMS_PER_RUN + 1):
			var room := "run seed %d, room %d" % [run_seed, room_number]
			var context := room_context(run_seed, room_number)
			var text := first_attempt_room(source, context, room)
			texts[text] = true
			if run_seed <= REPEATED_RUN_SEEDS:
				eq(source.make_room(context), text, "%s: the same room again" % room)
	eq(texts.size(), GENERATED_RUN_SEEDS * ROOMS_PER_RUN, "every seed and room number gives another room")


func test_generated_rooms_of_other_sizes() -> void:
	for room_size: Vector2i in [Vector2i(9, 9), Vector2i(10, 12), Vector2i(20, 16), Vector2i(24, 12), Vector2i(12, 24)]:
		var source := sized_source(room_size.x, room_size.y)
		for run_seed in range(1, OTHER_SIZE_RUN_SEEDS + 1):
			for room_number in range(1, ROOMS_PER_RUN + 1):
				var room := "%d x %d, run seed %d, room %d" % [room_size.x, room_size.y, run_seed, room_number]
				first_attempt_room(source, room_context(run_seed, room_number), room)


func test_generated_room_is_never_smaller_than_the_minimum() -> void:
	var source := sized_source(SIDE_BELOW_MIN_SIZE, SIDE_BELOW_MIN_SIZE)
	var text := source.make_room(room_context(1, 1))
	eq(source.last_used_fallback, false, "generated, not the fallback")
	eq(Vector2i(text.find("\n"), RoomLoader.parse_rows(text).size()), Vector2i(source.min_size, source.min_size), "sides grow to the minimum size")


func test_generated_rooms_late_in_an_endless_run() -> void:
	for room_size: Vector2i in LATE_BUDGET_OF_ROOM_SIZE:
		var source := sized_source(room_size.x, room_size.y)
		var budget: int = LATE_BUDGET_OF_ROOM_SIZE[room_size]
		for run_seed in range(1, ENDLESS_RUN_SEEDS + 1):
			for room_number: int in LATE_ROOMS_OF_ENDLESS_RUN:
				var room := "%d x %d, endless run seed %d, room %d" % [room_size.x, room_size.y, run_seed, room_number]
				var text := first_attempt_room(source, room_context(run_seed, room_number), room)
				eq(source.enemy_budget(room_number), budget, "%s: the budget is capped" % room)
				var threat := threat_in(text)
				check(threat > 0 and threat <= budget, "%s: threat %d within the budget" % [room, threat])


func test_generated_room_uses_the_symbols_of_the_given_types() -> void:
	var source := generated_source()
	var tiles: Array[TileDef] = []
	for tile in _tiles:
		var copy: TileDef = tile.duplicate()
		if copy.id == &"wall":
			copy.symbol = "X"
		tiles.append(copy)
	var context := RoomContext.make(generated_config(), own_content(tiles, _enemies), 1, 1, false)
	var text := source.make_room(context)
	eq(RoomValidator.problems(text, context, source), PackedStringArray(), "no problem with another wall symbol")
	eq(text, source.make_room(room_context(1, 1)).replace("#", "X"), "the same room in the other symbol")


func test_validator_rejects_broken_rooms() -> void:
	eq(room_problems(SOUND_ROOM), PackedStringArray(), "a sound room has no problem")
	check(mentions(room_problems(ROOM_WITH_ENCLOSED_TILE), "enclosed"), "an enclosed tile")
	check(mentions(room_problems(SOUND_ROOM.replace("P.", "Pc")), "steps from the start"), "an enemy next to the start")
	check(mentions(room_problems(ROOM_WITH_EXIT_ON_ADJACENT_WALL), "opposite"), "an exit on an adjacent wall")
	check(mentions(room_problems(SOUND_ROOM.replace("c", ".")), "no enemy"), "no enemy")
	check(mentions(room_problems(ROOM_WITH_SHORTCUT_THROUGH_HAZARD), "are far"), "an enemy that is only far when walking around a hazard")
	var left_out: Array[String] = ["c"]
	check(mentions(RoomValidator.problems(SOUND_ROOM, room_context(1, 1), generated_source(), left_out), "unplaced"), "an unplaced demand")


const SHIPPED_THREAT := {&"chaser": 2, &"kiter": 4, &"shooter": 0, &"turret": 3, &"boss": 8, &"death_belladonna": 10, &"eye": 10, &"gnome": 0, &"gnome_cage": 0, &"mirror_shade": 8, &"pack_alpha": 8, &"patchwork": 10, &"ram": 8}
const NO_BOSS := EnemyDef.BossKind.NONE
const MINI := EnemyDef.BossKind.MINI
const MAIN := EnemyDef.BossKind.MAIN
const SHIPPED_BOSS := {&"chaser": NO_BOSS, &"kiter": NO_BOSS, &"shooter": NO_BOSS, &"turret": NO_BOSS, &"boss": MINI, &"death_belladonna": MAIN, &"eye": MAIN, &"gnome": NO_BOSS, &"gnome_cage": NO_BOSS, &"mirror_shade": MINI, &"pack_alpha": MINI, &"patchwork": MAIN, &"ram": MINI}


func enemy_values(enemies: Array[EnemyDef], property: StringName) -> Dictionary:
	var values := {}
	for enemy in enemies:
		values[enemy.id] = enemy.get(property)
	return values


func test_shipped_enemies_have_threat() -> void:
	var firing_range := {}
	for enemy in _enemies:
		firing_range[enemy.id] = enemy.behavior.firing_range()
	eq(enemy_values(_enemies, &"threat"), SHIPPED_THREAT, "threat; the shooter is kept out of generated rooms")
	eq(enemy_values(_enemies, &"boss"), SHIPPED_BOSS, "four mini and three main bosses, the others are no bosses")
	eq(firing_range, {&"chaser": 0, &"kiter": 6, &"shooter": 8, &"turret": 6, &"boss": 0, &"death_belladonna": 0, &"eye": 0, &"gnome": 0, &"gnome_cage": 0, &"mirror_shade": 0, &"pack_alpha": 0, &"patchwork": 0, &"ram": 0}, "the ranged types fire along a lane")
	var shooting := ShootBehavior.new()
	shooting.max_range = 5
	var boss := BossBehavior.new()
	eq(boss.firing_range(), 0, "a boss without a base behaviour does not fire")
	boss.base = shooting
	eq(boss.firing_range(), 5, "a boss fires as far as its base behaviour")


func test_design_from_before_generated_rooms_is_upgraded() -> void:
	var path := "user://_test_design_v6.tres"
	var old := Design.from_defaults(_base)
	old.version = 6
	for enemy in old.enemies:
		enemy.threat = 0
		enemy.boss = EnemyDef.BossKind.NONE
	eq(old.save(path), OK, "saved as it was before generated rooms")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq([loaded.version, loaded.generated_rooms], [Design.VERSION, false], "current, and it keeps playing its own room")
	eq(enemy_values(loaded.enemies, &"threat"), SHIPPED_THREAT, "enemies get their default threat")
	eq(enemy_values(loaded.enemies, &"boss"), SHIPPED_BOSS, "and the bosses their boss kind")


func test_game_plays_generated_rooms() -> void:
	var source := generated_source()
	for run_seed in range(1, GAME_RUN_SEEDS + 1):
		var game := generated_game(run_seed)
		eq(game.run.seed, run_seed, "the run takes the configured seed")
		var layouts := {}
		for room_number in range(1, ROOMS_PER_RUN + 1):
			var room := "run seed %d, room %d" % [run_seed, room_number]
			eq([game.run.room_number, game.state.status], [room_number, GameState.Status.PLAYING], "%s: playing after opening" % room)
			eq(source.last_used_fallback, false, "%s: generated, not the fallback" % room)
			var bosses := 0
			var threat := 0
			for enemy in game.state.enemies:
				threat += enemy.def.threat
				if enemy.def.is_boss():
					bosses += 1
			eq(bosses, 1, "%s: the boss the plan names" % room)
			check(threat > 0 and threat <= source.enemy_budget(room_number), "%s: threat %d within the budget" % [room, threat])
			check(game.state.enemies.any(func(e: Unit) -> bool: return not e.alerted), "%s: an enemy is unaware at the start" % room)
			eq(layout(game), source.make_room(room_context(run_seed, room_number)), "%s: the room of its seed and number" % room)
			layouts[layout(game)] = true
			if room_number < ROOMS_PER_RUN:
				enter_next_room(game)
		eq(layouts.size(), ROOMS_PER_RUN, "run seed %d: every room is another" % run_seed)


func test_endless_run_follows_the_boss_plan() -> void:
	var game := generated_game(1, ENDLESS_RUN)
	game.config.boss_plan = [&"", &"boss"] as Array[StringName]
	game.restart()
	for room_number in range(1, ROOMS_PER_RUN + 1):
		var planned := 1 if room_number == 2 else 0
		eq([game.run.room_number, game.room_is_fallback, boss_room_enemies(game)], [room_number, false, planned], "room %d: generated, with the planned boss only" % room_number)
		if room_number < ROOMS_PER_RUN:
			enter_next_room(game)


func test_run_of_one_room_is_a_boss_room() -> void:
	var source := generated_source()
	for run_seed in range(1, GAME_RUN_SEEDS + 1):
		var game := generated_game(run_seed, SINGLE_ROOM_RUN)
		eq([source.last_attempts, source.last_contradictions, source.last_unplaced, game.room_is_fallback], [1, 0, 0, false], "run seed %d: one attempt, no rule conflict, nothing unplaced, no fallback" % run_seed)
		eq([game.state.status, boss_room_enemies(game)], [GameState.Status.PLAYING, 1], "run seed %d: playing a room with a boss" % run_seed)


func test_last_room_without_a_boss_type_gets_no_boss() -> void:
	var source := generated_source()
	var regulars: Array[EnemyDef] = []
	for enemy in _enemies:
		if not enemy.is_boss():
			regulars.append(enemy)
	var context := RoomContext.make(generated_config(), own_content(_tiles, regulars), 1, ROOMS_PER_RUN, true)
	var text := source.make_room(context)
	eq(source.last_used_fallback, false, "generated, not the fallback")
	eq(RoomValidator.problems(text, context, source), PackedStringArray(), "no problem")


func test_room_source_without_a_room_falls_back_to_the_room_file() -> void:
	var source: GeneratedRoomSource = generated_source().duplicate()
	source.fallback = null
	var harmless: Array[EnemyDef] = []
	for enemy in _enemies:
		var copy: EnemyDef = enemy.duplicate()
		copy.threat = 0
		harmless.append(copy)
	var cfg: GameConfig = _shipped.duplicate()
	cfg.room_source = source
	cfg.random_seed = 1
	eq(source.make_room(RoomContext.make(cfg, own_content(_tiles, harmless), 1)), "", "the source has no room to give")
	var game := build_game(cfg, "", _tiles, harmless)
	eq([game.room_is_fallback, game.state.status], [true, GameState.Status.PLAYING], "the game plays a fallback room")
	eq(layout(game), layout(Game.new(_base)), "the room of the room file")


func test_hourglass_rebuilds_the_generated_room() -> void:
	var game := generated_game(GAME_RUN_SEEDS + 1)
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	game.state.gain_item(glass)
	var first_room := layout(game)
	enter_next_room(game)
	var entered := layout(game)
	check(entered != first_room, "room 2 is another room")
	var old := game.state
	eq(game.use_item(glass), true, "used")
	check(game.state != old, "a new room state")
	eq([game.run.room_number, layout(game)], [2, entered], "the same generated room as entered")


func test_room_text_overrides_the_room_source() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = ROOMS_PER_RUN
	cfg.rewards = null
	cfg.random_seed = 1
	var game := Game.new(cfg, "PE.....c")
	eq([game.state.width, game.state.height], [8, 1], "the given room")
	enter_next_room(game)
	eq([game.run.room_number, game.state.width, game.state.height], [2, 8, 1], "and the same as the next room")


func test_run_seed_is_rolled_unless_configured() -> void:
	var cfg: GameConfig = _base.duplicate()
	cfg.random_seed = 0
	check(Game.new(cfg, "PE.....c").run.seed > 0, "a seed is rolled")
	eq(make("PE.....c").run.seed, 1, "the configured seed is taken")


# --- basics, judged without the validator ------------------------------------

const BASIC_RUN_SEEDS: Array[int] = [101, 102, 103, 104, 105]
const UNREACHABLE_DISTANCE := 1000
const OWN_SIGHT := 5.0
const OWN_VISION := 6.0


class SingleRoomSource extends RoomSource:
	var text := ""

	func make_room(_context: RoomContext) -> String:
		return text


func own_enemy(symbol: String, threat: int, boss := false) -> EnemyDef:
	var enemy := EnemyDef.new()
	enemy.id = StringName(symbol)
	enemy.symbol = symbol
	enemy.threat = threat
	enemy.boss = EnemyDef.BossKind.MINI if boss else EnemyDef.BossKind.NONE
	enemy.sight_range = OWN_SIGHT
	return enemy


func own_context(enemies: Array[EnemyDef], last_room := false, run_seed := 1) -> RoomContext:
	var cfg: GameConfig = _base.duplicate()
	cfg.player = _base.player.duplicate()
	cfg.player.vision_radius = OWN_VISION
	# A boss only in the "last" room: there the plan asks for a random mini boss.
	var plan: Array[StringName] = []
	if last_room:
		plan.append(RoomContext.RANDOM_MINI)
	cfg.boss_plan = plan
	return RoomContext.make(cfg, own_content(_tiles, enemies), run_seed, 1, last_room)


func symbol_of_tile(id: StringName) -> String:
	return room_context(1, 1).tile_symbol(id)


func cells_with(rows: PackedStringArray, symbols: String) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y in rows.size():
		for x in rows[y].length():
			if symbols.contains(rows[y][x]):
				found.append(Vector2i(x, y))
	return found


func cells_reached(rows: PackedStringArray, start: Vector2i, blocked: String) -> Array[Vector2i]:
	var room := Rect2i(0, 0, rows[0].length(), rows.size())
	var reached: Array[Vector2i] = [start]
	for pos in reached:
		for step: Vector2i in Grid.VECTORS:
			var next := pos + step
			if room.has_point(next) and not reached.has(next) and not blocked.contains(rows[next.y][next.x]):
				reached.append(next)
	return reached


func test_generated_room_basics() -> void:
	var source := generated_source()
	var wall := symbol_of_tile(&"wall")
	var hazard := symbol_of_tile(&"hazard")
	for run_seed in BASIC_RUN_SEEDS:
		for room_number in range(1, ROOMS_PER_RUN + 1):
			var room := "run seed %d, room %d" % [run_seed, room_number]
			var text := source.make_room(room_context(run_seed, room_number))
			var rows := RoomLoader.parse_rows(text)
			var starts := cells_with(rows, _shipped.player_symbol)
			var exits := cells_with(rows, symbol_of_tile(&"exit"))
			eq(starts.size(), 1, "%s: one start" % room)
			check(not exits.is_empty(), "%s: an exit" % room)
			if starts.size() != 1 or exits.is_empty():
				continue
			var unhurt := cells_reached(rows, starts[0], wall + hazard)
			check(exits.any(func(pos: Vector2i) -> bool: return unhurt.has(pos)), "%s: the exit can be reached without damage" % room)
			var walkable := rows.size() * rows[0].length() - cells_with(rows, wall).size()
			eq(cells_reached(rows, starts[0], wall).size(), walkable, "%s: nothing is enclosed" % room)
			var game := Game.new(_base, text)
			check(game.state.enemies.all(func(enemy: Unit) -> bool: return enemy.def.threat > 0), "%s: only enemies with a threat" % room)


func crowded_source() -> GeneratedRoomSource:
	var source := sized_source(12, 12)
	source.terrain_weights = {&"floor": 1.0, &"wall": 1.0, &"hazard": 1.0}
	source.terrain_rules = []
	for rule in generated_source().terrain_rules:
		var own: RoomRule = rule.duplicate()
		if own is PatchRule and own.tile == &"hazard":
			own.min_tiles = 30
			own.max_tiles = 30
		elif own is WallShapeRule:
			own.max_share = 0.4
			own.overlong_weight = own.line_weight
		source.terrain_rules.append(own)
	return source


func test_rooms_crowded_with_hazards_and_walls_keep_a_way_out() -> void:
	var source := crowded_source()
	var enemies: Array[EnemyDef] = [own_enemy("a", 3)]
	var wall := symbol_of_tile(&"wall")
	var hazard := symbol_of_tile(&"hazard")
	for run_seed in BASIC_RUN_SEEDS:
		var room := "run seed %d" % run_seed
		var rows := RoomLoader.parse_rows(source.make_room(own_context(enemies, false, run_seed)))
		eq(source.last_used_fallback, false, "%s: generated" % room)
		var start: Vector2i = cells_with(rows, _shipped.player_symbol)[0]
		var unhurt := cells_reached(rows, start, wall + hazard)
		var exits := cells_with(rows, symbol_of_tile(&"exit"))
		check(exits.any(func(pos: Vector2i) -> bool: return unhurt.has(pos)), "%s: the exit can be reached without damage" % room)
		check(cells_with(rows, hazard).size() > 0, "%s: with hazards" % room)


func test_enemies_are_bought_from_the_budget() -> void:
	var source := sized_source(16, 16)
	source.budget_per_room = 0
	var enemies: Array[EnemyDef] = [own_enemy("a", 3), own_enemy("b", 7, true), own_enemy("h", 0)]
	var bought := func(budget: int, last_room: bool) -> Array:
		source.base_budget = budget
		var text := source.make_room(own_context(enemies, last_room))
		eq(source.last_used_fallback, false, "budget %d: generated" % budget)
		return [text.count("a"), text.count("b"), text.count("h")]
	eq(bought.call(11, false), [3, 0, 0], "three enemies of 3 from 11; the boss waits, no threat is never placed")
	eq(bought.call(12, false), [4, 0, 0], "the budget can be spent completely")
	eq(bought.call(13, true), [2, 1, 0], "one boss of 7 in the last room, two enemies from the rest")


func test_room_that_cannot_be_generated_is_replaced_by_the_fallback() -> void:
	var placeable: Array[EnemyDef] = [own_enemy("a", 3)]
	var spare := SingleRoomSource.new()
	spare.text = "P..E"
	var source := sized_source(9, 9)
	source.fallback = spare
	source.max_attempts = 2
	source.far_distance = UNREACHABLE_DISTANCE
	eq(source.make_room(own_context(placeable)), "P..E", "no enemy fits: the fallback room")
	eq([source.last_used_fallback, source.last_attempts], [true, 2], "after all attempts")

	source.far_distance = generated_source().far_distance
	var without_threat: Array[EnemyDef] = [own_enemy("h", 0), own_enemy("b", 7, true)]
	eq(source.make_room(own_context(without_threat)), "P..E", "no enemy type to place: the fallback room")
	eq([source.last_used_fallback, source.last_attempts], [true, 0], "without an attempt")
	var without_exit := own_context(placeable)
	without_exit.content.tiles = _tiles.filter(func(tile: TileDef) -> bool: return tile.id != &"exit")
	eq(source.make_room(without_exit), "P..E", "no exit type: the fallback room")

	check(source.make_room(own_context(placeable)) != "P..E", "a room that can be generated")
	eq(source.last_used_fallback, false, "is not the fallback")


func test_every_mini_boss_gets_a_generated_room() -> void:
	var source := generated_source()
	for boss in _enemies.filter(func(e: EnemyDef) -> bool: return e.boss == EnemyDef.BossKind.MINI):
		var cfg := generated_config()
		cfg.boss_plan = [boss.id, boss.id] as Array[StringName]
		for run_seed in range(1, 6):
			for room_number in [1, 2]:
				var context := RoomContext.make(cfg, own_content(_tiles, _enemies), run_seed, room_number, false)
				var text := source.make_room(context)
				var where := "%s, seed %d, room %d" % [boss.id, run_seed, room_number]
				eq(source.last_used_fallback, false, "%s: generated, not the fallback" % where)
				check(text.contains(boss.symbol), "%s: the boss is placed" % where)

extends "res://tests/rules_test.gd"
## Bosses: the boss plan, boss attacks and parts, the bosses themselves,
## main boss chambers and what beating a boss brings.


## A game with one enemy "B" whose behaviour is a boss with `attacks` and no
## base, so it only attacks.
func boss_game(room: String, attacks: Array[BossAttack]) -> Game:
	var game := quiet(room)
	game.state.player.hp = 99
	var def: EnemyDef = game.state.enemies[0].def.duplicate()
	var behavior := BossBehavior.new()
	behavior.attacks = attacks
	def.behavior = behavior
	for unit in game.state.enemies:
		unit.def = def
		unit.alerted = true
	return game


func charge(interval := 1) -> ChargeAttack:
	var attack := ChargeAttack.new()
	attack.interval = interval
	return attack



## A death belladonna next to the player with only its shield and ring.
func ring_game() -> Game:
	var ring := ShieldRingAttack.new()
	var game := boss_game(".....\n..PG.\n.....", [ring] as Array[BossAttack])
	var bell := game.state.enemies[0]
	(bell.def.behavior as BossBehavior).shield = BossShield.new()
	return game


func shipped_rarities() -> Array[Rarity]:
	var out: Array[Rarity] = []
	for res in ContentLoader.load_dir(_base.rarities_dir, Rarity):
		out.append(res.duplicate())
	return out


func enter_next_room(game: Game) -> void:
	game.state.win("test")
	game.next_room()


func test_line_attack_fires_along_the_row() -> void:
	var line := LineAttack.new()
	line.interval = 2
	line.damage = 3
	line.reach = 5
	var game := boss_game("P...B..\n.......", [line] as Array[BossAttack])
	var boss := game.state.enemies[0]
	eq(line.in_reach(boss, game.state), true, "the player stands in the boss's row")
	eq(line.tiles(boss, game.state), [Vector2i(3, 0), Vector2i(2, 0), Vector2i(1, 0), Vector2i(0, 0)] as Array[Vector2i], "the beam runs to the player and on, inside the room")
	stand_still(game)
	eq(boss.telegraph.size(), 0, "the countdown runs first")
	stand_still(game)
	eq([boss.telegraph.size(), boss.telegraph_damage], [4, 3], "then the row is marked with its damage")
	stand_still(game)
	eq(game.state.player.hp, 96, "standing in it costs 3")
	var walled := boss_game("P.#.B..", [line] as Array[BossAttack])
	eq(line.in_reach(walled.state.enemies[0], walled.state), false, "a wall in between: out of reach")
	var off_line := boss_game("P......\n....B..", [line] as Array[BossAttack])
	eq(line.in_reach(off_line.state.enemies[0], off_line.state), false, "not in the same row or column")


func test_boss_attacks_take_turns_in_list_order() -> void:
	var slam := SlamAttack.new()
	slam.interval = 1
	slam.damage = 1
	var line := LineAttack.new()
	line.interval = 1
	line.damage = 2
	var game := boss_game("...\n.PB\n...", [slam, line] as Array[BossAttack])
	var boss := game.state.enemies[0]
	stand_still(game)
	eq(boss.telegraph_damage, 1, "both are due: the first in the list goes")
	eq(boss.memory[BossBehavior.ARMED], 0, "and is armed")


func test_old_slam_settings_become_a_slam_attack() -> void:
	var behavior := BossBehavior.new()
	behavior.set(&"slam_interval", 5)
	behavior.set(&"slam_damage", 4)
	behavior.set(&"slam_radius", 2)
	behavior.set(&"slam_range", 6)
	eq(behavior.attacks.size(), 1, "one attack")
	var slam := behavior.attacks[0] as SlamAttack
	check(slam != null, "a slam")
	if slam != null:
		eq([slam.interval, slam.damage, slam.radius, slam.reach], [5, 4, 2, 6], "with the old numbers")
	var shipped: EnemyDef = load("res://data/enemies/boss.tres")
	var warden := shipped.behavior as BossBehavior
	eq(warden.attacks.size(), 1, "the warden has one attack")
	check(warden.attacks[0] is SlamAttack and warden.base is GuardBehavior, "a slam, with a guard between slams")


func test_boss_shield_swallows_a_hit_and_throws_the_player_back() -> void:
	var game := quiet("...P.G.")
	var state := game.state
	state.player.hp = 9
	var bell := state.enemies[0]
	var shield := bell.def.boss_shield()
	check(shield != null, "the death belladonna has a shield")
	if shield == null:
		return
	eq([shield.charges, shield.recharge_moves, shield.knockback, shield.impact_damage], [1, 3, 2, 2], "one charge, back after 3 moves, throws 2 tiles, a slam costs 2")
	var health := bell.hp
	state.damage_unit(bell, 3, state.player)
	eq(bell.hp, health, "the first hit is swallowed")
	eq(state.player.pos, Vector2i(3, 0), "the push waits for the end of the attack")
	state.damage_unit(bell, 2, state.player)
	eq(bell.hp, health - 2, "a second hit of the same attack lands")
	state.resolve_pushes()
	eq([state.player.pos, state.player.hp], [Vector2i(1, 0), 9], "then the player is thrown two tiles away from the boss")
	eq(shield.moves_until_back(bell, state), 3, "three moves until it is back")
	state.step_count += 3
	eq([shield.charges_left(bell, state), shield.moves_until_back(bell, state)], [0, 0], "during the third move it is still down, and after it shows as back")
	state.step_count += 1
	eq(shield.charges_left(bell, state), 1, "the fourth move meets it again")
	state.damage_unit(bell, 1, null)
	eq([bell.hp, state.pending_pushes.size()], [health - 2, 0], "it swallows any hit, but only the player's push back")


func test_shield_ring_pushes_as_the_shield_returns() -> void:
	var game := ring_game()
	var state := game.state
	var bell := state.enemies[0]
	var ring := (bell.def.behavior as BossBehavior).attacks[0] as ShieldRingAttack
	eq(ring.is_due(bell, state), false, "nothing while the shield holds")
	state.damage_unit(bell, 1, state.player)
	state.pending_pushes.clear()
	stand_still(game)
	eq(bell.telegraph.size(), 0, "two moves until the shield is back: not yet")
	stand_still(game)
	eq(bell.telegraph.size(), 8, "one move left: the ring around the bell is marked")
	eq(bell.telegraph_damage, 0, "in phase 1 it does no damage")
	var health := state.player.hp
	stand_still(game)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 1), health], "as the shield returns the player is pushed away, unhurt")
	eq(bell.def.boss_shield().moves_until_back(bell, state), 0, "and the shield is back")


func test_shield_ring_keeps_time_with_two_moves_a_turn() -> void:
	var game := make(".....\n..PG.\n.....", {"player_moves_per_turn": 2, "win_on_all_enemies_dead": false})
	arm(game, [] as Array[AbilityDef])
	give(game, ["stay"])
	game.state.player.hp = 99
	var bell := game.state.enemies[0]
	var def: EnemyDef = bell.def.duplicate()
	var behavior := BossBehavior.new()
	behavior.attacks = [ShieldRingAttack.new()] as Array[BossAttack]
	behavior.shield = BossShield.new()
	def.behavior = behavior
	bell.def = def
	bell.alerted = true
	game.state.damage_unit(bell, 1, game.state.player)
	game.state.pending_pushes.clear()
	stand_still(game, 2)
	eq(bell.telegraph.size(), 8, "end of the first turn: the shield is back before the next enemy phase, so the ring is marked")
	stand_still(game, 2)
	eq(game.state.player.pos, Vector2i(1, 1), "end of the second turn: it pushes")
	eq(bell.def.boss_shield().charges_left(bell, game.state), 1, "with the shield back")


func test_shield_ring_hurts_below_half_health() -> void:
	var game := ring_game()
	var state := game.state
	var bell := state.enemies[0]
	bell.hp = bell.max_hp / 2
	state.damage_unit(bell, 1, state.player)
	state.pending_pushes.clear()
	stand_still(game, 2)
	eq(bell.telegraph_damage, 1, "at half health the ring announces 1 damage")
	var health := state.player.hp
	stand_still(game)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 1), health - 1], "and hits and pushes")


func test_push_stops_at_walls_and_hurts_at_the_abyss() -> void:
	eq(GameState.push_direction(Vector2i(2, 2), Vector2i(4, 3)), Vector2i(1, 0), "away along the farther axis")
	eq(GameState.push_direction(Vector2i(2, 2), Vector2i(3, 3)), Vector2i(1, 1), "diagonally when both are equal")
	var walled := quiet("#P.G")
	walled.state.push_away(walled.state.player, Vector2i(3, 0), 1)
	eq(walled.state.player.pos, Vector2i(1, 0), "a wall behind: the player stays")
	var edge := quiet("VP.G")
	edge.state.player.hp = 5
	edge.state.push_away(edge.state.player, Vector2i(3, 0), 1)
	eq([edge.state.player.pos, edge.state.player.hp], [Vector2i(1, 0), 4], "the abyss behind: 1 damage, the player stays at the edge")
	var free := quiet("...P.G")
	free.state.push_away(free.state.player, Vector2i(5, 0), 2)
	eq(free.state.player.pos, Vector2i(1, 0), "a push of 2 moves two tiles")


func test_a_push_into_a_wall_slams() -> void:
	var game := quiet("#..P.G")
	var state := game.state
	state.player.hp = 9
	var preview := state.push_preview(state.player.pos, Vector2i.LEFT, 3)
	eq([preview.tiles, preview.slams, preview.falls], [[Vector2i(2, 0), Vector2i(1, 0)], Vector2i(0, 0), GameState.NO_TILE], "the preview: two tiles, then the wall")
	state.push_along(state.player, Vector2i.LEFT, 3, 2)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 0), 7], "pushed two tiles and slammed into the wall for 2")
	state.push_along(state.player, Vector2i.RIGHT, 1, 2)
	eq([state.player.pos, state.player.hp], [Vector2i(2, 0), 7], "a push that runs its full length: no slam")
	var edge := quiet("P..G")
	edge.state.player.hp = 9
	edge.state.push_away(edge.state.player, Vector2i(3, 0), 2, 2)
	eq(edge.state.player.hp, 7, "the room edge slams too")
	var fall := quiet("VP.G")
	fall.state.player.hp = 9
	fall.state.push_away(fall.state.player, Vector2i(3, 0), 2, 2)
	eq(fall.state.player.hp, 8, "the abyss costs its fall damage, not the slam")


func test_main_boss_seals_the_exit() -> void:
	var game := quiet("PE..G")
	eq(game.state.exit_sealed(), true, "sealed while the death belladonna lives")
	moves(game, "R")
	eq([game.state.status, game.state.exit_reached], [GameState.Status.PLAYING, false], "stepping onto it does nothing")
	game.state.enemies[0].hp = 0
	game.state.remove_dead_enemies()
	eq(game.state.exit_sealed(), false, "open once it is beaten")
	moves(game, "RL")
	eq(game.state.status, GameState.Status.WON, "then the exit leads on")
	var warden := quiet("PE..B")
	eq(warden.state.exit_sealed(), false, "a mini boss does not seal the exit")


func test_death_belladonna_tolls_close_and_sends_waves_far() -> void:
	var belladonna: EnemyDef = load("res://data/enemies/death_belladonna.tres")
	var parts := belladonna.behavior as BossBehavior
	eq([belladonna.boss, belladonna.sigil], [EnemyDef.BossKind.MAIN, &"bell"], "a main boss with the bell symbol")
	check(parts.base is AlignBehavior, "it moves between attacks, lining up its pushes")
	check(parts.attacks[0] is ShieldRingAttack and parts.attacks[1] is SlamAttack and parts.attacks[2] is ShockwaveAttack and parts.attacks[3] is LineAttack, "the shield ring first, then the toll, the shockwave and the sound wave")
	var game := quiet("P.......G")
	var wave := parts.attacks[3] as LineAttack
	eq(wave.in_reach(game.state.enemies[0], game.state), true, "8 tiles away in its row: the wave reaches")
	eq(wave.interval, 1, "in line, it marks the wave at once")
	var close := quiet(".....PG")
	eq(wave.in_reach(close.state.enemies[0], close.state), false, "right next to it: too close for the wave")


func test_death_belladonna_moves_between_attacks() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"death_belladonna"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	game.state.player.hp = 99
	var bell := game.state.main_boss()
	var seen := {}
	for turn in 12:
		# Left and right on the bottom row: always in reach of an attack.
		game.try_move(Grid.Dir.LEFT)
		game.try_move(Grid.Dir.RIGHT)
		seen[bell.pos] = true
	check(seen.size() > 1, "even with the player always in reach it moves (%d spots in 12 turns)" % seen.size())


func test_shockwave_throws_the_player_into_the_pillar() -> void:
	var game := quiet("#..P..G\n.......")
	var state := game.state
	state.player.hp = 9
	var bell := state.enemies[0]
	var wave := ShockwaveAttack.new()
	var marked := wave.tiles(bell, state)
	check(marked.has(Vector2i(3, 0)) and marked.has(Vector2i(5, 1)) and marked.size() == 6, "three tiles towards the player, three lanes wide where the room allows")
	eq([wave.in_reach(bell, state), wave.push_direction_for(bell, state)], [true, Vector2i.LEFT], "the player is in it, the push goes left")
	UnitActions.Telegraph.new(marked, wave.damage, wave.push, wave.push_direction_for(bell, state), wave.impact).execute(bell, state)
	eq([bell.telegraph_push, bell.telegraph_push_dir, bell.telegraph_impact], [3, Vector2i.LEFT, 2], "the telegraph knows the push, for the preview")
	wave.strike(bell, state).execute(bell, state)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 0), 6], "1 damage, thrown against the wall after two tiles, slammed for 2")
	eq(bell.telegraph_push, 0, "and the telegraph is gone")


func test_death_belladonna_lines_up_a_slam() -> void:
	var game := quiet(".........\n.#..P....\n.........\n......G..")
	var state := game.state
	var bell := state.enemies[0]
	var align := (bell.def.behavior as BossBehavior).base as AlignBehavior
	var here := align.score(bell.pos, bell, state)
	var slam_spot := align.score(Vector2i(6, 1), bell, state)
	check(slam_spot > here, "a spot in the player's row, with the pillar behind them, scores best")
	var step := align.decide(bell, state)
	check(step is UnitActions.Move and (step as UnitActions.Move).target == Vector2i(6, 2), "so it steps towards it")
	var too_close := align.score(Vector2i(5, 1), bell, state)
	check(too_close < slam_spot, "but it does not walk up next to the player")


func test_main_boss_plays_its_chamber() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"boss", &"boss", &"death_belladonna"] as Array[StringName]
	cfg.random_seed = 3
	var game := Game.new(cfg)
	eq(game.upcoming_main_boss(), null, "room 1: the warden comes next, no main boss")
	enter_next_room(game)
	eq(game.upcoming_main_boss().id if game.upcoming_main_boss() != null else &"", &"death_belladonna", "room 2: the death belladonna waits behind the exit")
	enter_next_room(game)
	eq(game.run.room_number, 3, "room 3")
	var belladonna := game.state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"death_belladonna")
	eq(belladonna.size(), 1, "the death belladonna is there")
	eq([game.state.width, game.state.height], [13, 13], "in its chamber")
	eq(game.state.tile_at(Vector2i(0, 0)).id, &"abyss", "over the abyss")
	check(game.state.exit_sealed(), "with a sealed exit")


func test_design_from_before_the_main_boss_is_upgraded() -> void:
	var path := "user://_test_design_v9.tres"
	var old := Design.from_defaults(_base)
	old.version = 9
	old.enemies = old.enemies.filter(func(e: EnemyDef) -> bool: return e.id != &"death_belladonna")
	old.tiles = old.tiles.filter(func(t: TileDef) -> bool: return t.id != &"abyss")
	old.boss_plan = [&"boss", &"boss", &"boss"] as Array[StringName]
	eq(old.save(path), OK, "saved as it was before the main boss")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	check(loaded.enemy_by_symbol("G") != null and loaded.tile_by_symbol("V") != null, "it gets the death belladonna and the abyss")
	eq(loaded.boss_plan, _base.boss_plan, "and the default plan")


func test_ram_charges_into_whoever_stays_in_line() -> void:
	var game := boss_game("#P...R\n......", [charge()] as Array[BossAttack])
	var ram := game.state.enemies[0]
	stand_still(game)
	eq(ram.telegraph, [Vector2i(4, 0), Vector2i(3, 0), Vector2i(2, 0), Vector2i(1, 0)] as Array[Vector2i], "the ram marks four tiles towards the player")
	eq(ram.telegraph_damage, 2, "worth 2 damage")
	stand_still(game)
	eq([game.state.player.hp, ram.pos], [97, Vector2i(2, 0)], "the player stayed: hit, and the ram stops in front of them")
	eq(ram.stun, 0, "running into the player is no crash")


func test_ram_crashes_into_the_wall_when_dodged() -> void:
	var game := boss_game("#P...R\n......", [charge()] as Array[BossAttack])
	var ram := game.state.enemies[0]
	stand_still(game)
	game.state.player.pos = Vector2i(1, 1)
	stand_still(game)
	eq(ram.pos, Vector2i(1, 0), "the ram runs its whole charge")
	eq(ram.stun, 2, "and crashes into the wall: stunned for two actions")
	var health := ram.hp
	game.state.damage_unit(ram, 1, game.state.player)
	eq(ram.hp, health - 2, "a stunned ram takes double damage")
	ram.stun = 0
	game.state.damage_unit(ram, 1, game.state.player)
	eq(ram.hp, health - 3, "normal damage once it is back on its feet")
	var ram_def: EnemyDef = load("res://data/enemies/ram.tres")
	check(ram_def.boss == EnemyDef.BossKind.MINI and (ram_def.behavior as BossBehavior).attacks[0] is ChargeAttack, "the battering ram: a mini boss with a charge")


func test_pack_alpha_howls_for_its_pack_once() -> void:
	var alpha: EnemyDef = load("res://data/enemies/pack_alpha.tres")
	var howl := (alpha.behavior as BossBehavior).attacks[0] as SummonAttack
	var game := boss_game("...........\n...........\n.....P....L\n...........\n...........", [howl] as Array[BossAttack])
	var state := game.state
	stand_still(game)
	var pack := state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"chaser")
	eq(pack.size(), 3, "three chasers come running")
	for chaser: Unit in pack:
		var steps := Grid.manhattan(chaser.pos, state.player.pos)
		check(steps >= 3 and steps <= 7 and chaser.alerted, "each 3 to 7 steps from the player, and on the hunt")
	check(Grid.manhattan(pack[0].pos, pack[1].pos) > 2 and Grid.manhattan(pack[1].pos, pack[2].pos) > 2, "spread out, not in a clump")
	stand_still(game)
	eq(state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"chaser").size(), 3, "only once")


func test_pack_scatters_when_the_alpha_falls() -> void:
	var game := quiet("P..L.c.c")
	var state := game.state
	var leader := state.enemies[0]
	leader.hp = 0
	state.remove_dead_enemies()
	check(state.enemies.all(func(e: Unit) -> bool: return e.stun == 2), "the rest of the pack skips two actions")


func test_mirror_shade_walks_the_players_moves_mirrored() -> void:
	var game := quiet(".......\n.P...M.\n.......")
	give(game, ["step"])
	var shade := game.state.enemies[0]
	shade.alerted = true
	moves(game, "R")
	eq(shade.pos, Vector2i(4, 1), "a step right: the shade steps left")
	moves(game, "D")
	eq(shade.pos, Vector2i(4, 2), "down stays down")
	var lured := quiet("P....^M")
	give(lured, ["step"])
	lured.state.enemies[0].alerted = true
	var health := lured.state.enemies[0].hp
	moves(lured, "R")
	eq([lured.state.enemies[0].pos, lured.state.enemies[0].hp], [Vector2i(5, 0), health - 1], "steered onto the hazard, it gets hurt")


func test_mirror_shade_throws_abilities_back() -> void:
	var echo := EchoAttack.new()
	var game := boss_game(".........\n.P.....M.\n.........", [echo] as Array[BossAttack])
	var shade := game.state.enemies[0]
	stand_still(game)
	eq(shade.telegraph.size(), 0, "nothing fired, nothing to echo")
	game.state.fired_log.append({"step": game.state.step_count, "tiles": [Vector2i(2, 1), Vector2i(2, 0)] as Array[Vector2i], "anchor": Vector2i(1, 1)})
	stand_still(game)
	eq(shade.telegraph, [Vector2i(6, 1), Vector2i(6, 0)] as Array[Vector2i], "the player's ability, mirrored around the shade")
	eq(shade.telegraph_damage, 1, "for 1 damage")
	stand_still(game)
	stand_still(game)
	eq(shade.telegraph.size(), 0, "each ability is echoed once")


func test_pillars_crack_and_crumble_under_the_beam() -> void:
	var game := quiet("P.I..Y")
	var eye := game.state.enemies[0]
	var beam := LineAttack.new()
	beam.reach = 12
	eq(beam.tiles(eye, game.state), [Vector2i(4, 0), Vector2i(3, 0), Vector2i(2, 0)] as Array[Vector2i], "the beam stops at the pillar and takes it in")
	eq(beam.in_reach(eye, game.state), false, "the player behind it is covered")
	game.state.hit_tile(Vector2i(2, 0))
	eq([game.state.tile_at(Vector2i(2, 0)).id, game.state.tile_hits.get(Vector2i(2, 0), 0)], [&"pillar", 1], "the first hit cracks it")
	game.state.hit_tile(Vector2i(2, 0))
	eq(game.state.tile_at(Vector2i(2, 0)).id, &"floor", "the second breaks it")
	eq(beam.in_reach(eye, game.state), true, "and the cover is gone")
	game.state.hit_tile(Vector2i(1, 0))
	eq(game.state.tile_hits.size(), 0, "floor is not counted")


func test_eye_is_dazed_when_its_marked_pillar_breaks() -> void:
	var game := quiet(".......\n.I...I.\n...Y...\n.......\nP......")
	var state := game.state
	var eye := state.enemies[0]
	var parts := eye.def.behavior as BossBehavior
	check(parts.weak_pillar and eye.def.max_health == 6, "the eye has a weak pillar and 6 health")
	var marked := parts.marked_pillar(eye)
	check(marked == Vector2i(1, 1) or marked == Vector2i(5, 1), "on entering it marks one of the standing pillars")
	var health := eye.hp
	state.damage_unit(eye, 2, state.player)
	eq(eye.hp, health, "guarded: the hit glances off")
	var other := Vector2i(5, 1) if marked == Vector2i(1, 1) else Vector2i(1, 1)
	state.hit_tile(other)
	state.hit_tile(other)
	eq(parts.is_dazed(eye), false, "another pillar breaking does not daze it")
	state.hit_tile(marked)
	eq(parts.is_dazed(eye), false, "a crack is not enough")
	state.hit_tile(marked)
	eq(parts.is_dazed(eye), true, "the marked pillar breaks: dazed")
	eq(parts.decide(eye, state), null, "dazed, it does nothing")
	state.damage_unit(eye, 2, state.player)
	state.damage_unit(eye, 2, state.player)
	eq(eye.hp, health - 4, "every hit of that turn lands")
	parts.decide(eye, state)
	eq(parts.is_dazed(eye), true, "no pillar left to mark: it stays open")


func test_gaze_sweeps_half_the_room_but_not_the_shadows() -> void:
	var game := quiet(".......\n...I...\n...Y...\n.......\n..P....")
	var state := game.state
	var eye := state.enemies[0]
	var gaze := GazeAttack.new()
	eq([gaze.angle, gaze.wide_angle], [180, 270], "half the room, in phase 2 three quarters")
	var seen := gaze.tiles(eye, state)
	check(seen.has(Vector2i(2, 4)) and seen.has(Vector2i(6, 3)) and seen.has(Vector2i(0, 2)), "the player is further off downwards: the lower half and the eye's own row are in sight")
	check(not seen.has(Vector2i(3, 0)) and not seen.has(Vector2i(0, 1)), "the upper half is not")
	check(GazeAttack.in_sector(eye.pos, Vector2i(6, 3), Vector2i.DOWN, 180) and not GazeAttack.in_sector(eye.pos, Vector2i(6, 3), Vector2i.DOWN, 90), "180 reaches past the 90 degree cone")
	eye.hp = eye.max_hp / 2
	var wide := gaze.tiles(eye, state)
	check(wide.has(Vector2i(0, 0)) and wide.has(Vector2i(6, 1)) and not wide.has(Vector2i(3, 0)), "in phase 2 three quarters: only the quarter behind it and the pillar's shadow stay free")


func test_a_gaze_hurts_in_sight_and_cracks_the_sheltering_pillar() -> void:
	var game := quiet(".......\n...Y...\n.......\n...I...\n...P...")
	var state := game.state
	state.player.hp = 9
	var eye := state.enemies[0]
	var gaze := GazeAttack.new()
	var marked := gaze.tiles(eye, state)
	eq(marked.has(Vector2i(3, 4)), false, "the player behind the pillar is in its shadow")
	UnitActions.Gaze.new(marked, 2).execute(eye, state)
	eq([state.player.hp, state.tile_hits.get(Vector2i(3, 3), 0)], [9, 1], "unhurt, but the pillar that saved them cracks")
	UnitActions.Gaze.new(marked, 2).execute(eye, state)
	eq(state.tile_at(Vector2i(3, 3)).id, &"floor", "the second time it crumbles")
	marked = gaze.tiles(eye, state)
	UnitActions.Gaze.new(marked, 2).execute(eye, state)
	eq(state.player.hp, 7, "now the gaze finds them: 2 damage")


func test_eye_keeps_watching_and_blinks_off_who_stands_next_to_it() -> void:
	var eye_def: EnemyDef = load("res://data/enemies/eye.tres")
	var parts := eye_def.behavior as BossBehavior
	check(parts.attacks_unseen and eye_def.pursuit_steps >= 99, "it keeps attacking when it cannot see the player")
	var blink := parts.attacks[2] as SlamAttack
	eq([blink.damage, blink.push, blink.impact, blink.opens_boss], [0, 2, 2, false], "the blink: no damage, a push of 2 with slams, and it does not open the eye")
	var crack := parts.attacks[0] as PillarCrackAttack
	var game := quiet("I......\n.......\n...Y...\n.....II\n....P..")
	var eye := game.state.enemies[0]
	eye.memory[GazeAttack.GAZED_AT] = true
	eye.hp = eye.max_hp / 2
	crack.act(eye, game.state).execute(eye, game.state)
	eq([game.state.tile_hits.get(Vector2i(5, 3), 0), game.state.tile_hits.get(Vector2i(6, 3), 0), game.state.tile_hits.get(Vector2i(0, 0), 0)], [1, 1, 1], "in phase 2 the pillars nearest to the player crack after each gaze")


func test_eye_only_marks_pillars_one_can_hide_behind() -> void:
	var game := quiet("......I\n.......\n.I.Y...\n.......\n.......")
	var eye := game.state.enemies[0]
	var parts := eye.def.behavior as BossBehavior
	for i in 10:
		parts.mark_pillar(eye, game.state)
		eq(parts.marked_pillar(eye), Vector2i(1, 2), "never the corner pillar with no shadow behind it")


func test_eye_recovers_after_the_hit_and_marks_a_new_pillar() -> void:
	var game := quiet(".......\n.I...I.\n...Y...\n.......\nP......")
	var state := game.state
	var eye := state.enemies[0]
	var parts := eye.def.behavior as BossBehavior
	var first := parts.marked_pillar(eye)
	state.hit_tile(first)
	state.hit_tile(first)
	state.damage_unit(eye, 1, state.player)
	parts.decide(eye, state)
	eq(parts.is_dazed(eye), false, "after the hit, on its next action, its guard is back")
	var second := parts.marked_pillar(eye)
	check(second != first and state.tile_at(second).id == &"pillar", "and it marks the pillar that still stands")


func test_eye_blinks_before_it_gazes() -> void:
	var eye_def: EnemyDef = load("res://data/enemies/eye.tres")
	var parts := eye_def.behavior as BossBehavior
	var gaze := parts.attacks[1] as GazeAttack
	var blink := parts.attacks[2] as SlamAttack
	check(gaze.needs_priming and blink.primes, "the gaze waits for a blink")
	var game := quiet("...........\n...........\n.I...Y.....\n...........\n...........\n.....P.....")
	var state := game.state
	state.player.hp = 99
	var eye := state.enemies[0]
	eye.def = eye_def
	eye.alerted = true
	for i in 4:
		eye.memory.erase(BossBehavior.ARMED)
		var far := parts.decide(eye, state)
		check(far == null, "far from the eye: it waits instead of gazing")
	state.player.pos = Vector2i(5, 3)
	var mark := parts.decide(eye, state)
	mark.execute(eye, state)
	eq(eye.memory[BossBehavior.ARMED], 2, "next to it: the blink is marked")
	parts.decide(eye, state).execute(eye, state)
	eq(state.player.pos, Vector2i(5, 5), "the blink throws the player off")
	parts.decide(eye, state).execute(eye, state)
	check(eye.memory[BossBehavior.ARMED] == 1 and eye.telegraph.size() > 10, "then it gazes")


func test_gaze_winds_up_for_a_whole_action() -> void:
	var gaze := GazeAttack.new()
	gaze.interval = 1
	var game := boss_game(".......\n...Y...\n.......\n..P....", [gaze] as Array[BossAttack])
	var eye := game.state.enemies[0]
	stand_still(game)
	check(not eye.telegraph.is_empty() and eye.telegraph_wait == 1, "the gaze is marked, one action still to wait")
	stand_still(game)
	eq([eye.telegraph.is_empty(), eye.telegraph_wait, game.state.player.hp], [false, 0, 99], "still winding up: no hit yet")
	stand_still(game)
	eq([eye.telegraph.is_empty(), game.state.player.hp], [true, 97], "then it strikes")


func test_eye_plays_its_chamber() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"eye"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	eq([game.state.width, game.state.height, game.state.tile_at(Vector2i(3, 3)).id], [15, 15, &"pillar"], "the eye's chamber with its pillars")
	var eye_pos := game.state.main_boss().pos
	var free := true
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var pos := eye_pos + Vector2i(dx, dy)
			free = free and (pos == eye_pos or not game.state.tile_at(pos).blocks_movement)
	check(free, "three free tiles around the eye in every direction")
	check(game.state.exit_sealed() and game.state.enemies.any(func(e: Unit) -> bool: return e.def.id == &"eye"), "the eye seals the exit")


func test_patchwork_throws_gnomes_while_cages_stand() -> void:
	var game := quiet("Q.......Q\n.........\n.P.....F.")
	var state := game.state
	state.player.hp = 99
	var patchwork: Unit = state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"patchwork")[0]
	var gnomes := func() -> int: return state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"gnome").size()
	for i in 6:
		stand_still(game)
		if gnomes.call() > 0:
			break
	eq(gnomes.call(), 1, "a gnome lands")
	eq(state.player.hp, 98, "on the player, for 1 damage")
	var throw := (patchwork.def.behavior as BossBehavior).attacks[2] as ThrowAttack
	eq(throw.interval_for(patchwork, state), 2, "both cages stand: every 2 actions")
	var cages := state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"gnome_cage")
	cages[0].hp = 0
	state.remove_dead_enemies()
	eq(throw.interval_for(patchwork, state), 3, "one cage broken: every 3")
	cages[1].hp = 0
	state.remove_dead_enemies()
	eq([throw.in_reach(patchwork, state), throw.interval_for(patchwork, state)], [true, 4], "no cage left: it still throws, every 4 actions")
	var before: int = gnomes.call()
	patchwork.telegraph = throw.tiles(patchwork, state)
	throw.strike(patchwork, state).execute(patchwork, state)
	eq([gnomes.call(), state.player.hp], [before, 97], "a boulder: damage, but no gnome")


func test_patchwork_leaps_and_the_bridges_fall_in_phase_two() -> void:
	var game := quiet("P.H.H...F")
	var state := game.state
	var patchwork := state.enemies[0]
	var parts := patchwork.def.behavior as BossBehavior
	var collapse := parts.attacks[0] as CollapseAttack
	var leap := parts.attacks[1] as LeapAttack
	eq([collapse.usable(patchwork), leap.usable(patchwork)], [false, false], "above half health: no leap, the bridges hold")
	patchwork.hp = patchwork.max_hp / 2
	eq([collapse.usable(patchwork), leap.usable(patchwork)], [true, true], "at half health both are on")
	state.player.pos = Vector2i(2, 0)
	var bridges_only := CollapseAttack.new()
	bridges_only.throw_player_down = false
	bridges_only.act(patchwork, state).execute(patchwork, state)
	eq([state.tile_at(Vector2i(2, 0)).id, state.tile_at(Vector2i(4, 0)).id], [&"bridge", &"abyss"], "the bridges fall, except where someone stands")
	eq(collapse.is_due(patchwork, state), false, "only once")
	state.player.pos = Vector2i(6, 0)
	state.player.hp = 5
	patchwork.telegraph = leap.tiles(patchwork, state)
	leap.strike(patchwork, state).execute(patchwork, state)
	eq(state.player.hp, 3, "the leap hits for 2")
	check(Grid.manhattan(patchwork.pos, state.player.pos) == 1 and patchwork.stun == 1, "it lands next to the player and rests")


func test_patchwork_throws_the_player_down_and_leaps_after() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"patchwork"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	var state := game.state
	var patchwork := state.main_boss()
	var parts := patchwork.def.behavior as BossBehavior
	state.player.pos = patchwork.pos + Vector2i(0, 1)
	state.player.hp = 9
	patchwork.hp = patchwork.max_hp / 2
	var collapse := parts.attacks[0] as CollapseAttack
	var landing := collapse.landing_for(patchwork, state)
	eq(landing.y >= 7, true, "the landing is down in the arena")
	var action := parts.decide(patchwork, state)
	check(action is UnitActions.ChangeTiles, "at half health it first throws the player down")
	action.execute(patchwork, state)
	eq([state.player.pos, state.player.hp], [landing, 9], "into the middle of the arena, unhurt")
	eq(state.tile_at(Vector2i(6, 5)).id, &"abyss", "and the bridges are gone")
	var leap := parts.decide(patchwork, state)
	check(leap is UnitActions.Telegraph, "then it marks its leap at once")
	leap.execute(patchwork, state)
	check(patchwork.telegraph.has(state.player.pos), "onto the player")
	var landing_action := parts.decide(patchwork, state)
	landing_action.execute(patchwork, state)
	check(Grid.manhattan(patchwork.pos, state.player.pos) <= 1, "and lands next to them")


func test_patchwork_keeps_to_its_platform_but_strikes() -> void:
	var game := quiet("P.HHH.F")
	var state := game.state
	var patchwork := state.enemies[0]
	patchwork.alerted = true
	var parts := patchwork.def.behavior as BossBehavior
	check(parts.base is FencedChaseBehavior, "it chases between attacks")
	eq(parts.base.decide(patchwork, state) is UnitActions.Move, true, "a step towards the player on its own floor")
	patchwork.pos = Vector2i(5, 0)
	eq(parts.base.decide(patchwork, state), null, "but never onto the bridge")
	state.player.pos = Vector2i(4, 0)
	check(parts.base.decide(patchwork, state) is UnitActions.Attack, "a player next to it is struck")


func test_patchwork_plays_its_chamber() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"patchwork"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	var ids := game.state.enemies.map(func(e: Unit) -> String: return String(e.def.id))
	ids.sort()
	eq(ids, ["gnome_cage", "gnome_cage", "patchwork"], "patchwork and two gnome cages")
	eq([game.state.width, game.state.height], [17, 13], "in its chamber")
	eq([game.state.tile_at(Vector2i(6, 4)).id, game.state.tile_at(Vector2i(6, 5)).id, game.state.tile_at(Vector2i(6, 6)).id], [&"bridge", &"bridge", &"bridge"], "with bridges three tiles long")
	check(game.state.seen_tiles.size() == 17 * 13, "the whole chamber is known from the start")
	check(game.state.main_boss().alerted, "and the boss is aware of the player at once")
	check(game.state.exit_sealed(), "the exit is sealed")


func test_beaten_boss_makes_rewards_rarer() -> void:
	var rarities := shipped_rarities()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pool: Array[ItemDef] = []
	for id: StringName in [&"common", &"rare", &"legendary"]:
		var item := ItemDef.new()
		item.rarity = id
		pool.append(item)
	var seen := {}
	for i in 60:
		seen[(RarityPool.roll(pool, rarities, rng, {}, 1) as ItemDef).rarity] = true
	check(not seen.has(&"common"), "one step up: never common")
	check(seen.has(&"rare") and seen.has(&"legendary"), "common becomes rare, rare becomes legendary")
	for i in 20:
		eq((RarityPool.roll(pool, rarities, rng, {}, 5) as ItemDef).rarity, &"legendary", "never past the rarest")

	var game := make("PE.....c", {"rooms_per_run": 3})
	var table: RewardTable = game.config.rewards
	eq(table.tiers_up_for(game.state), 0, "no boss beaten: normal odds")
	game.state.defeated_bosses.append(load("res://data/enemies/boss.tres"))
	eq(table.tiers_up_for(game.state), 1, "a beaten boss: one step rarer")
	var choice := table.make_choice(game.state, game.content)
	check(choice.title.contains("boss beaten"), "and the choice says so")


func test_killing_a_boss_is_remembered() -> void:
	var game := quiet("P..B...")
	var boss := game.state.enemies[0]
	boss.hp = 0
	game.state.remove_dead_enemies()
	eq(game.state.defeated_bosses, [boss.def] as Array[EnemyDef], "the boss counts as beaten")
	var other := quiet("P..c...")
	other.state.enemies[0].hp = 0
	other.state.remove_dead_enemies()
	eq(other.state.defeated_bosses.size(), 0, "a chaser is no boss")


func test_boss_plan_picks_the_boss_per_room() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	eq(cfg.boss_plan, [RoomContext.RANDOM_MINI, RoomContext.RANDOM_MINI, RoomContext.RANDOM_MAIN] as Array[StringName], "shipped: a random mini boss ends rooms 1 and 2, a random main boss room 3")
	cfg.boss_plan = [&"", &"boss"] as Array[StringName]
	eq(RoomContext.planned_boss(cfg, _enemies, 1), null, "an empty entry: no boss")
	eq(RoomContext.planned_boss(cfg, _enemies, 2).id, &"boss", "the named boss")
	eq(RoomContext.planned_boss(cfg, _enemies, 3), null, "past the plan: no boss")
	var design := Design.from_defaults(_base)
	eq(design.boss_plan, _base.boss_plan, "a design starts with the default plan")
	design.set_planned_boss(5, design.enemy_by_symbol("B"))
	eq(design.boss_plan.size(), 5, "the plan grows to the room")
	eq(design.planned_boss(5).id, &"boss", "and names the boss there")
	design.set_planned_boss(1, null)
	eq([design.planned_boss(1), design.make_config(_base).boss_plan[0]], [null, &""], "no boss in room 1, in the design and its game")
	check(design.bosses().all(func(e: EnemyDef) -> bool: return e.is_boss()) and design.bosses().size() == _enemies.filter(func(e: EnemyDef) -> bool: return e.is_boss()).size(), "the design's boss types are the shipped bosses")


func test_random_plan_entries_pick_a_boss_of_their_kind_per_run() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	var minis: Array[StringName] = []
	var mains := {}
	for run_seed in range(1, 31):
		var first := RoomContext.planned_boss(cfg, _enemies, 1, run_seed)
		var second := RoomContext.planned_boss(cfg, _enemies, 2, run_seed)
		var last := RoomContext.planned_boss(cfg, _enemies, 3, run_seed)
		check(first.boss == EnemyDef.BossKind.MINI and second.boss == EnemyDef.BossKind.MINI and last.boss == EnemyDef.BossKind.MAIN, "seed %d: mini, mini, main" % run_seed)
		check(first != second, "seed %d: two different mini bosses" % run_seed)
		eq(RoomContext.planned_boss(cfg, _enemies, 3, run_seed), last, "seed %d: the same pick every time" % run_seed)
		if not minis.has(first.id):
			minis.append(first.id)
		mains[last.id] = true
	eq(minis.size(), _enemies.filter(func(e: EnemyDef) -> bool: return e.boss == EnemyDef.BossKind.MINI).size(), "every mini boss comes up")
	eq(mains.size(), _enemies.filter(func(e: EnemyDef) -> bool: return e.boss == EnemyDef.BossKind.MAIN).size(), "every main boss comes up")
	var design := Design.from_defaults(_base)
	design.set_plan_entry(1, RoomContext.RANDOM_MAIN)
	eq([design.plan_entry(1), design.planned_boss(1)], [RoomContext.RANDOM_MAIN, null], "a design keeps a random entry, with no boss fixed")


func test_design_from_before_the_boss_plan_is_upgraded() -> void:
	var path := "user://_test_design_v8.tres"
	var old := Design.from_defaults(_base)
	old.version = 8
	old.boss_plan.clear()
	eq(old.save(path), OK, "saved as it was before the boss plan")
	var text := FileAccess.get_file_as_string(path).replace("boss = 1", "boss_room_only = true")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq(loaded.boss_plan, _base.boss_plan, "it gets the default plan")
	eq(loaded.enemy_by_symbol("B").boss, EnemyDef.BossKind.MINI, "its boss marked for the boss room is a mini boss")

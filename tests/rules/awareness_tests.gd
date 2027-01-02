extends "res://tests/rules_test.gd"

# --- vision ------------------------------------------------------------------

func test_walls_block_sight_and_alerting() -> void:
	var game := classic("P#c\n...")
	eq(game.state.is_visible(Vector2i(2, 0)), false, "tile behind wall hidden")
	eq(game.state.enemies[0].alerted, false, "unseen enemy stays unaware")
	moves(game, "D")
	moves(game, "R")
	eq(game.state.is_visible(Vector2i(2, 0)), true, "visible around the corner")
	eq(game.state.enemies[0].alerted, true, "alerted once it sees the player")


func test_enemy_out_of_sight_stays_unaware() -> void:
	var game := classic("P.......s\n.........")
	moves(game, "D")
	eq(game.state.enemies[0].alerted, false, "unaware beyond its sight range")
	eq(game.state.enemies[0].pos, Vector2i(8, 0), "an enemy without an idle pattern stands still")


# --- awareness and idle patterns ---------------------------------------------

const POCKET_ROOM := """
.#####
.#####
P....c
"""
const OPEN_FIELD := """
......
P.....
......
.....k
"""
const EXIT_ROOM := """
....E....
.........
.........
....c....
.........
.........
.........
P........
"""
const GUARDED_ROOM := """
P#.....EE
##.......
.........
.....B...
.........
"""
const ENEMY_WITH_ACTIVATION_RANGE := """[gd_resource type="Resource" script_class="EnemyDef" load_steps=2 format=3]

[ext_resource type="Script" path="res://src/core/enemies/enemy_def.gd" id="1"]

[resource]
script = ExtResource("1")
id = &"old"
activation_range = 7.0
"""


func with_enemy(room: String, symbol: String, pos: Vector2i) -> String:
	var rows := RoomLoader.parse_rows(room)
	rows[pos.y] = rows[pos.y].substr(0, pos.x) + symbol + rows[pos.y].substr(pos.x + 1)
	return "\n".join(rows)


## Gives the enemy its own copy of its type, so a test can change it.
func own_def(unit: Unit) -> EnemyDef:
	unit.def = unit.def.duplicate() as EnemyDef
	return unit.def


func test_each_enemy_type_has_its_own_sight_range() -> void:
	var game := quiet("P.....c")
	var chaser := game.state.enemies[0]
	chaser.stun = 99
	eq([game.state.is_visible(chaser.pos), chaser.alerted], [true, false], "the player sees a chaser six tiles away first")
	moves(game, "R")
	eq([chaser.alerted, chaser.last_seen], [true, Vector2i(1, 0)], "at five tiles it notices them")
	eq(quiet("P.....k").state.enemies[0].alerted, true, "a kiter sees as far as the player")
	eq(quiet("P......s").state.enemies[0].alerted, false, "no enemy sees farther than the player")
	eq(quiet("P......s", {"enemy_sight_capped_by_vision": false}).state.enemies[0].alerted, true, "unless the rule lets it")


func test_alerted_enemy_searches_then_gives_up() -> void:
	var game := quiet(POCKET_ROOM)
	var chaser := game.state.enemies[0]
	var lost := record_events(game, &"lost_track")
	eq(chaser.alerted, true, "sees the player down the corridor")
	moves(game, "U")
	eq([chaser.alerted, chaser.unseen_steps, chaser.pos], [true, 1, Vector2i(4, 2)], "out of sight: walks to where it saw them")
	moves(game, "U")
	stand_still(game)
	eq([chaser.alerted, chaser.unseen_steps, chaser.pos], [true, 3, Vector2i(2, 2)], "searches for as long as its pursuit steps")
	eq(lost.size(), 0, "has not given up yet")
	stand_still(game)
	eq(lost.size(), 1, "then it loses track")


func test_enemy_reports_noticing_the_player_once() -> void:
	var game := quiet("P#c\n...")
	game.state.enemies[0].stun = 99
	var noticed := record_events(game, &"alerted")
	stand_still(game)
	eq(noticed.size(), 0, "nothing to report behind the wall")
	moves(game, "D")
	stand_still(game, 2)
	eq(noticed.size(), 1, "reported when it notices, not while it keeps watching")


func test_pursuit_steps_zero_gives_up_at_once() -> void:
	var game := quiet(POCKET_ROOM)
	var chaser := game.state.enemies[0]
	own_def(chaser).pursuit_steps = 0
	moves(game, "U")
	eq([chaser.alerted, chaser.last_seen], [false, GameState.NO_TILE], "unaware on its first action without sight")


func test_hit_by_the_player_counts_as_a_sighting() -> void:
	var game := quiet("P........s")
	var shooter := game.state.enemies[0]
	shooter.hp = 5
	game.state.damage_unit(shooter, 1)
	eq(shooter.alerted, false, "damage from the terrain tells it nothing")
	var killed := quiet("P........s")
	var noticed := record_events(killed, &"alerted")
	killed.state.damage_unit(killed.state.enemies[0], 99, killed.state.player)
	eq(noticed.size(), 0, "a killed enemy notices nothing")
	game.state.damage_unit(shooter, 1, game.state.player)
	eq([shooter.alerted, shooter.last_seen], [true, Vector2i(0, 0)], "a hit by the player tells it where they stand")
	stand_still(game)
	eq(shooter.pos, Vector2i(8, 0), "and it comes looking")
	var deaf := quiet("P........s", {"damage_alerts_enemies": false})
	deaf.state.damage_unit(deaf.state.enemies[0], 1, deaf.state.player)
	eq(deaf.state.enemies[0].alerted, false, "not with the rule off")


func test_telegraphed_attack_is_carried_out_whatever_the_enemy_knows() -> void:
	var game := quiet(".........\nP.......B\n.........")
	var boss := game.state.enemies[0]
	eq(boss.alerted, false, "the boss has not seen the player")
	boss.telegraph = [Vector2i(7, 1)] as Array[Vector2i]
	boss.memory[BossBehavior.ARMED] = 0
	stand_still(game)
	eq(boss.telegraph.size(), 0, "no warning stays on the board")


func test_enemy_phase_pauses_for_an_idle_enemy_in_view() -> void:
	var game := quiet("P.....c")
	game.pause_before_enemies = true
	stand_still(game)
	eq(game.is_enemy_phase_pending(), true, "a wandering chaser in view is shown acting")


func test_unaware_chaser_wanders() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "c", Vector2i(6, 2)))
	var chaser := game.state.enemies[0]
	var visited := {chaser.pos: true}
	var longest_step := 0
	for i in 20:
		var before := chaser.pos
		stand_still(game)
		longest_step = maxi(longest_step, Grid.manhattan(before, chaser.pos))
		visited[chaser.pos] = true
	eq(chaser.alerted, false, "never sees the hidden player")
	eq(longest_step, 1, "one tile per action")
	check(visited.size() >= 3, "it gets around (%d tiles)" % visited.size())


func test_leashed_wanderer_stays_near_its_post() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "c", Vector2i(5, 2)))
	var chaser := game.state.enemies[0]
	var leashed := WanderBehavior.new()
	leashed.leash = 2
	leashed.rest_steps = 0
	own_def(chaser).idle = leashed
	var farthest := 0
	for i in 20:
		stand_still(game)
		var offset := chaser.pos - chaser.post
		farthest = maxi(farthest, maxi(absi(offset.x), absi(offset.y)))
	check(farthest >= 1 and farthest <= leashed.leash, "moves, and no farther than its leash (%d)" % farthest)


func test_kiter_paces_along_its_post() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "k", Vector2i(4, 2)))
	var kiter := game.state.enemies[0]
	var columns := []
	for i in 11:
		stand_still(game)
		columns.append(kiter.pos.x)
	eq(columns, [5, 6, 6, 6, 5, 4, 3, 2, 2, 2, 3], "two tiles to either side of its post, resting before it turns")
	eq([kiter.pos.y, kiter.alerted], [2, false], "on its row, unaware")


func test_pacing_enemy_returns_to_its_post() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "k", Vector2i(4, 2)))
	var kiter := game.state.enemies[0]
	kiter.pos = Vector2i(4, 0)
	stand_still(game, 2)
	eq(kiter.pos, kiter.post, "walks back before it paces on")


func test_patrol_walks_between_its_stops() -> void:
	var game := quiet("P#...c...")
	var guard := game.state.enemies[0]
	var patrol := PatrolBehavior.new()
	patrol.stops = 2
	patrol.radius = 2
	patrol.rest_steps = 1
	own_def(guard).idle = patrol
	var columns := []
	for i in 8:
		stand_still(game)
		columns.append(guard.pos.x)
	eq(columns, [5, 6, 7, 7, 6, 5, 5, 6], "from its post to the farthest tile in reach and back, resting on each")


func test_boss_patrols_around_the_exit() -> void:
	var game := quiet(GUARDED_ROOM)
	var boss := game.state.enemies[0]
	var stood_on_stop := false
	var stood_on_exit := false
	for i in 12:
		stand_still(game)
		stood_on_exit = stood_on_exit or game.state.tile_at(boss.pos).is_exit()
		var walked: Array = boss.memory[PatrolBehavior.ROUTE]
		stood_on_stop = stood_on_stop or walked.has(boss.pos)
	var route: Array = boss.memory[PatrolBehavior.ROUTE]
	var to_exit := Pathing.distances_from(game.state, game.state.exit_tiles(), false)
	eq([route.size(), boss.alerted], [3, false], "three stops, walked unaware")
	for stop: Vector2i in route:
		check(to_exit[stop] <= 3 and not game.state.tile_at(stop).is_exit(), "stop %s is near the exit, not on it" % stop)
	check(stood_on_stop, "it reaches its stops")
	eq(stood_on_exit, false, "and never walks over the exit")


func test_restarted_room_repeats_idle_walks() -> void:
	var game := quiet("P..\n...\n..c")
	var idle_seed := game.state.idle_rng.seed
	game.config.random_seed = 0
	game._restart_room(item(heal(1)))
	eq(game.state.idle_rng.seed, idle_seed, "same draws for idle enemies")


func test_searching_enemy_stops_beside_hazard() -> void:
	var game := quiet("P#^..c")
	var chaser := game.state.enemies[0]
	chaser.last_seen = Vector2i(2, 0)
	check(chaser.def.behavior.search(chaser, game.state) != null, "walks toward a hazard the player stood on")
	chaser.pos = Vector2i(3, 0)
	eq(chaser.def.behavior.search(chaser, game.state), null, "but does not step onto it")


func test_turret_reloads_out_of_sight() -> void:
	var game := quiet(".#####\nP....t")
	stand_still(game)
	eq(game.state.projectiles.size(), 1, "first shot")
	moves(game, "U")
	eq(game.state.enemies[0].unseen_steps, 1, "the player is hidden")
	stand_still(game)
	moves(game, "D")
	eq(game.state.projectiles.size(), 2, "ready again after its fire interval")


func test_turret_fires_and_never_moves() -> void:
	var game := quiet("P....t\n......")
	var turret := game.state.enemies[0]
	eq(turret.alerted, true, "sees the player")
	stand_still(game)
	eq(game.state.projectiles.size(), 1, "fires along its row")
	moves(game, "D")
	stand_still(game, 3)
	eq(turret.pos, Vector2i(5, 0), "does not move to line up")
	eq(turret.def.behavior.search(turret, game.state), null, "and waits when the player is out of sight")


func test_kiter_lines_up_from_afar() -> void:
	var game := quiet(OPEN_FIELD)
	var kiter := game.state.enemies[0]
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 2), "closes the smaller offset first")
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 1), "into the player's row")
	stand_still(game)
	eq([kiter.pos, game.state.projectiles.size()], [Vector2i(5, 1), 1], "and fires from there")


func test_kiter_backs_off_and_does_not_close_in() -> void:
	var game := quiet(".......\n..P....\n...k...")
	var kiter := game.state.enemies[0]
	stand_still(game)
	eq(kiter.pos, Vector2i(4, 2), "two steps from the player is too close: it backs off")
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 2), "goes round to a firing line at its distance")
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 1), "lined up three steps away")
	eq(kiter.def.behavior.search(kiter, game.state), null, "out of sight it holds its tile")


func test_cornered_kiter_lines_up_anyway() -> void:
	var game := quiet("k..\n.P.\n...")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(1, 0), "no way back: steps into a firing line")
	stand_still(game)
	eq(game.state.player.hp, 2, "and fires")


func test_guard_strikes_two_steps_away() -> void:
	var game := quiet("P.B")
	stand_still(game)
	eq([game.state.player.hp, game.state.enemies[0].pos], [2, Vector2i(2, 0)], "hits without stepping closer")


func test_guard_is_not_led_away_from_the_exit() -> void:
	var game := quiet("E...B..P")
	stand_still(game, 3)
	eq(game.state.enemies[0].pos, Vector2i(2, 0), "beyond its leash it goes back to block the way")


func test_guard_beyond_leash_returns_to_player_at_the_exit() -> void:
	var game := quiet("E.P.....B")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(7, 0), "comes back instead of freezing")


func test_guard_does_not_chase_around_hazard() -> void:
	var game := quiet("P.^B..E\n.......")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(4, 0), "blocks the way when the step toward the player is a detour")


func test_slam_countdown_waits_for_player_in_range() -> void:
	var game := quiet("E.B....P")
	var boss := game.state.enemies[0]
	var telegraphed := false
	for i in 8:
		stand_still(game)
		telegraphed = telegraphed or not boss.telegraph.is_empty()
	eq([boss.alerted, telegraphed], [true, false], "sees the player, but does not slam into the air")


func test_guard_blocks_the_way_to_the_exit() -> void:
	var game := quiet(EXIT_ROOM)
	var guard := game.state.enemies[0]
	var def := own_def(guard)
	def.behavior = GuardBehavior.new()
	def.idle = null
	def.sight_range = 6.0
	game.state.update_awareness()
	eq(guard.alerted, true, "sees the player across the room")
	moves(game, "R")
	eq(guard.pos, Vector2i(4, 2), "goes to stand two steps in front of the exit")
	moves(game, "R")
	eq(guard.pos, Vector2i(4, 2), "and holds there while the player is far")
	game.state.player.pos = Vector2i(4, 6)
	moves(game, "U")
	eq(guard.pos, Vector2i(4, 3), "within its engage distance it attacks like a chaser")


func test_enemy_from_before_sight_range_keeps_its_range() -> void:
	var path := "user://_test_old_enemy.tres"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(ENEMY_WITH_ACTIVATION_RANGE)
	file.close()
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EnemyDef
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded != null:
		eq(loaded.sight_range, 7.0, "its activation range became its sight range")


func test_design_from_before_idle_patterns_is_upgraded() -> void:
	var path := "user://_test_design_v7.tres"
	var old := Design.from_defaults(_base)
	old.version = 7
	var kept: Array[EnemyDef] = []
	for enemy in old.enemies:
		if enemy.id != &"turret" and enemy.id != &"kiter":
			enemy.idle = null
			kept.append(enemy)
	old.enemies = kept
	old.tile_by_symbol("E").enemies_avoid = false
	eq(old.save(path), OK, "saved as it was before idle patterns")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq([loaded.version, loaded.enemies.size()], [Design.VERSION, ContentLoader.load_dir(_base.enemies_dir, EnemyDef).size()], "current, with every shipped enemy type added")
	check(loaded.enemy_by_symbol("t") != null and loaded.enemy_by_symbol("k") != null, "under their own symbols")
	check(loaded.enemy_by_symbol("c").idle is WanderBehavior, "the chaser gets its wandering")
	check(loaded.enemy_by_symbol("B").idle is PatrolBehavior, "the boss its patrol")
	eq(loaded.enemy_by_symbol("s").idle, null, "the shooter keeps standing")
	eq(loaded.tile_by_symbol("E").enemies_avoid, true, "and enemies keep off the exit")

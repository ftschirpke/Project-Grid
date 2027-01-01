extends "res://tests/rules_test.gd"

# --- combat ------------------------------------------------------------------

func test_loop_kills_chaser_and_wins() -> void:
	var game := classic("....\n....\n.Pc.\n....")
	game.state.enemies[0].stun = 99
	moves(game, "ULDR") # ends where it started, facing right at the chaser
	eq(game.state.enemies.size(), 0, "chaser removed")
	eq(game.state.status, GameState.Status.WON, "all enemies dead wins")


func test_lstrike_damages_and_stuns() -> void:
	var game := classic("...s.\n..s..\nP....\n.....")
	var beside := game.state.enemies[0] if game.state.enemies[0].pos == Vector2i(2, 1) else game.state.enemies[1]
	var far := game.state.enemies[0] if beside == game.state.enemies[1] else game.state.enemies[1]
	beside.stun = 1 # keep it from firing on the first step
	far.alerted = false
	moves(game, "UR") # ends on (1,1) facing right
	eq(beside.hp, 1, "directly in front: 1 damage")
	eq(beside.stun, 0, "and stunned (consumed by the skipped action)")
	eq(far.hp, 1, "tip of the cone: 1 damage")
	eq(game.state.projectiles.size(), 0, "stunned shooter did not fire")


func test_stunned_enemy_skips_one_action() -> void:
	var game := classic("P...\n....\n....\n...c")
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
	chaser.stun = 1
	moves(game, "R")
	eq(chaser.pos, Vector2i(3, 3), "skipped its action")
	moves(game, "L")
	check(chaser.pos != Vector2i(3, 3), "acts again afterwards")


func test_shooter_fires_stepping_projectile() -> void:
	var game := classic(".P.....s", {"win_on_all_enemies_dead": false, "enemy_sight_capped_by_vision": false})
	moves(game, "L")
	eq(game.state.projectiles.size(), 1, "fired when lined up")
	eq(game.state.projectiles[0].pos, Vector2i(6, 0), "projectile advanced one tile")
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "fire interval respected")
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "fire interval respected")
	eq(game.state.player.hp, 3, "not hit yet")
	moves(game, "R") # player (3,0), first projectile enters the tile
	eq(game.state.player.hp, 2, "projectile hit")
	eq(game.state.projectiles.size(), 1, "old projectile gone, new one fired after 3 steps")


func test_projectile_swap_hits_and_sidestep_dodges() -> void:
	var swap := classic(".P....", NO_KILL_WIN)
	swap.state.spawn_projectile(Vector2i(2, 0), L, 1, 1)
	moves(swap, "R")
	eq(swap.state.player.hp, 2, "swapping tiles is a hit")
	eq(swap.state.projectiles.size(), 0, "projectile destroyed")

	var dodge := classic(".P....\n......", NO_KILL_WIN)
	dodge.state.spawn_projectile(Vector2i(2, 0), L, 1, 1)
	moves(dodge, "D")
	eq(dodge.state.player.hp, 3, "stepping aside dodges")
	eq(dodge.state.projectiles[0].pos, Vector2i(1, 0), "projectile flew on")


func test_projectile_destroyed_by_wall() -> void:
	var game := classic("P..\n#..", NO_KILL_WIN)
	game.state.spawn_projectile(Vector2i(2, 1), L, 1, 1)
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "still flying")
	moves(game, "R")
	eq(game.state.projectiles.size(), 0, "destroyed by the wall")


func test_boss_telegraphs_then_slams() -> void:
	var game := quiet(".......\nP..B...\n.......")
	game.state.player.hp = 99
	var boss := game.state.enemies[0]
	var telegraphed := false
	var cleared_after := false
	for i in 8:
		stand_still(game)
		if not boss.telegraph.is_empty():
			telegraphed = true
		elif telegraphed:
			cleared_after = true
	check(telegraphed, "boss marked tiles")
	check(cleared_after, "telegraph resolved on a later step")


func test_telegraph_tells_the_damage_and_who_attacks() -> void:
	var game := quiet(".......\nP..B...\n.......")
	game.state.player.hp = 99
	var boss := game.state.enemies[0]
	for i in 8:
		stand_still(game)
		if not boss.telegraph.is_empty():
			break
	check(not boss.telegraph.is_empty(), "the boss telegraphs")
	if boss.telegraph.is_empty():
		return
	var marked := boss.telegraph[0]
	eq(boss.telegraph_damage, 2, "the telegraph carries the slam damage")
	eq(game.state.attackers_of(marked), [boss] as Array[Unit], "the boss attacks the marked tile")
	eq(game.state.threat_at(marked), 2, "two damage land there")
	eq(game.state.threat_at(Vector2i(0, 0)), 0, "nothing on unmarked tiles")
	var player := game.state.player
	player.pos = marked
	player.hp = 3
	eq(game.state.threatened_health(), 2, "standing there costs two health")
	player.shield = 1
	eq(game.state.threatened_health(), 1, "the shield takes one")
	player.shield = 0
	player.hp = 1
	eq(game.state.threatened_health(), 1, "never more than the health left")
	UnitActions.Attack.new(boss.telegraph.duplicate(), 2).execute(boss, game.state)
	eq([boss.telegraph.size(), boss.telegraph_damage], [0, 0], "the attack clears the telegraph and its damage")


# --- win and lose ------------------------------------------------------------

func test_exit_wins() -> void:
	var game := classic("PE.....c")
	moves(game, "R")
	eq(game.state.status, GameState.Status.WON, "exit wins")


func test_player_advantage_on_simultaneous_resolution() -> void:
	var game := classic("cPE")
	game.state.player.hp = 1
	moves(game, "R")
	eq(game.state.status, GameState.Status.WON, "win is checked before enemies act")
	eq(game.state.player.hp, 1, "the adjacent chaser never attacked")

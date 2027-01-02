extends "res://tests/rules_test.gd"

# --- two-move turns and spear attacks ----------------------------------------

const ROW_ROOM := """
........
........
........
"""


func test_enemies_act_once_per_two_moves() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
	moves(game, "R")
	eq(chaser.pos, Vector2i(7, 2), "first move: the world waits")
	eq(game.state.history.turn_step, 1, "one move into the turn")
	moves(game, "D")
	check(chaser.pos != Vector2i(7, 2), "second move: enemies act")
	eq(game.state.history.turn_count, 1, "one turn completed")
	eq(game.state.history.turn_step, 0, "next turn starts")


func test_spear_throw_hits_three_tiles_ahead() -> void:
	var game := make("P...sss", NO_KILL_WIN)
	for e in game.state.enemies:
		e.stun = 99
	var fired := record_abilities(game)
	moves(game, "RR") # ends on (2,0) facing right
	eq(fired.get(2), ["Spear Throw"], "two moves in one direction")
	var hp: Array = game.state.enemies.map(func(e: Unit) -> int: return e.hp)
	eq(hp, [1, 1, 2], "tiles 1 to 3 ahead take 1 damage, the 4th is untouched")


func test_spear_thrust_back_and_forth() -> void:
	var game := make("..P.c..")
	game.state.enemies[0].stun = 99
	var fired := record_abilities(game)
	moves(game, "LR") # back on (2,0), the second move faces right
	eq(fired.get(2), ["Spear Thrust"], "step and step back")
	eq(game.state.enemies.size(), 0, "2 damage two tiles ahead kills a chaser")
	eq(game.state.status, GameState.Status.WON, "all enemies dead wins")

	var reverse := make("c.P....", NO_KILL_WIN)
	reverse.state.enemies[0].stun = 99
	moves(reverse, "RL")
	eq(reverse.state.enemies.size(), 0, "right then left strikes to the left")


func test_spear_attacks_rotate() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	var throw := game.state.loadout.find_ability(&"spear_throw")
	var tiles: Array = game.state.effect_tiles(throw, Vector2i(4, 1), 1)
	tiles.sort()
	eq(tiles, [Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1)], "throw facing right")
	var thrust := game.state.loadout.find_ability(&"spear_thrust")
	tiles = game.state.effect_tiles(thrust, Vector2i(4, 1), 2)
	tiles.sort()
	eq(tiles, [Vector2i(4, 2)], "thrust facing down, clipped at the room edge")


func test_patterns_cross_the_turn_boundary() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	game.state.player.pos = Vector2i(0, 1)
	var fired := record_abilities(game)
	moves(game, "UR")
	eq(fired.size(), 0, "a corner fires nothing")
	eq(game.preview(R).ends_turn, false, "the next move is the first of a turn")
	eq(game.preview(R).hits[0].ability.id, &"spear_throw", "and the preview shows the throw")
	eq(game.state.history.progress(game.state.loadout.find_ability(&"spear_throw")), 1, "one move of the throw is walked")
	moves(game, "R") # R, R straddles the two turns
	eq(fired.get(3), ["Spear Throw"], "started in one turn, finished in the next")
	eq(game.state.history.turn_step, 1, "mid-turn: the enemies have not acted")
	eq(game.preview(R).hits.size(), 0, "a third step cannot reuse the throw's moves")
	eq(game.preview(L).hits[0].ability.id, &"spear_thrust", "but another ability can share its last move")


func test_turn_end_switch_keeps_patterns_inside_the_turn() -> void:
	var rules := NO_KILL_WIN.duplicate()
	rules["abilities_only_at_turn_end"] = true
	var game := make(ROW_ROOM, rules)
	game.state.player.pos = Vector2i(0, 1)
	eq(game.preview(R).hits.size(), 0, "the first move of a turn previews nothing")
	var fired := record_abilities(game)
	moves(game, "URRD") # R, R straddles the two turns
	eq(fired.size(), 0, "no spear throw across turns")
	moves(game, "LR") # U-turn inside one turn
	eq(fired.get(6), ["Spear Thrust"], "inside a turn it fires")


func test_turning_a_corner_fires_nothing() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	var fired := record_abilities(game)
	moves(game, "DRUR") # two corners
	eq(fired.size(), 0, "a corner is pure movement")


func test_preview_in_two_move_turns() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	game.state.player.pos = Vector2i(3, 1)
	var first := game.preview(R)
	eq(first.ends_turn, false, "first move does not end the turn")
	eq(first.hits.size(), 0, "so it fires nothing")
	moves(game, "R")
	eq(game.preview(R).hits[0].ability.id, &"spear_throw", "same direction: throw")
	eq(game.preview(L).hits[0].ability.id, &"spear_thrust", "back again: thrust")
	eq(game.preview(U).hits.size(), 0, "corner: nothing")
	eq(game.preview(U).ends_turn, true, "but it ends the turn")


func test_chaser_steps_then_strikes_ahead() -> void:
	var game := make("P.c\n...", NO_KILL_WIN)
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
	moves(game, "DU") # thrust points up and misses; player back on (0,0)
	eq(chaser.pos, Vector2i(1, 0), "chaser stepped once")
	eq(game.state.player.hp, 2, "and struck the tile ahead: 1 damage")
	moves(game, "DU")
	eq(chaser.pos, Vector2i(1, 0), "adjacent: attacks without stepping")
	eq(game.state.player.hp, 1, "1 damage")


func test_chaser_strike_only_in_walking_direction() -> void:
	var game := make("P..\n...\n..c", NO_KILL_WIN)
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
	game.state.player.pos = Vector2i(1, 0)
	moves(game, "LR") # chaser walks one step, the player is not straight ahead
	eq(Grid.manhattan(chaser.pos, Vector2i(1, 0)), 2, "chaser moved one tile closer")
	eq(game.state.player.hp, 3, "no strike around a corner")


func test_hazard_only_counts_at_turn_end() -> void:
	var through := make("P^..", NO_KILL_WIN)
	moves(through, "RR")
	eq(through.state.player.hp, 3, "passing over a hazard mid-turn is safe")
	var stay := make("P.^.", NO_KILL_WIN)
	moves(stay, "RR")
	eq(stay.state.player.hp, 2, "ending the turn on it hurts")


func test_walking_into_a_projectile_hits() -> void:
	var game := make("P....", NO_KILL_WIN)
	game.state.spawn_projectile(Vector2i(1, 0), R, 1, 1)
	moves(game, "R")
	eq(game.state.player.hp, 2, "hit on entering its tile, mid-turn")
	eq(game.state.projectiles.size(), 0, "projectile destroyed")


# --- separate enemy phase (view toggle) --------------------------------------

func test_enemy_phase_pauses_and_resumes() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
	moves(game, "R")
	eq(game.is_enemy_phase_pending(), false, "no pause after the first move")
	moves(game, "D")
	eq(game.is_enemy_phase_pending(), true, "paused after the second move")
	eq(game.state.player.pos, Vector2i(1, 1), "the player's moves are done")
	eq(chaser.pos, Vector2i(7, 2), "enemies have not acted yet")
	eq(game.try_move(R), false, "no input while the enemy phase is pending")
	eq(game.resume_enemy_phase(), true, "resumed")
	check(chaser.pos != Vector2i(7, 2), "enemies acted")
	eq(game.is_enemy_phase_pending(), false, "nothing pending afterwards")
	eq(game.state.history.turn_count, 1, "turn completed")
	eq(game.resume_enemy_phase(), false, "nothing to resume")


func test_enemy_phase_skipped_when_nothing_acts() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	moves(game, "RD")
	eq(game.is_enemy_phase_pending(), false, "unaware enemies out of view: no pause")


func test_enemy_phase_pause_does_not_change_the_outcome() -> void:
	var room := "P....\n.....\n..c.s\n....."
	var results := []
	for pause in [false, true]:
		var game := make(room, NO_KILL_WIN)
		game.pause_before_enemies = pause
		for e in game.state.enemies:
			game.state.alert(e)
		for c in "RRDULRDD":
			game.try_move("URDL".find(c))
			while game.is_enemy_phase_pending():
				game.resume_enemy_phase()
		var enemies: Array = game.state.enemies.map(func(e: Unit) -> Array: return [e.pos, e.hp])
		results.append([game.state.player.pos, game.state.player.hp, enemies, game.state.projectiles.size(), game.state.history.turn_count])
	eq(results[1], results[0], "same board with and without the pause")


func test_enemy_phase_pause_inside_slow_terrain() -> void:
	var game := make("P~..\n....\n...c", NO_KILL_WIN)
	game.pause_before_enemies = true
	game.state.alert(game.state.enemies[0])
	moves(game, "D") # first move of the turn
	moves(game, "U") # second move ends the turn
	eq(game.is_enemy_phase_pending(), true, "paused")
	game.resume_enemy_phase()
	moves(game, "R") # wading takes both steps of the next turn; the second ends it
	eq(game.is_enemy_phase_pending(), true, "paused on the wading move's second step")
	eq(game.state.player.pos, Vector2i(1, 0), "player arrived in the slow tile")
	game.resume_enemy_phase()
	eq(game.state.reserved_tile, GameState.NO_TILE, "reservation released afterwards")


func test_restart_clears_pending_enemy_phase() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	game.state.alert(game.state.enemies[0])
	moves(game, "RD")
	game.restart()
	eq(game.is_enemy_phase_pending(), false, "restart drops the pause")
	eq(game.try_move(R), true, "input works again")


func test_turn_moves_used_counts_up_and_starts_over() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	eq(game.state.history.turn_length(), 2, "two moves per turn")
	eq(game.state.history.steps_used(), 0, "none used at the start")
	moves(game, "L")
	eq(game.state.history.steps_used(), 0, "a rejected move uses none")
	moves(game, "R")
	eq(game.state.history.steps_used(), 1, "one used after the first move")
	moves(game, "D")
	eq(game.state.history.steps_used(), 0, "the next turn starts with none used")


func test_turn_moves_used_while_enemy_phase_pending() -> void:
	var game := make("P~......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	game.state.alert(game.state.enemies[0])
	moves(game, "DU")
	eq(game.state.history.steps_used(), 2, "all used while the enemies are still to act")
	game.resume_enemy_phase()
	eq(game.state.history.steps_used(), 0, "none used once they have acted")
	moves(game, "R")
	eq(game.state.history.steps_used(), 2, "wading into slow terrain uses both")


func test_turn_moves_used_with_one_move_per_turn() -> void:
	var game := make("P.......\n........\n.......c", {"win_on_all_enemies_dead": false, "player_moves_per_turn": 1})
	game.pause_before_enemies = true
	game.state.alert(game.state.enemies[0])
	eq(game.state.history.turn_length(), 1, "one move per turn")
	moves(game, "R")
	eq(game.state.history.steps_used(), 1, "used while the enemies are still to act")


# --- movement and time -------------------------------------------------------

func test_invalid_move_costs_nothing() -> void:
	var game := classic("P.\n..", NO_KILL_WIN)
	eq(game.try_move(U), false, "off-grid move rejected")
	eq(game.try_move(L), false, "off-grid move rejected")
	eq(game.state.step_count, 0, "no step passed")
	eq(game.state.history.moves.size(), 0, "history untouched")
	var walled := classic("P#\n..", NO_KILL_WIN)
	eq(walled.try_move(R), false, "wall rejected")
	eq(walled.state.step_count, 0, "no step passed")


func test_move_into_enemy_is_invalid_by_default() -> void:
	var game := classic("Pc\n..")
	game.state.enemies[0].stun = 99
	eq(game.try_move(R), false, "enemy tile rejected")
	eq(game.state.step_count, 0, "no step passed")


func test_boxed_in_passes_turn_and_chaser_attacks() -> void:
	var game := classic("P..c")
	moves(game, "R") # chaser steps next to the player and strikes ahead
	eq(game.state.enemies[0].pos, Vector2i(2, 0), "chaser approached")
	eq(game.state.player.hp, 2, "struck right after its step")
	moves(game, "L") # chaser follows and strikes again; player is now boxed in
	eq(game.state.player.hp, 1, "moving away one tile is not enough")
	eq(game.try_move(R), true, "boxed in: key press passes the turn")
	eq(game.state.history.moves.size(), 2, "passed turn is not in the history")
	eq(game.state.status, GameState.Status.LOST, "adjacent chaser attacks, lost at zero health")


func test_boxed_in_lose_variant() -> void:
	var game := classic("P..c", {"boxed_in": GameRules.BoxedIn.LOSE})
	moves(game, "RLR")
	eq(game.state.status, GameState.Status.LOST, "boxed in counts as a loss")


func test_boxed_in_nothing_variant() -> void:
	var game := make("P#", {"boxed_in": GameRules.BoxedIn.NOTHING, "win_on_all_enemies_dead": false})
	eq(game.try_move(R), false, "the key press does nothing")
	eq([game.state.step_count, game.state.status], [0, GameState.Status.PLAYING], "no time passes")


func test_pass_while_boxed_in_is_one_move_of_the_turn() -> void:
	var game := make("P#...", NO_KILL_WIN)
	var projectile := game.state.spawn_projectile(Vector2i(2, 0), R, 1, 1)
	moves(game, "R")
	eq([game.state.history.steps_used(), projectile.pos], [1, Vector2i(2, 0)], "the world waits for the second move")
	moves(game, "R")
	eq([game.state.history.turn_count, projectile.pos], [1, Vector2i(3, 0)], "two passes make a turn")


# --- slow terrain in time ----------------------------------------------------

func test_slow_tile_takes_its_cost_in_steps() -> void:
	var game := make("P~..", NO_KILL_WIN)
	var mud: TileDef = tile(&"slow").duplicate()
	mud.move_cost = 3
	game.state.set_tile(Vector2i(1, 0), mud)
	eq(game.preview(R).ends_turn, false, "three steps end inside the second turn")
	moves(game, "R")
	eq([game.state.step_count, game.state.history.turn_count, game.state.history.steps_used()], [3, 1, 1], "one turn and one move of the next")
	eq(game.state.history.moves.size(), 1, "one history entry")
	eq(game.preview(R).ends_turn, true, "one more step ends the second turn")


func test_player_killed_while_wading_does_not_arrive() -> void:
	var game := quiet("P~.\n...")
	game.state.player.hp = 1
	game.state.spawn_projectile(Vector2i(0, 1), U, 1, 1)
	moves(game, "R")
	eq(game.state.status, GameState.Status.LOST, "hit in the first step")
	eq([game.state.player.pos, game.state.history.moves.size(), game.state.step_count], [Vector2i(0, 0), 0, 1], "the second step never runs")
	eq(game.try_move(D), false, "no input after the loss")


func test_restart_during_a_wade_drops_its_remaining_steps() -> void:
	var game := quiet("P~.\n...")
	game.pause_before_enemies = true
	game.state.spawn_projectile(Vector2i(2, 1), L, 1, 1)
	moves(game, "R")
	eq(game.is_enemy_phase_pending(), true, "paused inside the wade")
	game.restart()
	moves(game, "D")
	eq([game.state.player.pos, game.state.step_count], [Vector2i(0, 1), 1], "only the new move is made")


# --- what the enemy phase waits for ------------------------------------------

func test_projectile_alone_pauses_the_enemy_phase() -> void:
	var game := quiet("P....")
	game.pause_before_enemies = true
	var projectile := game.state.spawn_projectile(Vector2i(2, 0), R, 1, 1)
	stand_still(game)
	eq([game.is_enemy_phase_pending(), projectile.pos], [true, Vector2i(2, 0)], "paused before it flies")
	game.resume_enemy_phase()
	eq(projectile.pos, Vector2i(3, 0), "flies afterwards")


func test_motionless_unaware_enemy_in_view_does_not_pause() -> void:
	var game := quiet("P...c")
	game.pause_before_enemies = true
	var statue: EnemyDef = game.state.enemies[0].def.duplicate()
	statue.sight_range = 0
	statue.idle = null
	game.state.enemies[0].def = statue
	game.state.enemies[0].alerted = false
	stand_still(game)
	eq([game.is_enemy_phase_pending(), game.state.history.turn_count], [false, 1], "nothing would visibly act")


# --- order of a step ---------------------------------------------------------

func test_exit_on_the_first_move_of_a_turn_wins_at_once() -> void:
	var game := make("PE.", NO_KILL_WIN)
	moves(game, "R")
	eq(game.state.status, GameState.Status.WON, "no second move needed")
	eq(game.try_move(R), false, "the room is over")


func test_last_enemy_and_player_dying_in_the_same_enemy_phase_wins() -> void:
	for enemy_dies: bool in [true, false]:
		var game := make("P..c\n....", {"player_moves_per_turn": 1})
		var enemy := game.state.enemies[0]
		enemy.stun = 99
		enemy.hp = 1 if enemy_dies else 99
		game.state.set_tile(enemy.pos, tile(&"hazard"))
		game.state.player.hp = 1
		game.state.spawn_projectile(Vector2i(1, 1), L, 1, 1)
		moves(game, "D")
		eq(game.state.player.hp, 0, "the projectile hits")
		var expected := GameState.Status.WON if enemy_dies else GameState.Status.LOST
		eq(game.state.status, expected, "hazard kills the last enemy: %s" % enemy_dies)

extends "res://tests/rules_test.gd"

func test_slow_terrain_takes_two_steps_one_history_entry() -> void:
	var game := classic("P~..", NO_KILL_WIN)
	moves(game, "R")
	eq(game.state.player.pos, Vector2i(1, 0), "advanced one tile")
	eq(game.state.step_count, 2, "world stepped twice")
	eq(game.state.history.size(), 1, "one history entry")
	moves(game, "R")
	eq(game.state.step_count, 3, "leaving slow terrain is a normal step")


func test_hazard_damages_at_end_of_step() -> void:
	var game := classic("P^.", NO_KILL_WIN)
	moves(game, "R")
	eq(game.state.player.hp, 2, "1 damage")
	moves(game, "R")
	eq(game.state.player.hp, 2, "no damage after leaving")
	var off := classic("P^.", {"win_on_all_enemies_dead": false, "terrain_affects_player": false})
	moves(off, "R")
	eq(off.state.player.hp, 3, "switch turns terrain off for the player")


func test_upgrade_pickup() -> void:
	var game := make("PU..", NO_KILL_WIN)
	moves(game, "R")
	var choice := game.state.current_choice()
	check(choice != null, "choice opened")
	eq(choice.options.size(), 2, "one upgrade per spear attack")
	eq(game.state.step_count, 1, "picking up costs no extra step")
	eq(game.try_move(R), false, "world is paused while the choice is open")
	game.choose(0)
	eq(game.state.current_choice(), null, "choice closed")
	eq(game.state.find_ability(&"spear_throw").effects[0].amount, 2, "+1 damage applied")
	var source: AbilityDef = load("res://data/abilities/spear_throw.tres")
	eq(source.effects[0].amount, 1, "data file untouched")
	eq(game.state.tile_at(Vector2i(1, 0)).id, &"floor", "pickup consumed")
	eq(game.try_move(R), true, "game continues")


func test_new_ability_pickup() -> void:
	var game := make("PA......", NO_KILL_WIN)
	var fired := record_abilities(game)
	moves(game, "R")
	eq(game.state.current_choice().options.size(), 2, "recoil is no longer offered")
	game.choose(0)
	eq(game.state.abilities.size(), 3, "ability added")
	eq(game.state.abilities[2].id, &"lance", "lance gained")
	moves(game, "R")
	eq(fired.get(2), ["Spear Throw"], "two moves: only the spear throw")
	moves(game, "RR")
	eq(fired.get(3), ["Lance"], "the lance completes mid-turn, across the turn boundary")
	eq(fired.get(4), ["Spear Throw"], "the next throw, no lance self-overlap")
	moves(game, "RR")
	eq(fired.get(5), null, "nothing on move 5: both would overlap themselves")
	eq(fired.get(6), ["Spear Throw", "Lance"], "both again on move 6")

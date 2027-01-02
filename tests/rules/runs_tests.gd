extends "res://tests/rules_test.gd"

## Walks onto the exit of a "PE..." room and takes the first reward offered.
func clear_room(game: Game) -> void:
	moves(game, "R")
	while game.state.current_choice() != null:
		game.choose(0)


func test_run_moves_on_to_the_next_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	eq(game.run.room_number, 1, "a run starts in room 1")
	eq(game.state.run, game.run, "the room knows its run")
	eq(game.next_room(), false, "no next room while the room is played")
	clear_room(game)
	eq(game.can_enter_next_room(), true, "a cleared room opens the next")
	eq(game.is_run_complete(), false, "not the last room yet")
	var cleared := game.state
	eq(game.next_room(), true, "next room")
	check(game.state != cleared, "with a new state")
	eq([game.run.room_number, game.state.status, game.state.player.pos], [2, GameState.Status.PLAYING, Vector2i(0, 0)], "room 2 from its start")
	eq(game.state.run, game.run, "the same run")


func test_run_carries_health_and_abilities_over() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 0})
	game.state.player.max_hp = 5
	game.state.player.hp = 2
	var ability_ids := func() -> Array: return game.state.abilities.map(func(a: AbilityDef) -> StringName: return a.id)
	var before: Array = ability_ids.call()
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq([game.state.player.hp, game.state.player.max_hp], [2, 5], "health is kept, not healed")
	eq(ability_ids.call(), before, "the same abilities in the same order")
	check(not game.state.moves.is_empty(), "moves are kept")


func test_run_carries_weapons_and_classes_over() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	game.config.rewards = null
	var sword: WeaponDef = load("res://data/weapons/sword.tres")
	var ranger: ClassDef = load("res://data/classes/ranger.tres")
	game.state.equip(sword)
	game.state.classes.append(ranger)
	game.state.moves.append_array(ranger.moves)
	game.state.abilities[0].effects[0].amount += 1
	var upgraded: int = game.state.abilities[0].effects[0].amount
	moves(game, "R")
	game.next_room()
	eq(game.state.weapons, [sword] as Array[WeaponDef], "the weapon picked up, not the starting one")
	check(game.state.classes.has(ranger) and game.state.moves.has(ranger.moves[0]), "the class and its moves")
	eq(game.state.abilities[0].effects[0].amount, upgraded, "the upgraded ability")
	check(game.state.weapon_abilities[sword].all(func(a: AbilityDef) -> bool: return game.state.abilities.has(a)), "the abilities still belong to the weapon")
	game.state.unequip(sword)
	eq(game.state.abilities.size(), 0, "so dropping it takes them along")


func test_run_waits_for_open_choices() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.config.rewards = null
	moves(game, "R")
	game.state.offer_choice(Choice.new("Test", [ChoiceOption.new()] as Array[ChoiceOption]))
	eq(game.next_room(), false, "a choice still open blocks the next room")
	game.choose(0)
	eq(game.next_room(), true, "free once it is picked")


func test_run_completes_after_its_last_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 2})
	clear_room(game)
	game.next_room()
	moves(game, "R")
	eq(game.is_run_complete(), true, "the last room completes the run")
	eq(game.next_room(), false, "there is no room after it")


func test_endless_run_never_completes() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 0})
	for i in 5:
		clear_room(game)
		eq(game.next_room(), true, "room %d leads on" % (i + 1))
	eq(game.run.room_number, 6, "room counter")


func test_restart_begins_a_new_run() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.player.hp = 1
	clear_room(game)
	game.next_room()
	game.restart()
	eq([game.run.room_number, game.state.player.hp], [1, game.state.player.max_hp], "room 1 at full health")


func test_lost_room_does_not_lead_on() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.lose("test")
	eq(game.can_enter_next_room(), false, "a lost room ends the run")


func test_every_room_judges_lost_health_anew() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.config.rewards = null
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.is_flawless(), false, "health lost in room 1")
	moves(game, "R")
	game.next_room()
	eq(game.state.is_flawless(), true, "room 2 starts flawless, though health is not full")


func test_cleared_room_can_be_explored_before_moving_on() -> void:
	var game := make("P.....E", {"rooms_per_run": 3, "player_moves_per_turn": 1})
	eq(game.can_keep_exploring(), false, "nothing to explore while the room is played")
	moves(game, "R")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "All enemies defeated"], "no enemy left: cleared")
	eq(game.can_keep_exploring(), false, "the reward comes first")
	while game.state.current_choice() != null:
		game.choose(0)
	eq(game.can_keep_exploring(), true, "then the player may stay")
	eq(game.keep_exploring(), true, "keep exploring")
	eq([game.state.status, game.state.exploring], [GameState.Status.PLAYING, true], "the room is played again")
	moves(game, "R")
	eq(game.state.status, GameState.Status.PLAYING, "an empty room does not end it again")
	eq(game.state.player.pos, Vector2i(2, 0), "the player walks on")
	eq(game.can_enter_next_room(), true, "Enter still moves on")
	eq(game.can_keep_exploring(), false, "not while exploring")
	moves(game, "RRRR")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "Exit reached"], "the exit ends the room")
	eq(game.state.current_choice(), null, "without a second reward")
	eq(game.next_room(), true, "next room")
	eq(game.state.exploring, false, "the new room starts normally")


func test_exit_can_be_left_again() -> void:
	var game := make("P.E..c", {"rooms_per_run": 3, "player_moves_per_turn": 1, "win_on_all_enemies_dead": false})
	moves(game, "RR")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "Exit reached"], "stepped onto the exit")
	eq(game.can_keep_exploring(), false, "the reward comes first")
	while game.state.current_choice() != null:
		game.choose(0)
	eq(game.keep_exploring(), true, "but the player may turn back")
	eq([game.state.status, game.state.exploring, game.state.exit_reached], [GameState.Status.PLAYING, true, false], "the room is played again")
	eq(game.state.enemies.size(), 1, "with its enemies")
	moves(game, "L")
	eq([game.state.status, game.state.player.pos], [GameState.Status.PLAYING, Vector2i(1, 0)], "stepping off the exit")
	moves(game, "R")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "Exit reached"], "entering it again moves on")
	eq(game.state.current_choice(), null, "without a second reward")


func test_last_room_can_be_explored_too() -> void:
	var game := make("P.....E", {"rooms_per_run": 1, "player_moves_per_turn": 1})
	moves(game, "R")
	eq(game.is_run_complete(), true, "the run is over")
	eq(game.keep_exploring(), true, "but the last room can still be looked at")
	eq(game.can_enter_next_room(), false, "there is no next room")
	moves(game, "RRRRR")
	eq(game.is_run_complete(), true, "the exit ends the run")

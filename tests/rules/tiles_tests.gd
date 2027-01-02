extends "res://tests/rules_test.gd"

## An option that counts how often it was applied.
class Pick extends ChoiceOption:
	var available := true
	var applied := 0

	func is_available(_state: GameState) -> bool:
		return available

	func apply(_state: GameState) -> void:
		applied += 1


func pick(available := true) -> Pick:
	var option := Pick.new()
	option.available = available
	return option


func slow(steps: int) -> TileDef:
	var tile := TileDef.new()
	tile.move_cost = steps
	return tile


func entering(effect: TileEffect) -> TileDef:
	var tile := TileDef.new()
	tile.on_enter = [effect] as Array[TileEffect]
	return tile


func tile_damage(amount: int) -> TileDamageEffect:
	var effect := TileDamageEffect.new()
	effect.amount = amount
	return effect


func pickup(options: Array, offer_count := 3) -> TilePickupEffect:
	var effect := TilePickupEffect.new()
	effect.options.assign(options)
	effect.offer_count = offer_count
	return effect


func with_tile(game: Game, pos: Vector2i, tile: TileDef) -> Game:
	game.state.set_tile(pos, tile)
	return game


# --- slow terrain and hazards ------------------------------------------------

func test_slow_terrain_takes_two_steps_one_history_entry() -> void:
	var game := classic("P~..", NO_KILL_WIN)
	moves(game, "R")
	eq(game.state.player.pos, Vector2i(1, 0), "advanced one tile")
	eq(game.state.step_count, 2, "world stepped twice")
	eq(game.state.history.moves.size(), 1, "one history entry")
	moves(game, "R")
	eq(game.state.step_count, 3, "leaving slow terrain is a normal step")


func test_enemy_wades_into_slow_terrain() -> void:
	var into := Vector2i(1, 1)
	var game := with_tile(quiet("P..\n..c"), into, slow(3))
	var enemy := scripted(game.state.enemies[0], [walk(into), walk(into), walk(into)])
	stand_still(game, 2)
	eq(enemy.pos, Vector2i(2, 1), "still on its way after two of three steps")
	stand_still(game)
	eq(enemy.pos, into, "arrives on the third")


func test_enemy_cannot_take_the_tile_the_player_wades_into() -> void:
	var into := Vector2i(1, 0)
	var game := with_tile(quiet("P.c", {"terrain_affects_enemies": false}), into, slow(2))
	var enemy := scripted(game.state.enemies[0], [walk(into), walk(into)])
	moves(game, "R")
	eq([game.state.player.pos, enemy.pos], [into, Vector2i(2, 0)], "the player arrives, the enemy waits outside")


func test_terrain_rules_switch_slow_terrain_off() -> void:
	var into := Vector2i(1, 0)
	var player_free := with_tile(quiet("P..", {"terrain_affects_player": false}), into, slow(3))
	moves(player_free, "R")
	eq([player_free.state.player.pos, player_free.state.step_count], [into, 1], "one step for the player")
	var enemy_free := with_tile(quiet("..c\nP..", {"terrain_affects_enemies": false}), into, slow(3))
	var enemy := scripted(enemy_free.state.enemies[0], [walk(into)])
	stand_still(enemy_free)
	eq(enemy.pos, into, "one step for an enemy")


func test_hazard_hurts_on_every_step_spent_on_it() -> void:
	var game := quiet("P^~")
	game.state.player.hp = 9
	moves(game, "R")
	eq(game.state.player.hp, 8, "ending the step on it")
	stand_still(game)
	eq(game.state.player.hp, 7, "staying on it")
	moves(game, "R")
	eq(game.state.player.hp, 6, "wading out takes two steps, the first still on it")


func test_hazard_hurts_enemies_only_with_the_rule() -> void:
	for rule: bool in [true, false]:
		var game := quiet("P.^c", {"terrain_affects_enemies": rule})
		var enemy := scripted(game.state.enemies[0], [walk(Vector2i(2, 0))], 5)
		stand_still(game)
		eq(enemy.hp, 4 if rule else 5, "rule %s" % rule)


func test_tile_can_act_on_whoever_enters() -> void:
	var trap := Vector2i(1, 0)
	var game := with_tile(quiet("P.c."), trap, entering(tile_damage(2)))
	var enemy := scripted(game.state.enemies[0], [walk(Vector2i(3, 0)), walk(Vector2i(2, 0)), walk(trap)], 5)
	game.state.player.hp = 9
	moves(game, "R")
	eq(game.state.player.hp, 7, "entering costs two health")
	stand_still(game)
	eq(game.state.player.hp, 7, "staying costs nothing")
	moves(game, "L")
	eq([enemy.pos, enemy.hp], [trap, 3], "an enemy pays the same")


func test_hazard_damages_at_end_of_step() -> void:
	var game := classic("P^.", NO_KILL_WIN)
	moves(game, "R")
	eq(game.state.player.hp, 2, "1 damage")
	moves(game, "R")
	eq(game.state.player.hp, 2, "no damage after leaving")
	var off := classic("P^.", {"win_on_all_enemies_dead": false, "terrain_affects_player": false})
	moves(off, "R")
	eq(off.state.player.hp, 3, "switch turns terrain off for the player")


# --- exit, pickups and choices -----------------------------------------------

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
	eq(game.state.loadout.find_ability(&"spear_throw").effects[0].amount, 2, "+1 damage applied")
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
	eq(game.state.loadout.abilities.size(), 3, "ability added")
	eq(game.state.loadout.abilities[2].id, &"lance", "lance gained")
	moves(game, "R")
	eq(fired.get(2), ["Spear Throw"], "two moves: only the spear throw")
	moves(game, "RR")
	eq(fired.get(3), ["Lance"], "the lance completes mid-turn, across the turn boundary")
	eq(fired.get(4), ["Spear Throw"], "the next throw, no lance self-overlap")
	moves(game, "RR")
	eq(fired.get(5), null, "nothing on move 5: both would overlap themselves")
	eq(fired.get(6), ["Spear Throw", "Lance"], "both again on move 6")


func test_pickup_offers_available_options_in_order() -> void:
	var first := pick()
	var second := pick()
	var third := pick()
	var game := with_tile(quiet("P.."), Vector2i(1, 0), entering(pickup([null, pick(false), first, second, third], 2)))
	var opened := record_events(game, &"choice_opened")
	moves(game, "R")
	eq(opened.size(), 1, "announced once")
	eq(game.state.current_choice().options, [first, second] as Array[ChoiceOption], "the first two that are available")


func test_used_pickup_becomes_another_tile_or_stays() -> void:
	var spot := Vector2i(1, 0)
	for case: Array in [["^", &"hazard"], ["", &"fountain"]]:
		var effect := pickup([pick()])
		effect.becomes_symbol = case[0]
		var fountain := entering(effect)
		fountain.id = &"fountain"
		var game := with_tile(quiet("P.."), spot, fountain)
		moves(game, "R")
		eq(game.state.tile_at(spot).id, case[1], "becomes '%s'" % case[0])


func test_pickup_with_nothing_to_offer_stays() -> void:
	var spot := Vector2i(1, 0)
	var option := pick(false)
	var tile := entering(pickup([option]))
	var game := with_tile(quiet("P.."), spot, tile)
	moves(game, "R")
	eq([game.state.current_choice(), game.state.tile_at(spot)], [null, tile], "no choice, still there")
	option.available = true
	moves(game, "LR")
	check(game.state.current_choice() != null, "and can be used later")


func test_enemy_does_not_use_pickups() -> void:
	var spot := Vector2i(1, 1)
	var tile := entering(pickup([pick()]))
	var game := with_tile(quiet("P..\n..c"), spot, tile)
	var enemy := scripted(game.state.enemies[0], [walk(spot)])
	stand_still(game)
	eq([enemy.pos, game.state.current_choice(), game.state.tile_at(spot)], [spot, null, tile], "walks over it")


func test_only_offered_options_can_be_chosen() -> void:
	var options := [pick(), pick()]
	var game := with_tile(quiet("P.."), Vector2i(1, 0), entering(pickup(options)))
	eq(game.choose(0), false, "nothing to choose yet")
	moves(game, "R")
	eq([game.choose(-1), game.choose(2)], [false, false], "no such option")
	check(game.state.current_choice() != null, "the choice stays open")
	eq(game.choose(1), true, "the second one")
	eq(options.map(func(option: Pick) -> int: return option.applied), [0, 1], "only the chosen one is applied")
	eq(game.choose(1), false, "and only once")


func test_open_choices_wait_their_turn() -> void:
	var game := quiet("P..")
	var first := Choice.new("first", [pick()] as Array[ChoiceOption])
	var second := Choice.new("second", [pick()] as Array[ChoiceOption])
	var resolved := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"choice_resolved":
			resolved.append(data.option))
	game.state.offer_choice(first)
	game.state.offer_choice(second)
	eq(game.state.current_choice(), first, "the first one opened comes first")
	game.choose(0)
	eq([game.state.current_choice(), game.try_move(R)], [second, false], "then the second, the world still waits")
	game.choose(0)
	eq(resolved, [first.options[0], second.options[0]], "both announced")
	eq(game.try_move(R), true, "and the game goes on")


# --- loading a room ----------------------------------------------------------

func test_room_text_places_everything() -> void:
	var game := quiet("; a comment\n\n#..c\n.P\n....^  \n")
	var state := game.state
	eq([state.width, state.height], [5, 3], "as wide as the longest row, without comments, blank lines and trailing spaces")
	eq([state.player.pos, state.player.is_player], [Vector2i(1, 1), true], "the player starts at its symbol")
	var chaser := state.enemies[0]
	eq([state.enemies.size(), chaser.pos, chaser.post, chaser.def.symbol, chaser.is_player], [1, Vector2i(3, 0), Vector2i(3, 0), "c", false], "one enemy at its symbol")
	eq([chaser.hp, chaser.max_hp], [chaser.def.max_health, chaser.def.max_health], "with the health of its type")
	var ids := {}
	for pos: Vector2i in [Vector2i(0, 0), Vector2i(4, 2), Vector2i(1, 1), Vector2i(3, 0), Vector2i(4, 0)]:
		ids[pos] = state.tile_at(pos).id
	eq(ids.values(), [&"wall", &"hazard", &"floor", &"floor", &"floor"], "floor under units and where a row is too short")


func test_player_starts_as_configured() -> void:
	var game := make("P")
	var player: PlayerConfig = game.config.player.duplicate()
	player.max_health = 7
	player.vision_radius = 2.5
	player.color = Color.ORANGE
	game.config.player = player
	game.restart()
	var state := game.state
	eq([state.player.hp, state.player.max_hp, state.vision_radius, state.player_color], [7, 7, 2.5, Color.ORANGE], "health, vision and colour")


func test_pickup_waits_for_the_enemy_phase() -> void:
	var option := pick()
	var game := with_tile(quiet("P..c"), Vector2i(1, 0), entering(pickup([option])))
	game.pause_before_enemies = true
	moves(game, "R")
	eq([game.is_enemy_phase_pending(), game.choose(0), option.applied], [true, false, 0], "no pick before the enemies acted")
	game.resume_enemy_phase()
	eq([game.choose(0), option.applied], [true, 1], "pick afterwards")


func test_player_killed_on_a_pickup_gets_nothing() -> void:
	var spot := Vector2i(1, 0)
	var option := pick()
	var game := with_tile(quiet("P.c"), spot, entering(pickup([option])))
	scripted(game.state.enemies[0], [UnitActions.Attack.new([spot] as Array[Vector2i], 99)])
	moves(game, "R")
	eq(game.state.status, GameState.Status.LOST, "killed in the step onto the pickup")
	eq([game.state.current_choice(), game.choose(0), option.applied], [null, false, 0], "nothing to pick")


func test_healing_option_is_announced() -> void:
	var option := HealOption.new()
	option.amount = 2
	var game := quiet("P..")
	game.state.player.max_hp = 9
	game.state.player.hp = 1
	var healed := record_events(game, &"healed")
	game.state.offer_choice(Choice.new("Test", [option] as Array[ChoiceOption]))
	game.choose(0)
	eq(game.state.player.hp, 3, "healed")
	eq(healed.map(func(data: Dictionary) -> int: return data.amount), [2], "announced like healing by an item")

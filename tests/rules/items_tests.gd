extends "res://tests/rules_test.gd"

# --- items -------------------------------------------------------------------

func test_item_goes_into_the_inventory() -> void:
	var game := classic("P..")
	var heart := item(max_health(2))
	var gained := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"item_gained":
			gained.append(data.item))
	game.state.gain_item(heart)
	eq(game.run.items, [heart] as Array[ItemDef], "in the run's inventory")
	eq(gained, [heart], "announced")


func test_max_health_item_adds_filled_points() -> void:
	var game := classic("P..")
	var before := game.state.player.max_hp
	game.state.player.hp = 1
	game.state.gain_item(item(max_health(2)))
	eq([game.state.player.max_hp, game.state.player.hp], [before + 2, 3], "two more, both filled")


func test_max_health_item_lasts_the_run() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	var before := game.state.player.max_hp
	game.state.gain_item(item(max_health(1)))
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.player.max_hp, before + 1, "still there in the next room, and not applied twice")
	eq(game.run.items.size(), 1, "the inventory carries over")


func test_shield_blocks_damage_first() -> void:
	var game := classic("P..")
	game.state.gain_item(item(shield(2)))
	eq(game.state.player.shield, 2, "shield right away")
	var hp := game.state.player.hp
	game.state.damage_unit(game.state.player, 1)
	eq([game.state.player.shield, game.state.player.hp], [1, hp], "first point blocked")
	game.state.damage_unit(game.state.player, 3)
	eq([game.state.player.shield, game.state.player.hp], [0, hp - 2], "the rest goes through")


func test_shield_refills_in_every_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.gain_item(item(shield(1)))
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.player.shield, 0, "used up")
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.player.shield, 1, "back in the next room, not stacked")


func test_restart_empties_the_inventory() -> void:
	var game := classic("P..")
	game.state.gain_item(item(shield(1)))
	game.restart()
	eq([game.run.items.size(), game.state.player.shield], [0, 0], "a new run starts without items")


func test_gain_item_option() -> void:
	var game := classic("P..")
	var heart := item(max_health(1))
	var option := GainItemOption.new()
	option.item = heart
	game.state.offer_choice(Choice.new("Pick", [option] as Array[ChoiceOption]))
	game.choose(0)
	eq(game.run.items, [heart] as Array[ItemDef], "picked into the inventory")


func test_shipped_items_load() -> void:
	var game := Game.new(_base)
	var ids := game.content.items.map(func(i: ItemDef) -> StringName: return i.id)
	eq(ids, [&"bomb", &"buckler", &"giants_heart", &"healing_potion", &"heart_charm", &"hourglass", &"shockwave_amulet", &"teleport_scroll", &"thunder_horn"], "all items in data/items")
	for def: ItemDef in game.content.items:
		check(def.describe() != "", "%s has a description" % def.id)


# --- active items and consumables --------------------------------------------

func area_damage(amount: int, radius: int) -> AreaDamageEffect:
	var effect := AreaDamageEffect.new()
	effect.amount = amount
	effect.radius = radius
	return effect


func test_active_item_cools_down_in_turns() -> void:
	var game := make("P......\n.......\n......c", NO_KILL_WIN)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	eq(game.use_item(amulet), true, "used")
	eq(game.state.cooldown_left(amulet), 2, "cooling down")
	eq(game.use_item(amulet), false, "not again right away")
	moves(game, "RL") # one turn
	eq(game.state.cooldown_left(amulet), 1, "one turn less")
	moves(game, "R") # half a turn does not count
	eq(game.state.cooldown_left(amulet), 1, "only whole turns count")
	moves(game, "L")
	eq(game.can_use_item(amulet), true, "ready after two turns")
	eq(game.run.items.has(amulet), true, "an active item stays")


func test_using_an_item_is_free() -> void:
	var game := make("P......\n.......\n......c", NO_KILL_WIN)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	moves(game, "R")
	var before := [game.state.history.turn_count, game.state.history.turn_step, game.state.history.moves.size(), game.state.step_count]
	game.use_item(amulet)
	eq([game.state.history.turn_count, game.state.history.turn_step, game.state.history.moves.size(), game.state.step_count], before, "no step, no move, same turn")


func test_item_use_can_cost_a_move() -> void:
	var o := NO_KILL_WIN.duplicate()
	o["item_use_costs_a_move"] = true
	var game := make("P......\n.......\n......c", o)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	game.use_item(amulet)
	eq([game.state.history.turn_step, game.state.step_count, game.state.history.moves.size()], [1, 1, 0], "a step of the turn, but no move in the history")


func test_cooldowns_are_ready_in_a_new_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.config.rewards = null
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 9)
	game.state.gain_item(amulet)
	game.use_item(amulet)
	moves(game, "R")
	game.next_room()
	eq(game.can_use_item(amulet), true, "ready at room start")


func test_consumable_is_used_up() -> void:
	var game := classic("P..")
	var potion := usable(ItemDef.Kind.CONSUMABLE, heal(2), &"potion")
	game.state.gain_item(potion)
	eq(game.can_use_item(potion), false, "healing at full health is pointless")
	game.state.player.hp = 1
	eq(game.use_item(potion), true, "used")
	eq(game.state.player.hp, 3, "healed")
	eq(game.run.items.has(potion), false, "gone")


func test_area_damage_hits_around_the_player() -> void:
	var game := classic("....c\n.cP..\n.....", NO_KILL_WIN)
	var bomb := usable(ItemDef.Kind.CONSUMABLE, area_damage(1, 1))
	game.state.gain_item(bomb)
	var near := game.state.enemy_at(Vector2i(1, 1))
	var far := game.state.enemy_at(Vector2i(4, 0))
	game.use_item(bomb)
	eq([near.hp, far.hp], [near.max_hp - 1, far.max_hp], "only the one next to you")


func test_area_damage_can_win_the_room() -> void:
	var game := classic("PE.....\n.c.....", {"rooms_per_run": 3})
	var bomb := usable(ItemDef.Kind.CONSUMABLE, area_damage(9, 1))
	game.state.gain_item(bomb)
	game.use_item(bomb)
	eq(game.state.status, GameState.Status.WON, "the last enemy died")
	check(game.state.current_choice() != null, "rewards are offered")


func test_area_stun() -> void:
	var game := classic("P.c\n...\n...", NO_KILL_WIN)
	var horn := AreaStunEffect.new()
	horn.turns = 2
	horn.radius = 2
	var def := usable(ItemDef.Kind.ACTIVE, horn, &"horn", 5)
	game.state.gain_item(def)
	game.use_item(def)
	eq(game.state.enemies[0].stun, 2, "stunned")


func test_teleport_lands_on_a_free_tile() -> void:
	var game := classic("P#\n^E\n..", NO_KILL_WIN)
	var scroll := usable(ItemDef.Kind.CONSUMABLE, TeleportEffect.new())
	game.state.gain_item(scroll)
	moves(game, "D")
	moves(game, "U")
	var history := game.state.history.moves.duplicate()
	game.use_item(scroll)
	check(game.state.player.pos in [Vector2i(0, 2), Vector2i(1, 2)], "on plain floor, not wall, hazard or exit (got %s)" % game.state.player.pos)
	eq(game.state.history.moves, history, "the move history is untouched")


func test_hourglass_restarts_the_room_as_entered() -> void:
	var game := make("PE..\n....\n...c", {"rooms_per_run": 3, "win_on_all_enemies_dead": false})
	game.config.rewards = null
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	var potion := usable(ItemDef.Kind.CONSUMABLE, heal(1), &"potion")
	game.state.gain_item(glass)
	game.state.gain_item(potion)
	game.state.player.hp = 2
	moves(game, "R")
	game.next_room() # the items are there when room 2 starts
	var start_hp := game.state.player.hp
	var damage: int = game.state.loadout.abilities[0].effects[0].amount
	# Change the room: move, lose health, use the potion, upgrade an ability.
	moves(game, "DD")
	game.state.player.hp = 1
	game.use_item(potion)
	game.state.loadout.abilities[0].effects[0].amount += 5
	var old := game.state
	eq(game.use_item(glass), true, "used")
	check(game.state != old, "a new room state")
	eq([game.state.player.pos, game.state.player.hp, game.state.history.moves.size()], [Vector2i(0, 0), start_hp, 0], "back to the start")
	eq(game.state.loadout.abilities[0].effects[0].amount, damage, "the upgrade is undone")
	eq(game.run.items.has(potion), true, "the potion is back")
	eq(game.run.items.has(glass), false, "the hourglass is gone")
	game.state.player.hp = 1
	game.use_item(potion)
	game.state.loadout.abilities[0].effects[0].amount += 5
	eq(game.use_item(glass), false, "and cannot be used again")


func test_full_slots_ask_what_to_replace() -> void:
	var game := classic("P..", NO_KILL_WIN)
	var first := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"first", 3)
	var second := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"second", 3)
	game.state.gain_item(first)
	game.use_item(first)
	game.state.gain_item(second)
	var choice := game.state.current_choice()
	check(choice != null, "a choice opens")
	if choice == null:
		return
	eq(choice.options.size(), 2, "give up the old one, or leave the new one")
	eq(game.run.items, [first] as Array[ItemDef], "nothing changes before the pick")
	game.choose(0)
	eq(game.run.items, [second] as Array[ItemDef], "replaced")
	eq(game.can_use_item(second), true, "the new one is ready")


func test_full_slots_leave_the_new_item() -> void:
	var game := classic("P..", {"consumable_slots": 1})
	var a := usable(ItemDef.Kind.CONSUMABLE, area_damage(1, 1), &"a")
	var b := usable(ItemDef.Kind.CONSUMABLE, area_damage(1, 1), &"b")
	game.state.gain_item(a)
	game.state.gain_item(b)
	game.choose(1)
	eq(game.run.items, [a] as Array[ItemDef], "kept the old one")


func test_passive_items_have_no_slot_limit() -> void:
	var game := classic("P..")
	for i in 5:
		game.state.gain_item(item(max_health(1)))
	eq([game.run.items.size(), game.state.current_choice()], [5, null], "no question asked")


func test_no_item_use_during_a_choice_or_the_enemy_phase() -> void:
	var game := make("P......\n.......\n..c....", NO_KILL_WIN)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	game.state.offer_choice(Choice.new("Test", [ChoiceOption.new()] as Array[ChoiceOption]))
	eq(game.can_use_item(amulet), false, "not while a choice is open")
	game.choose(0)
	game.pause_before_enemies = true
	moves(game, "RR")
	check(game.is_enemy_phase_pending(), "enemy phase pending")
	eq(game.can_use_item(amulet), false, "not during the enemy phase")


func test_passive_items_cannot_be_used() -> void:
	var game := classic("P..")
	var heart := item(max_health(1))
	game.state.gain_item(heart)
	eq(game.use_item(heart), false, "nothing to use")


# --- board after an item -----------------------------------------------------

## Enemy "x". Without a behaviour it never acts.
func enemy(hp: int, sight := 0.0, behavior: EnemyBehavior = null) -> EnemyDef:
	var def := EnemyDef.new()
	def.id = &"test_enemy"
	def.symbol = "x"
	def.max_health = hp
	def.sight_range = sight
	def.behavior = behavior
	return def


## Player with 5 health who steps or stands still, one move per turn.
func against(def: EnemyDef, room: String, overrides: Dictionary = {}, own_tiles: Array[TileDef] = []) -> Game:
	var still := MoveDef.new()
	still.offsets = [Vector2i.ZERO] as Array[Vector2i]
	var walker := ClassDef.new()
	walker.moves = [MoveDef.step(), still] as Array[MoveDef]
	var cfg: GameConfig = _base.duplicate()
	cfg.random_seed = 1
	cfg.rewards = null
	cfg.rules = _base.rules.duplicate()
	cfg.rules.player_moves_per_turn = 1
	cfg.rules.rooms_per_run = 3
	for key in overrides:
		cfg.rules.set(key, overrides[key])
	cfg.player = PlayerConfig.new()
	cfg.player.max_health = 5
	cfg.player.classes = [walker] as Array[ClassDef]
	return build_game(cfg, room, _tiles + own_tiles, [def] as Array[EnemyDef])


func gain_bomb(game: Game, amount := 1, radius := 1, id := &"bomb") -> ItemDef:
	var bomb := usable(ItemDef.Kind.CONSUMABLE, area_damage(amount, radius), id)
	game.state.gain_item(bomb)
	return bomb


func test_free_item_removes_enemies_it_kills() -> void:
	var game := against(enemy(1), "xPx.x")
	var died := record_events(game, &"died")
	game.use_item(gain_bomb(game))
	eq(game.state.enemies.map(func(e: Unit) -> Vector2i: return e.pos), [Vector2i(4, 0)], "only the far one is left")
	eq(died.map(func(data: Dictionary) -> Vector2i: return data.pos), [Vector2i(0, 0), Vector2i(2, 0)], "both announced")
	eq(game.state.status, GameState.Status.PLAYING, "room goes on")
	eq(game.try_move(R), true, "onto the tile that is free now")


func test_free_item_killing_last_enemy_wins_only_by_that_rule() -> void:
	for wins: bool in [true, false]:
		var game := against(enemy(1), "Px.", {"win_on_all_enemies_dead": wins})
		game.use_item(gain_bomb(game))
		eq(game.state.enemies.size(), 0, "enemy gone")
		eq(game.can_enter_next_room(), wins, "room won with the rule %s" % wins)


class Poison extends ItemEffect:
	func on_use(state: GameState) -> void:
		state.damage_unit(state.player, state.player.hp)


func test_free_item_can_lose_the_room() -> void:
	var game := against(enemy(9), "P.x")
	var vial := usable(ItemDef.Kind.CONSUMABLE, Poison.new())
	game.state.gain_item(vial)
	game.use_item(vial)
	eq(game.state.status, GameState.Status.LOST, "no health left after a free item")


func test_room_won_by_item_gives_one_reward() -> void:
	for costs_move: bool in [false, true]:
		var game := against(enemy(1), "Px.", {"item_use_costs_a_move": costs_move})
		var table := RewardTable.new()
		table.extra_options = [ChoiceOption.new()] as Array[ChoiceOption]
		table.item_count = 0
		table.weapon_count = 0
		game.config.rewards = table
		var opened := record_events(game, &"choice_opened")
		game.use_item(gain_bomb(game))
		eq(opened.size(), 1, "offered")
		eq(game.next_room(), false, "pick first")
		game.choose(0)
		eq(game.next_room(), true, "then on")
		eq(opened.size(), 1, "offered only once")


func test_no_item_use_after_room_is_over() -> void:
	var won := against(enemy(9), "PEx")
	var bomb := gain_bomb(won)
	moves(won, "R")
	eq([won.use_item(bomb), won.run.items.has(bomb)], [false, true], "won")
	var lost := against(enemy(9), "P.x")
	bomb = gain_bomb(lost)
	lost.state.lose("test")
	eq([lost.use_item(bomb), lost.run.items.has(bomb)], [false, true], "lost")


func test_teleport_updates_vision_and_noticing() -> void:
	var game := against(enemy(9, 5.0), "P#.x")
	var scroll := usable(ItemDef.Kind.CONSUMABLE, TeleportEffect.new())
	game.state.gain_item(scroll)
	var teleported := record_events(game, &"teleported")
	var foe := game.state.enemies[0]
	eq([game.state.is_visible(foe.pos), foe.alerted], [false, false], "behind a wall before")
	game.use_item(scroll)
	eq(teleported, [{"from": Vector2i(0, 0), "to": Vector2i(2, 0)}] as Array[Dictionary], "to the free tile")
	eq([game.state.is_visible(foe.pos), foe.alerted], [true, true], "both see each other after")
	eq(game.state.is_visible(Vector2i(0, 0)), false, "start tile out of sight")


func test_item_damage_alerts_survivors() -> void:
	var game := against(enemy(3, 0.0), "Px.")
	game.use_item(gain_bomb(game))
	eq([game.state.enemies[0].hp, game.state.enemies[0].alerted], [2, true], "hit by the player")


func test_enemies_react_only_if_item_costs_move() -> void:
	for costs_move: bool in [false, true]:
		var chase := ChaseBehavior.new()
		chase.damage = 2
		var game := against(enemy(9, 5.0, chase), "Px.", {"item_use_costs_a_move": costs_move})
		game.use_item(gain_bomb(game))
		eq(game.state.player.hp, 3 if costs_move else 5, "health with costs_a_move %s" % costs_move)


# --- using and replacing -----------------------------------------------------

func test_slots_are_counted_per_kind() -> void:
	var game := against(enemy(9), "P.x", {"active_item_slots": 1, "consumable_slots": 2})
	gain_bomb(game)
	gain_bomb(game, 1, 1, &"second")
	game.state.gain_item(usable(ItemDef.Kind.ACTIVE, heal(1), &"active"))
	game.state.gain_item(item(shield(1)))
	eq([game.run.items.size(), game.state.current_choice()], [4, null], "every kind had room")
	gain_bomb(game, 1, 1, &"third")
	check(game.state.current_choice() != null, "third consumable has none")


func test_replacing_gives_up_picked_item() -> void:
	var game := against(enemy(9), "P.x", {"consumable_slots": 2})
	var first := gain_bomb(game)
	var second := gain_bomb(game, 1, 1, &"second")
	var third := gain_bomb(game, 1, 1, &"third")
	first.rarity = &"common"
	second.rarity = &"rare"
	third.rarity = &"legendary"
	var shown := game.state.current_choice().options.map(func(o: ChoiceOption) -> StringName: return o.get_rarity())
	eq(shown, [&"common", &"rare", &"legendary"], "cards show the items to give up, then the new one")
	game.choose(1)
	eq(game.run.items, [first, third] as Array[ItemDef], "second one replaced")
	eq(game.state.current_choice(), null, "no further question")


# --- items over rooms --------------------------------------------------------

func test_shield_of_all_items_is_back_in_next_room() -> void:
	var game := against(enemy(9), "PEx")
	game.state.gain_item(item(shield(1), &"one"))
	game.state.gain_item(item(shield(2), &"two"))
	game.state.damage_unit(game.state.player, 4)
	eq([game.state.player.shield, game.state.player.hp], [0, 4], "shield first, then health")
	moves(game, "R")
	game.next_room()
	eq([game.state.player.shield, game.state.player.hp], [3, 4], "shield refilled, health not")


func test_restarted_room_is_as_entered() -> void:
	var pickup_effect := TilePickupEffect.new()
	pickup_effect.options = [ChoiceOption.new()] as Array[ChoiceOption]
	var pickup := TileDef.new()
	pickup.id = &"shrine"
	pickup.symbol = "o"
	pickup.on_enter = [pickup_effect] as Array[TileEffect]
	var game := against(enemy(1), "PE.\nx..\no..", {"win_on_all_enemies_dead": false}, [pickup] as Array[TileDef])
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 9)
	for owned: ItemDef in [item(shield(2)), amulet, glass]:
		game.state.gain_item(owned)
	game.state.damage_unit(game.state.player, 3)
	moves(game, "R")
	game.next_room()
	game.use_item(amulet)
	moves(game, "DD")
	game.choose(0)
	game.state.damage_unit(game.state.player, 3)
	game.state.gain_item(item(max_health(3), &"late"))
	check(game.state.enemies.is_empty() and game.state.tile_at(Vector2i(0, 2)).id != &"shrine", "enemy killed, pickup taken")
	eq(game.use_item(glass), true, "restarted")
	eq([game.state.player.hp, game.state.player.max_hp, game.state.player.shield], [4, 5, 2], "health and shield as entered")
	eq([game.state.player.pos, game.state.history.turn_count], [Vector2i(0, 0), 0], "at the start, turn 0")
	eq([game.state.enemies.size(), game.state.tile_at(Vector2i(0, 2)).id], [1, &"shrine"], "enemy and pickup back")
	eq(game.run.items.map(func(owned: ItemDef) -> StringName: return owned.id), [&"test_item", &"amulet"], "items as entered, without the used one")
	eq(game.can_use_item(amulet), true, "ready again")
	eq(game.state.is_visible(Vector2i(0, 1)), true, "vision is up to date")
	eq(game.run.room_number, 2, "same room of the run")


func test_item_used_to_restart_stays_gone() -> void:
	var game := against(enemy(9), "P.x")
	var first := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"first")
	var second := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"second")
	game.state.gain_item(first)
	game.state.gain_item(second)
	game.state.win("test")
	game.next_room()
	game.use_item(first)
	eq(game.run.items, [second] as Array[ItemDef], "first used")
	game.use_item(second)
	eq(game.run.items, [] as Array[ItemDef], "first does not come back")


func test_restarted_room_has_maximum_health_as_entered() -> void:
	var game := against(enemy(9), "P.x")
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	game.state.gain_item(glass)
	game.state.gain_item(item(max_health(2), &"before"))
	game.state.win("test")
	game.next_room()
	game.state.gain_item(item(max_health(3), &"within"))
	eq(game.state.player.max_hp, 10, "both gained")
	game.use_item(glass)
	eq([game.state.player.max_hp, game.state.player.hp], [7, 7], "only the one from before the room")

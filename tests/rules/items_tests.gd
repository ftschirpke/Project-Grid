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
	var ids := game.item_types.map(func(i: ItemDef) -> StringName: return i.id)
	eq(ids, [&"bomb", &"buckler", &"giants_heart", &"healing_potion", &"heart_charm", &"hourglass", &"shockwave_amulet", &"teleport_scroll", &"thunder_horn"], "all items in data/items")
	for def: ItemDef in game.item_types:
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
	var before := [game.state.turn_count, game.state.turn_step, game.state.history.size(), game.state.step_count]
	game.use_item(amulet)
	eq([game.state.turn_count, game.state.turn_step, game.state.history.size(), game.state.step_count], before, "no step, no move, same turn")


func test_item_use_can_cost_a_move() -> void:
	var o := NO_KILL_WIN.duplicate()
	o["item_use_costs_a_move"] = true
	var game := make("P......\n.......\n......c", o)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	game.use_item(amulet)
	eq([game.state.turn_step, game.state.step_count, game.state.history.size()], [1, 1, 0], "a step of the turn, but no move in the history")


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
	var history := game.state.history.duplicate()
	game.use_item(scroll)
	check(game.state.player.pos in [Vector2i(0, 2), Vector2i(1, 2)], "on plain floor, not wall, hazard or exit (got %s)" % game.state.player.pos)
	eq(game.state.history, history, "the move history is untouched")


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
	var damage: int = game.state.abilities[0].effects[0].amount
	# Change the room: move, lose health, use the potion, upgrade an ability.
	moves(game, "DD")
	game.state.player.hp = 1
	game.use_item(potion)
	game.state.abilities[0].effects[0].amount += 5
	var old := game.state
	eq(game.use_item(glass), true, "used")
	check(game.state != old, "a new room state")
	eq([game.state.player.pos, game.state.player.hp, game.state.history.size()], [Vector2i(0, 0), start_hp, 0], "back to the start")
	eq(game.state.abilities[0].effects[0].amount, damage, "the upgrade is undone")
	var weapon: WeaponDef = game.state.weapons[0]
	check(game.state.weapon_abilities[weapon].all(func(a: AbilityDef) -> bool: return game.state.abilities.has(a)), "the abilities still belong to the weapon")
	eq(game.run.items.has(potion), true, "the potion is back")
	eq(game.run.items.has(glass), false, "the hourglass is gone")
	game.state.player.hp = 1
	game.use_item(potion)
	game.state.abilities[0].effects[0].amount += 5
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

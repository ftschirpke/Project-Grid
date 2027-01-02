extends "res://tests/rules_test.gd"

func rarity_item(id: StringName, rarity: StringName) -> ItemDef:
	var def := item(max_health(1), id)
	def.rarity = rarity
	return def


func tiers(weights: Dictionary) -> Array[Rarity]:
	var out: Array[Rarity] = []
	for id: StringName in weights:
		var rarity := Rarity.new()
		rarity.id = id
		rarity.roll_weight = weights[id]
		out.append(rarity)
	return out


func test_draw_item_rolls_rarity_then_pool() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var common := rarity_item(&"c", &"common")
	var rare := rarity_item(&"r", &"rare")
	var pool: Array[ItemDef] = [common, rare]
	var only_rare := tiers({&"common": 0.0, &"rare": 1.0})
	eq(RewardTable.draw_item(pool, only_rare, rng), rare, "rare rolled, rare drawn")
	eq(RewardTable.draw_item(pool, tiers({&"common": 1.0, &"rare": 0.0}), rng), common, "common rolled, common drawn")
	eq(RewardTable.draw_item(pool, tiers({&"common": 1.0, &"legendary": 50.0}), rng), common, "a rarity with no item is left out")
	eq(RewardTable.draw_item(pool, tiers({&"common": 1.0, &"rare": 1.0}), rng, [rare] as Array[ItemDef]), common, "taken items are skipped")
	eq(RewardTable.draw_item(pool, only_rare, rng, pool), null, "nothing left")


func test_rarity_pool_factors() -> void:
	var common := rarity_item(&"c", &"common")
	var rare := rarity_item(&"r", &"rare")
	var rarities := tiers({&"common": 3.0, &"rare": 1.0})
	eq(RarityPool.chances([common, rare], rarities), {common: 0.75, rare: 0.25}, "by roll weight")
	eq(RarityPool.chances([common, rare], rarities, {&"rare": 3.0}), {common: 0.5, rare: 0.5}, "rare weighs three times as much")


func test_cleared_room_offers_rewards() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	game.state.player.hp = 1
	moves(game, "R")
	var choice := game.state.current_choice()
	check(choice != null, "a reward choice opens")
	if choice == null:
		return
	var kinds := choice.options.map(func(o: ChoiceOption) -> String: return o.get_script().get_global_name())
	kinds.sort()
	eq(kinds, ["EquipWeaponOption", "GainItemOption", "GainItemOption", "HealOption", "UpgradeAbilityOption"], "two items, a weapon, an upgrade and healing")
	var items := choice.options.filter(func(o: ChoiceOption) -> bool: return o is GainItemOption)
	check(items[0].item != items[1].item, "two different items")
	eq(game.can_enter_next_room(), false, "the choice comes before the next room")
	var heal := choice.options.find(choice.options.filter(func(o: ChoiceOption) -> bool: return o is HealOption)[0])
	game.choose(heal)
	eq(game.state.player.hp, 3, "healed by 2")
	eq(game.state.current_choice(), null, "offered only once")
	eq(game.can_enter_next_room(), true, "then on")


func test_rewards_go_from_common_to_rare() -> void:
	var rarities: Array[Rarity] = []
	for id: StringName in [&"common", &"rare", &"legendary"]:
		var rarity := Rarity.new()
		rarity.id = id
		rarities.append(rarity)
	var options: Array[ChoiceOption] = []
	for id: StringName in [&"legendary", &"common", &"", &"rare", &"common"]:
		var item := ItemDef.new()
		item.rarity = id
		var option := GainItemOption.new()
		option.item = item
		options.append(option)
	var heal := HealOption.new()
	options.append(heal)
	var sorted := RewardTable.sort_by_rarity(options, rarities)
	eq(sorted.map(func(o: ChoiceOption) -> StringName: return o.get_rarity()), [&"", &"", &"common", &"common", &"rare", &"legendary"], "most common left, rarest right")
	eq(sorted[1], heal, "options without a rarity keep their order")
	check(sorted[2] == options[1] and sorted[3] == options[4], "ties keep their order")
	for i in 5:
		var game := make("PE.....c", {"rooms_per_run": 3})
		game.state.rng.seed = i
		moves(game, "R")
		var ranks := game.state.current_choice().options.map(func(o: ChoiceOption) -> int:
			var rarity := game.content.rarity_by_id(o.get_rarity())
			return game.content.rarities.find(rarity) if rarity != null else -1)
		var in_order := ranks.duplicate()
		in_order.sort()
		eq(ranks, in_order, "the offered rewards are sorted (seed %d)" % i)


func test_reward_weapon_fits_the_class() -> void:
	# The Fighter only steps: no Staff (needs standing still), no Bow
	# (needs diagonals), and not the Spear already carried.
	var seen := {}
	for seed in 40:
		var game := make("PE.....c", {"rooms_per_run": 3})
		game.state.rng.seed = seed
		moves(game, "R")
		for o in game.state.current_choice().options:
			if o is EquipWeaponOption:
				seen[o.weapon.id] = true
	check(not seen.has(&"staff") and not seen.has(&"bow") and not seen.has(&"spear"), "only weapons a Fighter can use (got %s)" % [seen.keys()])
	check(seen.has(&"sword"), "the common one comes up")


func test_picking_a_reward_weapon_swaps_the_weapon() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	moves(game, "R")
	var choice := game.state.current_choice()
	var index := choice.options.find(choice.options.filter(func(o: ChoiceOption) -> bool: return o is EquipWeaponOption)[0])
	var weapon: WeaponDef = choice.options[index].weapon
	game.choose(index)
	eq(game.state.loadout.weapons, [weapon] as Array[WeaponDef], "carries the new weapon")
	game.next_room()
	eq(game.state.loadout.weapons, [weapon] as Array[WeaponDef], "and keeps it in the next room")


func test_healing_is_not_offered_at_full_health() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	moves(game, "R")
	var choice := game.state.current_choice()
	check(choice != null and not choice.options.any(func(o: ChoiceOption) -> bool: return o is HealOption), "no healing")


func test_last_room_offers_no_reward() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 1})
	moves(game, "R")
	eq([game.is_run_complete(), game.state.current_choice()], [true, null], "the run is over, nothing to pick")


func test_lost_room_offers_no_reward() -> void:
	var game := classic("P..", {"rooms_per_run": 3})
	game.state.lose("test")
	game.try_move(R)
	eq(game.state.current_choice(), null, "no reward")


func test_flawless_means_no_health_lost() -> void:
	var game := classic("P..")
	eq(game.state.is_flawless(), true, "a fresh room")
	game.state.gain_item(item(shield(1)))
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.is_flawless(), true, "a blocked hit keeps it")
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.is_flawless(), false, "lost health ends it")


func test_flawless_rolls_on_better_odds() -> void:
	var game := classic("P..")
	var table := RewardTable.new()
	table.flawless_weight_factors = {&"rare": 2.0}
	eq(table.factors_for(game.state), {&"rare": 2.0}, "flawless")
	game.state.damage_unit(game.state.player, 1)
	eq(table.factors_for(game.state), {}, "not flawless")


func test_reward_upgrade_fits_owned_abilities() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	moves(game, "R")
	var choice := game.state.current_choice()
	var upgrade: UpgradeAbilityOption = null
	if choice != null:
		for o in choice.options:
			if o is UpgradeAbilityOption:
				upgrade = o
	check(upgrade != null, "one upgrade on offer")
	if upgrade == null:
		return
	check(upgrade.ability_id in [&"spear_throw", &"spear_thrust"], "for a spear attack, not Lance or Zigzag")
	var damage: Variant = game.state.loadout.find_ability(upgrade.ability_id).effects[0].amount
	game.choose(choice.options.find(upgrade))
	eq(game.state.loadout.find_ability(upgrade.ability_id).effects[0].amount, damage + 1, "one more damage")


func test_pick_available_draws_without_repeats() -> void:
	var game := classic("P..")
	var a := ChoiceOption.new()
	var b := ChoiceOption.new()
	var heal := HealOption.new() # unavailable at full health
	var picked := RewardTable.pick_available([a, b, heal] as Array[ChoiceOption], 5, game.state)
	eq(picked.size(), 2, "only the available ones")
	check(picked.has(a) and picked.has(b), "each once")


func test_shipped_rewards() -> void:
	var rewards: RewardTable = _base.rewards
	check(rewards != null, "the game has a reward table")
	if rewards == null:
		return
	var game := Game.new(_base)
	for item_def: ItemDef in game.content.items:
		check(game.content.rarity_by_id(item_def.rarity) != null, "%s has a known rarity" % item_def.id)
	for id: StringName in rewards.flawless_weight_factors:
		check(game.content.rarity_by_id(id) != null, "flawless factor for a known rarity: %s" % id)
	check(rewards.extra_options.any(func(o: ChoiceOption) -> bool: return o is HealOption), "healing on offer")


# --- own content -------------------------------------------------------------

func offering(table: RewardTable, items: Array[ItemDef], weights: Dictionary, overrides: Dictionary = {}) -> Game:
	var o := {"rooms_per_run": 3}
	o.merge(overrides, true)
	o["player_moves_per_turn"] = 1
	var cfg: GameConfig = _base.duplicate()
	cfg.random_seed = 1
	cfg.rewards = table
	cfg.rules = _base.rules.duplicate()
	for key in o:
		cfg.rules.set(key, o[key])
	return build_game(cfg, "PE.....c", _tiles, _enemies, {"items": items, "rarities": tiers(weights)})


func item_table(count: int) -> RewardTable:
	var table := RewardTable.new()
	table.item_count = count
	table.weapon_count = 0
	return table


func offered_items(game: Game) -> Array:
	var choice := game.state.current_choice()
	return choice.options.map(func(o: GainItemOption) -> StringName: return o.item.id) if choice != null else []


func test_offer_shows_each_item_once() -> void:
	var items: Array[ItemDef] = [rarity_item(&"r", &"rare"), rarity_item(&"c1", &"common"), rarity_item(&"never", &"unused"), rarity_item(&"c2", &"common")]
	var game := offering(item_table(9), items, {&"common": 5.0, &"rare": 1.0, &"unused": 0.0})
	moves(game, "R")
	var offered := offered_items(game)
	eq(offered.size(), 3, "no more than can be rolled")
	check(offered.has(&"c1") and offered.has(&"c2"), "both common ones")
	eq(offered[-1], &"r", "rare one last")


func test_room_without_lost_health_has_better_odds() -> void:
	var items: Array[ItemDef] = [rarity_item(&"c", &"common"), rarity_item(&"r", &"rare")]
	for lost: int in [0, 1]:
		var table := item_table(1)
		table.flawless_weight_factors = {&"rare": 1e12}
		var game := offering(table, items, {&"common": 1.0, &"rare": 1e-6})
		game.state.gain_item(item(shield(1)))
		game.state.damage_unit(game.state.player, 1 + lost)
		moves(game, "R")
		eq(offered_items(game), [&"c"] if lost > 0 else [&"r"], "%d health lost" % lost)


func test_nothing_to_offer_leads_straight_on() -> void:
	var game := offering(item_table(2), [], {&"common": 1.0})
	moves(game, "R")
	eq([game.state.current_choice(), game.can_enter_next_room()], [null, true], "no empty choice")


func test_picked_items_count_once_in_next_room() -> void:
	var items: Array[ItemDef] = [item(shield(2), &"shield"), item(max_health(2), &"health")]
	for picked: int in [0, 1]:
		var game := offering(item_table(2), items, {&"common": 1.0})
		game.state.player.max_hp = 5
		game.state.player.hp = 4
		moves(game, "R")
		var index := offered_items(game).find(items[picked].id)
		game.choose(index)
		eq(game.next_room(), true, "on to the next room")
		eq([game.state.player.shield, game.state.player.hp, game.state.player.max_hp], [[2, 4, 5], [0, 6, 7]][picked], "with %s" % items[picked].id)
		eq(game.run.items, [items[picked]] as Array[ItemDef], "in the inventory")


func test_won_room_waits_for_valid_pick() -> void:
	var game := offering(item_table(1), [rarity_item(&"c", &"common")] as Array[ItemDef], {&"common": 1.0})
	moves(game, "R")
	eq([game.choose(-1), game.choose(1), game.next_room()], [false, false, false], "no such option")
	eq(game.choose(0), true, "picked")
	eq(game.choose(0), false, "only once")
	eq(game.run.items.size(), 1, "one item")

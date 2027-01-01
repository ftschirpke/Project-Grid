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
			var rarity := game.rarity_by_id(o.get_rarity())
			return game.rarities.find(rarity) if rarity != null else -1)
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
	eq(game.state.weapons, [weapon] as Array[WeaponDef], "carries the new weapon")
	game.next_room()
	eq(game.state.weapons, [weapon] as Array[WeaponDef], "and keeps it in the next room")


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
	var damage: Variant = game.state.find_ability(upgrade.ability_id).effects[0].amount
	game.choose(choice.options.find(upgrade))
	eq(game.state.find_ability(upgrade.ability_id).effects[0].amount, damage + 1, "one more damage")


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
	for item_def: ItemDef in game.item_types:
		check(game.rarity_by_id(item_def.rarity) != null, "%s has a known rarity" % item_def.id)
	for id: StringName in rewards.flawless_weight_factors:
		check(game.rarity_by_id(id) != null, "flawless factor for a known rarity: %s" % id)
	check(rewards.extra_options.any(func(o: ChoiceOption) -> bool: return o is HealOption), "healing on offer")

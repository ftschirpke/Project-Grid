class_name RewardTable
extends Resource
## What the player may pick from after clearing a room, sorted from the most
## common option to the rarest. Each item and weapon
## slot rolls through RarityPool: a rarity by its weight in data/rarities,
## then an item or weapon of that rarity. A room cleared without losing health
## ("flawless") scales the weights by `flawless_weight_factors`. Beating a
## boss in the room moves every rolled rarity `boss_tiers_up` steps rarer.
## See data/rewards.tres.

@export var title := "Room cleared - pick a reward"
## Item slots per offer. Fewer if the pool runs out.
@export_range(0, 9) var item_count := 2
## Weapon slots per offer: weapons the player does not carry and whose
## patterns their moves can walk (WeaponPool.obtainable).
@export_range(0, 9) var weapon_count := 1
## Rarity id -> factor on its roll weight after a flawless room.
@export var flawless_weight_factors: Dictionary = {&"rare": 2.0, &"legendary": 3.0}
## Rarity steps up for item and weapon slots after a boss was beaten.
@export_range(0, 9) var boss_tiers_up := 1
## Ability upgrades: `upgrade_count` of them, picked at random among those
## that fit abilities the player has, follow the items.
@export var upgrades: Array[ChoiceOption] = []
@export_range(0, 9) var upgrade_count := 1
## Offered last whenever available (healing, for example).
@export var extra_options: Array[ChoiceOption] = []


## The weight factors for the room `state` has just cleared.
func factors_for(state: GameState) -> Dictionary:
	return flawless_weight_factors if state.is_flawless() else {}


## Rarity steps up for the room `state` has just cleared.
func tiers_up_for(state: GameState) -> int:
	return boss_tiers_up if not state.defeated_bosses.is_empty() else 0


## The reward choice for the room `state` has just cleared, drawing items
## from `pool` and weapons from `weapons`. Null if there is nothing to offer.
func make_choice(state: GameState, pool: Array[ItemDef], rarities: Array[Rarity], weapons: Array[WeaponDef] = []) -> Choice:
	var options: Array[ChoiceOption] = []
	var taken: Array[ItemDef] = []
	var factors := factors_for(state)
	var tiers_up := tiers_up_for(state)
	for i in item_count:
		var drawn := draw_item(pool, rarities, state.rng, taken, factors, tiers_up)
		if drawn == null:
			break
		taken.append(drawn)
		var option := GainItemOption.new()
		option.item = drawn
		options.append(option)
	var weapon_pool := WeaponPool.obtainable(weapons, state)
	for i in weapon_count:
		var weapon := WeaponPool.roll(weapon_pool, rarities, state.rng, factors, tiers_up)
		if weapon == null:
			break
		weapon_pool.erase(weapon)
		var equip := EquipWeaponOption.new()
		equip.weapon = weapon
		options.append(equip)
	options.append_array(pick_available(upgrades, upgrade_count, state))
	for option in extra_options:
		if option != null and option.is_available(state):
			options.append(option)
	if options.is_empty():
		return null
	options = sort_by_rarity(options, rarities)
	var heading := title + ("  (flawless: better odds)" if state.is_flawless() else "")
	if tiers_up > 0:
		heading += "  (boss beaten: rarer rewards)"
	return Choice.new(heading, options)


## `options` from the most common to the rarest, in the order of `rarities`
## (most common first). Options without a rarity come first; ties keep their
## order.
static func sort_by_rarity(options: Array[ChoiceOption], rarities: Array[Rarity]) -> Array[ChoiceOption]:
	var ranks: Array[StringName] = [&""]
	for rarity in rarities:
		if rarity != null:
			ranks.append(rarity.id)
	var sorted: Array[ChoiceOption] = []
	for id in ranks:
		for option in options:
			if option.get_rarity() == id:
				sorted.append(option)
	# Rarities that are not in the list go last.
	for option in options:
		if not sorted.has(option):
			sorted.append(option)
	return sorted


## One item of `pool` that is not in `taken`, rolled by rarity.
static func draw_item(pool: Array[ItemDef], rarities: Array[Rarity], rng: RandomNumberGenerator, taken: Array[ItemDef] = [], factors: Dictionary = {}, tiers_up := 0) -> ItemDef:
	var left := pool.filter(func(def: ItemDef) -> bool: return def != null and not taken.has(def))
	return RarityPool.roll(left, rarities, rng, factors, tiers_up) as ItemDef


## Up to `count` options from `list` that are available, in random order.
static func pick_available(list: Array[ChoiceOption], count: int, state: GameState) -> Array[ChoiceOption]:
	var available: Array[ChoiceOption] = []
	for option in list:
		if option != null and option.is_available(state):
			available.append(option)
	var picked: Array[ChoiceOption] = []
	while picked.size() < count and not available.is_empty():
		picked.append(available.pop_at(state.rng.randi_range(0, available.size() - 1)))
	return picked

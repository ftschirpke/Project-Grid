class_name RewardTable
extends Resource
## What the player may pick from after clearing a room. Each item and weapon
## slot rolls through RarityPool: a rarity by its weight in data/rarities,
## then an item or weapon of that rarity. A room cleared without losing health
## ("flawless") scales the weights by `flawless_weight_factors`. Items the
## player holds that boost rewards (Four Leaf Clover) raise every roll of the
## offer by a rarity tier. Permanent items (passive and active) the player
## already has are not offered again; consumables can come again. Class items
## (ItemDef.classes) are only offered to players of that class.
## See data/rewards.tres.

@export var title := "Room cleared - pick a reward"
## Item slots per offer. Fewer if the pool runs out.
@export_range(0, 9) var item_count := 2
## Weapon slots per offer: weapons the player does not carry and whose
## patterns their moves can walk (WeaponPool.obtainable).
@export_range(0, 9) var weapon_count := 1
## Rarity id -> factor on its roll weight after a flawless room.
@export var flawless_weight_factors: Dictionary = {&"rare": 2.0, &"legendary": 3.0}
## Ability upgrades: `upgrade_count` of them, picked at random among those
## that fit abilities the player has, follow the items.
@export var upgrades: Array[ChoiceOption] = []
@export_range(0, 9) var upgrade_count := 1
## Offered last whenever available (healing, for example).
@export var extra_options: Array[ChoiceOption] = []


## The weight factors for the room `state` has just cleared.
func factors_for(state: GameState) -> Dictionary:
	return flawless_weight_factors if state.is_flawless() else {}


## The reward choice for the room `state` has just cleared, drawing items
## from `pool` and weapons from `weapons`. Null if there is nothing to offer.
func make_choice(state: GameState, pool: Array[ItemDef], rarities: Array[Rarity], weapons: Array[WeaponDef] = []) -> Choice:
	var options: Array[ChoiceOption] = []
	var taken: Array[ItemDef] = []
	for owned in state.run.items:
		if owned.kind != ItemDef.Kind.CONSUMABLE:
			taken.append(owned)
	var factors := factors_for(state)
	var boost := state.reward_tier_boost()
	var item_pool: Array[ItemDef] = pool.filter(func(def: ItemDef) -> bool: return def != null and def.is_offered_to(state.classes))
	for i in item_count:
		var drawn := draw_item(item_pool, rarities, state.rng, taken, factors, boost)
		if drawn == null:
			break
		taken.append(drawn)
		var option := GainItemOption.new()
		option.item = drawn
		options.append(option)
	var weapon_pool := WeaponPool.obtainable(weapons, state)
	for i in weapon_count:
		var weapon := WeaponPool.roll(weapon_pool, rarities, state.rng, factors, boost)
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
	state.reward_offered()
	if options.is_empty():
		return null
	var heading := title + ("  (flawless: better odds)" if state.is_flawless() else "")
	return Choice.new(heading, options)


## One item of `pool` that is not in `taken`, rolled by rarity.
static func draw_item(pool: Array[ItemDef], rarities: Array[Rarity], rng: RandomNumberGenerator, taken: Array[ItemDef] = [], factors: Dictionary = {}, boost := 0) -> ItemDef:
	var left := pool.filter(func(def: ItemDef) -> bool: return def != null and not taken.has(def))
	return RarityPool.roll(left, rarities, rng, factors, boost) as ItemDef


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

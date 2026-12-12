class_name RewardTable
extends Resource
## What the player may pick from after clearing a room. Each item slot rolls
## like a weapon roll (RarityPool): a rarity by its weight in data/rarities,
## then an item of that rarity. A room cleared without losing health
## ("flawless") scales the weights by `flawless_weight_factors`.
## See data/rewards.tres.

@export var title := "Room cleared - pick a reward"
## Item slots per offer. Fewer if the pool runs out.
@export_range(0, 9) var item_count := 2
## Rarity id -> factor on its roll weight after a flawless room.
@export var flawless_weight_factors: Dictionary = {&"rare": 2.0, &"legendary": 3.0}
## Offered after the items whenever available (healing, for example).
@export var extra_options: Array[ChoiceOption] = []


## The weight factors for the room `state` has just cleared.
func factors_for(state: GameState) -> Dictionary:
	return flawless_weight_factors if state.is_flawless() else {}


## The reward choice for the room `state` has just cleared, drawing items
## from `pool`. Null if there is nothing to offer.
func make_choice(state: GameState, pool: Array[ItemDef], rarities: Array[Rarity]) -> Choice:
	var options: Array[ChoiceOption] = []
	var taken: Array[ItemDef] = []
	var factors := factors_for(state)
	for i in item_count:
		var drawn := draw_item(pool, rarities, state.rng, taken, factors)
		if drawn == null:
			break
		taken.append(drawn)
		var option := GainItemOption.new()
		option.item = drawn
		options.append(option)
	for option in extra_options:
		if option != null and option.is_available(state):
			options.append(option)
	if options.is_empty():
		return null
	var heading := title + ("  (flawless: better odds)" if state.is_flawless() else "")
	return Choice.new(heading, options)


## One item of `pool` that is not in `taken`, rolled by rarity.
static func draw_item(pool: Array[ItemDef], rarities: Array[Rarity], rng: RandomNumberGenerator, taken: Array[ItemDef] = [], factors: Dictionary = {}) -> ItemDef:
	var left := pool.filter(func(def: ItemDef) -> bool: return def != null and not taken.has(def))
	return RarityPool.roll(left, rarities, rng, factors) as ItemDef

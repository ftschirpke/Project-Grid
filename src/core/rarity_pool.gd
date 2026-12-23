class_name RarityPool
extends RefCounted
## Rolls one piece of content (weapons, items: anything with a `rarity` id)
## in two steps: first a rarity by its roll weight, then one piece of that
## rarity, all equally likely. Rarities without any content are left out of
## the roll. `factors` (rarity id -> number) scale single weights, e.g. to
## make rare rewards likelier after a flawless room. `boost` moves the rolled
## rarity that many tiers up (Four Leaf Clover): to the first higher tier that
## has content left, or, if no higher tier has any, the highest one below.


static func roll(content: Array, rarities: Array[Rarity], rng: RandomNumberGenerator, factors: Dictionary = {}, boost := 0) -> Resource:
	var tiers := _rollable_tiers(content, rarities, factors)
	if tiers.is_empty():
		return null
	var tier := _roll_tier(tiers, rng)
	if boost > 0:
		tier = boosted(tiers, tier, boost)
	var picked: Array = tier.content
	return picked[rng.randi_range(0, picked.size() - 1)]


## The tier `boost` tiers above `rolled` (tiers are in rarity order, most
## common first): the first one at or above that height, else the highest
## one below it.
static func boosted(tiers: Array[Dictionary], rolled: Dictionary, boost: int) -> Dictionary:
	# Heights count every rarity, also those with nothing left in this roll.
	var wanted := int(rolled.height) + boost
	var best := rolled
	for tier in tiers:
		if int(tier.height) >= wanted:
			return tier
		if int(tier.height) > int(best.height):
			best = tier
	return best


## Content -> its chance to be rolled, between 0 and 1.
static func chances(content: Array, rarities: Array[Rarity], factors: Dictionary = {}) -> Dictionary:
	var tiers := _rollable_tiers(content, rarities, factors)
	var total := _total_weight(tiers)
	var out := {}
	for tier in tiers:
		for piece: Resource in tier.content:
			out[piece] = tier.weight / total / tier.content.size()
	return out


static func _rollable_tiers(content: Array, rarities: Array[Rarity], factors: Dictionary) -> Array[Dictionary]:
	var tiers: Array[Dictionary] = []
	for height in rarities.size():
		var rarity := rarities[height]
		if rarity == null:
			continue
		var weight: float = rarity.roll_weight * float(factors.get(rarity.id, 1.0))
		if weight <= 0.0:
			continue
		var of_rarity := content.filter(func(piece: Resource) -> bool: return piece != null and piece.get(&"rarity") == rarity.id)
		if not of_rarity.is_empty():
			tiers.append({"rarity": rarity, "weight": weight, "content": of_rarity, "height": height})
	return tiers


static func _total_weight(tiers: Array[Dictionary]) -> float:
	var total := 0.0
	for tier in tiers:
		total += tier.weight
	return total


static func _roll_tier(tiers: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var roll_left := rng.randf() * _total_weight(tiers)
	for tier in tiers:
		roll_left -= tier.weight
		if roll_left <= 0.0:
			return tier
	return tiers[-1]

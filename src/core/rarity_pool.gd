class_name RarityPool
extends RefCounted
## Rolls one piece of content (weapons, items: anything with a `rarity` id)
## in two steps: first a rarity by its roll weight, then one piece of that
## rarity, all equally likely. Rarities without any content are left out of
## the roll. `factors` (rarity id -> number) scale single weights, e.g. to
## make rare rewards likelier after a flawless room. `tiers_up` moves the
## rolled rarity that many steps towards the rarest one that has content
## (after beating a mini boss, for example).


static func roll(content: Array, rarities: Array[Rarity], rng: RandomNumberGenerator, factors: Dictionary = {}, tiers_up := 0) -> Resource:
	var tiers := _rollable_tiers(content, rarities, factors)
	if tiers.is_empty():
		return null
	var rolled := tiers.find(_roll_tier(tiers, rng))
	var picked: Array = tiers[mini(rolled + maxi(tiers_up, 0), tiers.size() - 1)].content
	return picked[rng.randi_range(0, picked.size() - 1)]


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
	for rarity in rarities:
		if rarity == null:
			continue
		var weight: float = rarity.roll_weight * float(factors.get(rarity.id, 1.0))
		if weight <= 0.0:
			continue
		var of_rarity := content.filter(func(piece: Resource) -> bool: return piece != null and piece.get(&"rarity") == rarity.id)
		if not of_rarity.is_empty():
			tiers.append({"rarity": rarity, "weight": weight, "content": of_rarity})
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

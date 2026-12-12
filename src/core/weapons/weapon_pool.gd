class_name WeaponPool
extends RefCounted


static func obtainable(weapons: Array[WeaponDef], state: GameState) -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for weapon in weapons:
		if weapon != null and not state.weapons.has(weapon) and state.is_in_pool(weapon):
			out.append(weapon)
	return out


static func roll_for(state: GameState, weapons: Array[WeaponDef], rarities: Array[Rarity]) -> WeaponDef:
	return roll(obtainable(weapons, state), rarities, state.rng)


static func roll(weapons: Array[WeaponDef], rarities: Array[Rarity], rng: RandomNumberGenerator) -> WeaponDef:
	var tiers := _rollable_tiers(weapons, rarities)
	if tiers.is_empty():
		return null
	var tier_weapons: Array = _roll_tier(tiers, rng).weapons
	return tier_weapons[rng.randi_range(0, tier_weapons.size() - 1)]


static func chances(weapons: Array[WeaponDef], rarities: Array[Rarity]) -> Dictionary:
	var tiers := _rollable_tiers(weapons, rarities)
	var total := _total_weight(tiers)
	var out := {}
	for tier in tiers:
		for weapon: WeaponDef in tier.weapons:
			out[weapon] = tier.rarity.roll_weight / total / tier.weapons.size()
	return out


static func _rollable_tiers(weapons: Array[WeaponDef], rarities: Array[Rarity]) -> Array[Dictionary]:
	var tiers: Array[Dictionary] = []
	for rarity in rarities:
		if rarity == null or rarity.roll_weight <= 0.0:
			continue
		var of_rarity := weapons.filter(func(weapon: WeaponDef) -> bool: return weapon.rarity == rarity.id)
		if not of_rarity.is_empty():
			tiers.append({"rarity": rarity, "weapons": of_rarity})
	return tiers


static func _total_weight(tiers: Array[Dictionary]) -> float:
	var total := 0.0
	for tier in tiers:
		total += tier.rarity.roll_weight
	return total


static func _roll_tier(tiers: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var roll_left := rng.randf() * _total_weight(tiers)
	for tier in tiers:
		roll_left -= tier.rarity.roll_weight
		if roll_left <= 0.0:
			return tier
	return tiers[-1]

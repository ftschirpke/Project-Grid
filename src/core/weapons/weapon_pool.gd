class_name WeaponPool
extends RefCounted
## Weapon rolls. The roll itself is RarityPool's, shared with items.


static func obtainable(weapons: Array[WeaponDef], state: GameState) -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for weapon in weapons:
		if weapon != null and not state.loadout.weapons.has(weapon) and state.is_in_pool(weapon):
			out.append(weapon)
	return out


static func roll_for(state: GameState, weapons: Array[WeaponDef], rarities: Array[Rarity], factors: Dictionary = {}) -> WeaponDef:
	return roll(obtainable(weapons, state), rarities, state.rng, factors)


static func roll(weapons: Array[WeaponDef], rarities: Array[Rarity], rng: RandomNumberGenerator, factors: Dictionary = {}, tiers_up := 0) -> WeaponDef:
	return RarityPool.roll(weapons, rarities, rng, factors, tiers_up) as WeaponDef


static func chances(weapons: Array[WeaponDef], rarities: Array[Rarity]) -> Dictionary:
	return RarityPool.chances(weapons, rarities)

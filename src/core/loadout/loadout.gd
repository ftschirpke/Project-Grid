class_name Loadout
extends RefCounted
## What the player fights with: classes, moves, carried weapons and the
## abilities those bring. Every room works on its own copy().

var classes: Array[ClassDef] = []
## The kinds of move the player can make.
var moves: Array[MoveDef] = []
## The weapon carried longest comes first.
var weapons: Array[WeaponDef] = []
var max_weapons := 1
## Runtime copies, which upgrades modify. Abilities triggered by the same
## move resolve in this order.
var abilities: Array[AbilityDef] = []
## WeaponDef -> its entries of `abilities`; two weapons can share one.
var _abilities_of: Dictionary = {}


static func from_config(player: PlayerConfig) -> Loadout:
	var loadout := Loadout.new()
	loadout.classes = player.classes.duplicate()
	loadout.moves = player.move_list()
	loadout.max_weapons = player.max_weapons
	for weapon in player.weapons:
		loadout.equip(weapon)
	return loadout


func copy() -> Loadout:
	var out := Loadout.new()
	out.classes = classes.duplicate()
	out.moves = moves.duplicate()
	out.weapons = weapons.duplicate()
	out.max_weapons = max_weapons
	var copies := {}
	for ability in abilities:
		copies[ability] = ability.instantiate()
		out.abilities.append(copies[ability])
	for weapon: WeaponDef in _abilities_of:
		out._abilities_of[weapon] = _abilities_of[weapon].map(func(ability: AbilityDef) -> AbilityDef: return copies[ability])
	return out


## Carries `weapon`. With no room left, the weapon carried longest is dropped.
func equip(weapon: WeaponDef) -> void:
	if weapon == null or weapons.has(weapon):
		return
	while weapons.size() >= maxi(1, max_weapons):
		_drop(weapons[0])
	weapons.append(weapon)
	_abilities_of[weapon] = []
	for ability in weapon.abilities:
		if ability != null:
			_add_ability(weapon, ability)


## The weapon carried longest gains `ability`, and takes it along when it is
## dropped. Without a weapon there is nothing to learn it with.
func learn(ability: AbilityDef) -> void:
	if can_learn(ability):
		_add_ability(weapons[0], ability)


func can_learn(ability: AbilityDef) -> bool:
	return ability != null and not weapons.is_empty() and find_ability(ability.id) == null


func find_ability(id: StringName) -> AbilityDef:
	for ability in abilities:
		if ability.id == id:
			return ability
	return null


## Whether the player's moves can walk the patterns of a weapon or ability.
func can_walk(content: Resource) -> bool:
	var offered: Array[Vector2i] = []
	for move in moves:
		offered.append_array(move.offsets)
	return content.call(&"is_walkable_with", offered)


func _add_ability(weapon: WeaponDef, ability: AbilityDef) -> void:
	var owned := find_ability(ability.id)
	if owned == null:
		owned = ability.instantiate()
		abilities.append(owned)
	_abilities_of[weapon].append(owned)


func _drop(weapon: WeaponDef) -> void:
	var brought: Array = _abilities_of[weapon]
	weapons.erase(weapon)
	_abilities_of.erase(weapon)
	for ability: AbilityDef in brought:
		if not _abilities_of.values().any(func(others: Array) -> bool: return others.has(ability)):
			abilities.erase(ability)

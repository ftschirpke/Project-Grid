extends "res://tests/rules_test.gd"

const CORRIDOR := "P...E"
const RIGHT := Vector2i(1, 0)
const DOUBLE_RIGHT := Vector2i(2, 0)
const TRIPLE_RIGHT := Vector2i(3, 0)


func ability(id: StringName, damage: int, sequence: Array[Vector2i] = [RIGHT]) -> AbilityDef:
	var effect := DamageEffect.new()
	effect.amount = damage
	var def := AbilityDef.new()
	def.id = id
	def.sequence = sequence
	def.rotatable = false
	def.area = [RIGHT] as Array[Vector2i]
	def.effects = [effect] as Array[AbilityEffect]
	return def


func weapon(id: StringName, abilities: Array[AbilityDef]) -> WeaponDef:
	var def := WeaponDef.new()
	def.id = id
	def.abilities = abilities
	return def


## Weapon with one ability of the same id.
func simple_weapon(id: StringName, damage: int) -> WeaponDef:
	return weapon(id, [ability(id, damage)] as Array[AbilityDef])


func class_with(offsets: Array[Vector2i]) -> ClassDef:
	var move := MoveDef.new()
	move.offsets = offsets
	move.jumps = true
	var def := ClassDef.new()
	def.moves = [move] as Array[MoveDef]
	return def


func carrying(weapons: Array[WeaponDef], max_weapons := 1, overrides: Dictionary = {}, classes: Array[ClassDef] = [], rewards: RewardTable = null, pools: Dictionary = {}) -> Game:
	var cfg: GameConfig = _base.duplicate()
	cfg.random_seed = 1
	cfg.rewards = rewards
	cfg.rules = _base.rules.duplicate()
	cfg.rules.player_moves_per_turn = 1
	cfg.rules.win_on_all_enemies_dead = false
	cfg.rules.rooms_per_run = 0
	for key in overrides:
		cfg.rules.set(key, overrides[key])
	cfg.player = PlayerConfig.new()
	cfg.player.max_health = 5
	cfg.player.weapons = weapons
	cfg.player.max_weapons = max_weapons
	var walker := class_with([RIGHT, Vector2i(-1, 0)] as Array[Vector2i])
	cfg.player.classes = [walker] as Array[ClassDef]
	cfg.player.classes.append_array(classes)
	return build_game(cfg, CORRIDOR, _tiles, _enemies, pools)


func pick(game: Game, option: ChoiceOption) -> void:
	game.state.offer_choice(Choice.new("Test", [option] as Array[ChoiceOption]))
	game.choose(0)


func equip(game: Game, def: WeaponDef) -> void:
	var option := EquipWeaponOption.new()
	option.weapon = def
	pick(game, option)


func learning(def: AbilityDef) -> GainAbilityOption:
	var option := GainAbilityOption.new()
	option.ability = def
	return option


func upgrade(id: StringName, delta: int) -> UpgradeAbilityOption:
	var option := UpgradeAbilityOption.new()
	option.ability_id = id
	option.delta = delta
	return option


## Steps right and returns what fired, in order: [[ability id, damage], ...].
func strike(game: Game) -> Array:
	var fired := []
	var record := func(type: StringName, data: Dictionary) -> void:
		if type == &"ability_fired":
			fired.append([data.ability.id, data.ability.effects[0].amount])
	var state := game.state
	state.event.connect(record)
	game.try_offset(RIGHT)
	state.event.disconnect(record)
	return fired


func enter_next_room(game: Game) -> void:
	walk_to_exit(game)
	check(game.next_room(), "the next room opens")


func gain_restart_item(game: Game, id := &"glass") -> ItemDef:
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), id)
	game.state.gain_item(glass)
	return glass


# --- carrying weapons --------------------------------------------------------

func test_player_fights_with_all_carried_weapons() -> void:
	var game := carrying([weapon(&"pair", [ability(&"a", 1), ability(&"b", 2)] as Array[AbilityDef]), simple_weapon(&"c", 3)] as Array[WeaponDef], 2)
	eq(strike(game), [[&"a", 1], [&"b", 2], [&"c", 3]], "every ability, in the order carried")


func test_player_has_moves_of_all_classes() -> void:
	var game := carrying([] as Array[WeaponDef], 1, {}, [class_with([DOUBLE_RIGHT] as Array[Vector2i])] as Array[ClassDef])
	var valid := [RIGHT, DOUBLE_RIGHT, TRIPLE_RIGHT].map(func(offset: Vector2i) -> bool: return game.preview_offset(offset).valid)
	eq(valid, [true, true, false], "moves of both classes, no others")


func test_new_weapon_replaces_longest_carried() -> void:
	var game := carrying([simple_weapon(&"a", 1), simple_weapon(&"b", 2)] as Array[WeaponDef], 2)
	equip(game, simple_weapon(&"c", 3))
	eq(strike(game), [[&"b", 2], [&"c", 3]], "first weapon dropped")
	equip(game, simple_weapon(&"d", 4))
	eq(strike(game), [[&"c", 3], [&"d", 4]], "then second")


func test_ability_of_two_weapons_fires_once() -> void:
	var b := weapon(&"b", [ability(&"shared", 1), ability(&"own", 2)] as Array[AbilityDef])
	var game := carrying([simple_weapon(&"shared", 1), b] as Array[WeaponDef], 2)
	eq(strike(game), [[&"shared", 1], [&"own", 2]], "no doubled damage")


# --- learning and upgrading --------------------------------------------------

func test_ability_of_two_weapons_stays_until_both_are_dropped() -> void:
	var shared := ability(&"shared", 1)
	var older := weapon(&"older", [shared, ability(&"own", 2)] as Array[AbilityDef])
	var newer := weapon(&"newer", [shared] as Array[AbilityDef])
	var game := carrying([older, newer] as Array[WeaponDef], 2)
	pick(game, upgrade(&"shared", 4))
	equip(game, simple_weapon(&"third", 3))
	eq(strike(game), [[&"shared", 5], [&"third", 3]], "the newer weapon still has it, with its upgrade")
	equip(game, simple_weapon(&"fourth", 4))
	eq(strike(game), [[&"third", 3], [&"fourth", 4]], "gone with the second weapon")


func test_same_ability_of_a_new_weapon_starts_over() -> void:
	var double := ability(&"double", 1, [RIGHT, RIGHT] as Array[Vector2i])
	var game := carrying([weapon(&"old", [double] as Array[AbilityDef])] as Array[WeaponDef])
	eq([strike(game), strike(game)], [[], [[&"double", 1]]], "fires on the second step")
	equip(game, weapon(&"new", [double] as Array[AbilityDef]))
	eq(strike(game), [[&"double", 1]], "the old weapon's trigger is forgotten")


func test_learned_ability_leaves_with_longest_carried_weapon() -> void:
	var game := carrying([simple_weapon(&"a", 1), simple_weapon(&"b", 2)] as Array[WeaponDef], 2)
	pick(game, learning(ability(&"learned", 7)))
	eq(strike(game), [[&"a", 1], [&"b", 2], [&"learned", 7]], "learned")
	equip(game, simple_weapon(&"c", 3))
	eq(strike(game), [[&"b", 2], [&"c", 3]], "gone together with first weapon")


func test_new_ability_is_offered_only_if_moves_walk_it() -> void:
	var walkable := learning(ability(&"walkable", 1, [RIGHT, RIGHT] as Array[Vector2i]))
	var too_far := learning(ability(&"too_far", 1, [RIGHT, DOUBLE_RIGHT] as Array[Vector2i]))
	var weapons: Array[WeaponDef] = [simple_weapon(&"a", 1)]
	var offered := func(game: Game) -> Array:
		return [walkable.is_available(game.state), too_far.is_available(game.state)]
	eq(offered.call(carrying(weapons)), [true, false], "without the long move")
	eq(offered.call(carrying(weapons, 1, {}, [class_with([DOUBLE_RIGHT] as Array[Vector2i])] as Array[ClassDef])), [true, true], "with a class that has it")
	eq(offered.call(carrying(weapons, 1, {"moves_limit_pools": false})), [true, true], "with the rule switched off")


func test_upgrade_changes_one_number_of_one_ability() -> void:
	var both := ability(&"a", 1)
	var stun := StunEffect.new()
	stun.turns = 2
	both.effects.append(stun)
	var game := carrying([weapon(&"w", [both, ability(&"b", 1)] as Array[AbilityDef])] as Array[WeaponDef])
	pick(game, upgrade(&"a", 3))
	eq(strike(game), [[&"a", 4], [&"b", 1]], "only the damage of one ability")
	var longer_stun := upgrade(&"a", 1)
	longer_stun.effect_kind = &"stun"
	longer_stun.property = &"turns"
	pick(game, longer_stun)
	var effects := game.state.loadout.find_ability(&"a").effects
	eq([effects[0].amount, effects[1].turns], [4, 3], "stun longer, damage as before")


func test_upgrade_is_lost_with_its_weapon() -> void:
	var a := simple_weapon(&"a", 1)
	var game := carrying([a] as Array[WeaponDef])
	pick(game, upgrade(&"a", 3))
	equip(game, simple_weapon(&"b", 2))
	equip(game, a)
	eq(strike(game), [[&"a", 1]], "picked up again as it was made")


# --- over rooms --------------------------------------------------------------

func test_next_room_keeps_whole_loadout() -> void:
	var game := carrying([simple_weapon(&"a", 1), simple_weapon(&"b", 2)] as Array[WeaponDef], 2, {}, [class_with([DOUBLE_RIGHT] as Array[Vector2i])] as Array[ClassDef])
	equip(game, simple_weapon(&"c", 3))
	pick(game, learning(ability(&"learned", 7)))
	pick(game, upgrade(&"c", 10))
	for room in [2, 3]:
		enter_next_room(game)
		eq(strike(game), [[&"b", 2], [&"c", 13], [&"learned", 7]], "weapons, learned ability and upgrade in room %d" % room)
		eq(game.preview_offset(DOUBLE_RIGHT).valid, true, "class moves in room %d" % room)


func test_weapons_are_dropped_in_same_order_after_room_change() -> void:
	var game := carrying([simple_weapon(&"a", 1), simple_weapon(&"b", 2)] as Array[WeaponDef], 2)
	pick(game, learning(ability(&"learned", 7)))
	enter_next_room(game)
	equip(game, simple_weapon(&"c", 3))
	eq(strike(game), [[&"b", 2], [&"c", 3]], "longest carried one goes, with what it learned")


func test_upgrades_add_up_over_rooms() -> void:
	var game := carrying([simple_weapon(&"a", 1)] as Array[WeaponDef])
	pick(game, upgrade(&"a", 1))
	enter_next_room(game)
	pick(game, upgrade(&"a", 1))
	enter_next_room(game)
	eq(strike(game), [[&"a", 3]], "one from each room")


# --- restarted room ----------------------------------------------------------

func test_restarted_room_has_loadout_as_entered() -> void:
	var game := carrying([simple_weapon(&"a", 1)] as Array[WeaponDef], 2)
	pick(game, learning(ability(&"learned", 7)))
	pick(game, upgrade(&"a", 1))
	var glass := gain_restart_item(game)
	var second_glass := gain_restart_item(game, &"second_glass")
	enter_next_room(game)
	var as_entered := [[&"a", 2], [&"learned", 7]]
	for item_used: ItemDef in [glass, second_glass]:
		pick(game, upgrade(&"a", 5))
		pick(game, upgrade(&"learned", 5))
		pick(game, learning(ability(&"late", 1)))
		equip(game, simple_weapon(&"b", 2))
		equip(game, simple_weapon(&"c", 3))
		eq(strike(game), [[&"b", 2], [&"c", 3]], "changed in this room")
		eq(game.use_item(item_used), true, "restarted with %s" % item_used.id)
		eq(strike(game), as_entered, "as entered after %s" % item_used.id)


func test_restarted_room_undoes_upgrades() -> void:
	var game := carrying([simple_weapon(&"a", 1)] as Array[WeaponDef])
	var glasses := [gain_restart_item(game), gain_restart_item(game, &"second_glass")]
	enter_next_room(game)
	for glass: ItemDef in glasses:
		pick(game, upgrade(&"a", 5))
		game.use_item(glass)
		eq(strike(game), [[&"a", 1]], "undone by %s" % glass.id)


func test_restarted_room_has_moves_as_entered() -> void:
	for gained_before: bool in [true, false]:
		var game := carrying([] as Array[WeaponDef])
		var glass := gain_restart_item(game)
		if gained_before:
			give(game, ["stay"])
		enter_next_room(game)
		if not gained_before:
			give(game, ["stay"])
		eq(game.preview_offset(Vector2i.ZERO).valid, true, "can stand still")
		game.use_item(glass)
		eq(game.preview_offset(Vector2i.ZERO).valid, gained_before, "move gained before the room: %s" % gained_before)
		eq(game.preview_offset(RIGHT).valid, true, "class moves stay")


func test_patterns_start_over_in_restarted_room() -> void:
	var game := carrying([weapon(&"w", [ability(&"double", 1, [RIGHT, RIGHT] as Array[Vector2i])] as Array[AbilityDef])] as Array[WeaponDef])
	var glass := gain_restart_item(game)
	enter_next_room(game)
	eq([strike(game), strike(game)], [[], [[&"double", 1]]], "fired before")
	game.use_item(glass)
	eq([strike(game), strike(game)], [[], [[&"double", 1]]], "and again from the start")


# --- new run -----------------------------------------------------------------

func test_new_run_starts_with_original_loadout() -> void:
	var game := carrying([simple_weapon(&"a", 1)] as Array[WeaponDef], 2)
	pick(game, upgrade(&"a", 5))
	pick(game, learning(ability(&"learned", 7)))
	equip(game, simple_weapon(&"b", 2))
	enter_next_room(game)
	game.restart()
	eq(strike(game), [[&"a", 1]], "no upgrade, nothing learned, nothing picked up")


# --- weapons and upgrades as rewards -----------------------------------------

func offer_after_room(table: RewardTable, weapons_to_find: Array[WeaponDef], overrides: Dictionary = {}, classes: Array[ClassDef] = []) -> Array[ChoiceOption]:
	var carried := simple_weapon(&"carried", 1)
	var to_find: Array[WeaponDef] = weapons_to_find + ([carried] as Array[WeaponDef])
	var pools := {"weapon_types": to_find, "rarities": [rarity(&"common", 1.0)] as Array[Rarity]}
	var game := carrying([carried] as Array[WeaponDef], 1, overrides, classes, table, pools)
	walk_to_exit(game)
	var choice := game.state.current_choice()
	return choice.options if choice != null else [] as Array[ChoiceOption]


func weapon_ids(options: Array[ChoiceOption]) -> Array:
	var ids := options.map(func(o: EquipWeaponOption) -> StringName: return o.weapon.id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids


func test_offered_weapons_are_new_and_walkable() -> void:
	var table := RewardTable.new()
	table.item_count = 0
	table.weapon_count = 9
	var find := func() -> Array[WeaponDef]:
		var far := weapon(&"far", [ability(&"far_1", 1), ability(&"far_2", 1, [DOUBLE_RIGHT] as Array[Vector2i])] as Array[AbilityDef])
		return [simple_weapon(&"near", 1), simple_weapon(&"other", 1), far] as Array[WeaponDef]
	var long_steps: Array[ClassDef] = [class_with([DOUBLE_RIGHT] as Array[Vector2i])]
	eq(weapon_ids(offer_after_room(table, find.call())), [&"near", &"other"], "each once, all patterns walkable, not the carried one")
	eq(weapon_ids(offer_after_room(table, find.call(), {}, long_steps)), [&"far", &"near", &"other"], "a class with the move adds the third")
	eq(weapon_ids(offer_after_room(table, find.call(), {"moves_limit_pools": false})), [&"far", &"near", &"other"], "no limit with the rule switched off")


func test_offered_upgrades_fit_loadout() -> void:
	var table := RewardTable.new()
	table.item_count = 0
	table.weapon_count = 0
	table.upgrade_count = 9
	var fitting: Array[ChoiceOption] = [upgrade(&"carried", 1), upgrade(&"carried", 2)]
	table.upgrades = fitting + ([upgrade(&"unknown", 1)] as Array[ChoiceOption])
	var offered := offer_after_room(table, [] as Array[WeaponDef])
	eq(offered.size(), 2, "only for the carried ability")
	check(offered.has(fitting[0]) and offered.has(fitting[1]), "each once")
	table.upgrade_count = 1
	eq(offer_after_room(table, [] as Array[WeaponDef]).size(), 1, "no more than the table allows")

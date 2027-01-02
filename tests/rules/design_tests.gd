extends "res://tests/rules_test.gd"

func test_default_design_plays_like_the_shipped_game() -> void:
	var design := Design.from_defaults(_base)
	check(design.is_usable(), "usable")
	eq([design.width(), design.height()], [16, 16], "room size")
	eq(design.abilities.size(), 11, "all abilities listed")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.enemies.size(), 6, "six enemies")
	eq(game.state.player.pos, Vector2i(5, 15), "player start")
	eq(game.state.tile_at(Vector2i(13, 0)).id, &"exit", "exit tile")
	eq(game.state.loadout.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust"], "starting abilities")
	eq(game.config.rules.fog_enabled, true, "fog on")


func test_design_is_independent_of_the_data_files() -> void:
	var design := Design.from_defaults(_base)
	var chaser := design.enemy_by_symbol("c")
	chaser.max_health = 9
	(chaser.behavior as ChaseBehavior).damage = 5
	design.tile_by_symbol("^").on_end_step[0].set("amount", 4)
	design.player.max_health = 7
	var throw := design.player.weapons[0].abilities[0]
	check(design.abilities.has(throw), "a weapon's abilities are entries of the ability list")
	throw.sequence.append(Vector2i(0, 1))
	throw.effects[0].set("amount", 6)
	eq((load("res://data/enemies/chaser.tres") as EnemyDef).max_health, 2, "enemy data untouched")
	eq(((load("res://data/enemies/chaser.tres") as EnemyDef).behavior as ChaseBehavior).damage, 1, "behaviour data untouched")
	eq((load("res://data/tiles/hazard.tres") as TileDef).on_end_step[0].get("amount"), 1, "tile data untouched")
	eq(_base.player.max_health, 3, "player data untouched")
	var data_throw := load("res://data/abilities/spear_throw.tres") as AbilityDef
	eq(data_throw.sequence.size(), 2, "ability pattern untouched")
	eq(data_throw.effects[0].get("amount"), 1, "ability effect untouched")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.player.max_hp, 7, "the game plays the edited player")
	eq(game.state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"chaser")[0].max_hp, 9, "and the edited chaser")
	eq(game.state.loadout.abilities[0].sequence.size(), 3, "and the edited ability")


func test_design_room_editing() -> void:
	var design := Design.from_defaults(_base)
	design.set_room_text("...\n.P.\n...")
	eq(design.set_cell(Vector2i(0, 0), "#"), true, "paint a wall")
	eq(design.set_cell(Vector2i(0, 0), "#"), false, "painting the same again changes nothing")
	eq(design.set_cell(Vector2i(2, 2), "c"), true, "place a chaser")
	eq(design.set_cell(Vector2i(1, 1), "#"), false, "the player start cannot be painted over")
	eq(design.set_cell(Vector2i(2, 0), "P"), true, "move the player start")
	eq(Array(design.rows), ["#.P", "...", "..c"], "one player start, old one is floor")
	design.resize(5, 4)
	eq(Array(design.rows), ["#.P..", ".....", "..c..", "....."], "grows with floor")
	design.resize(1, 1)
	eq([design.width(), design.height()], [Design.MIN_SIZE, Design.MIN_SIZE], "size is clamped")
	design.resize(5, 5)
	design.set_cell(Vector2i(4, 4), "P")
	design.resize(3, 3)
	eq(design.player_pos(), Vector2i(2, 2), "a cut-off player start moves inside")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq([game.state.width, game.state.height], [3, 3], "the game plays the edited room")
	eq(game.state.player.pos, Vector2i(2, 2), "from the edited start")


func test_design_ability_list() -> void:
	var design := Design.from_defaults(_base)
	var lance: AbilityDef
	for a in design.abilities:
		if a.id == &"lance":
			lance = a
	eq(design.player_has_ability(lance), false, "an ability in no carried weapon is not the player's")
	var spear := design.weapon_by_id(&"spear")
	var sword := design.weapon_by_id(&"sword")
	var fresh := AbilityDef.new()
	fresh.id = design.free_ability_id()
	eq(fresh.id, &"custom_1", "first free id")
	design.add_ability(fresh)
	eq(design.free_ability_id(), &"custom_2", "next free id")
	eq(design.weapons_with(fresh).size(), 0, "a new ability is in no weapon unless asked")
	var joined := AbilityDef.new()
	joined.id = design.free_ability_id()
	design.add_ability(joined, [spear, sword] as Array[WeaponDef])
	eq(design.weapons_with(joined), [spear, sword] as Array[WeaponDef], "or in the weapons named")
	eq([design.player_has_ability(joined), design.player_has_ability(fresh)], [true, false], "the player has it through the carried spear")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.loadout.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust", joined.id], "and plays it")
	design.remove_ability(joined)
	check(not design.abilities.has(joined) and not spear.abilities.has(joined) and not sword.abilities.has(joined), "removed everywhere")


func test_design_testing_aids() -> void:
	var design := Design.from_defaults(_base)
	design.fog_off = true
	design.invulnerable = true
	var config := design.make_config(_base)
	eq([config.rules.fog_enabled, config.rules.player_invulnerable], [false, true], "switches set")
	eq([_base.rules.fog_enabled, _base.rules.player_invulnerable], [true, false], "shipped rules untouched")


func test_design_survives_saving_and_loading() -> void:
	var path := "res://local/_test_design.tres"
	var design := Design.from_defaults(_base)
	design.set_cell(Vector2i(0, 15), "#")
	design.enemy_by_symbol("B").max_health = 11
	design.abilities[0].mirrorable = true
	design.invulnerable = true
	var added := AbilityDef.new()
	added.id = design.free_ability_id()
	added.sequence = pat([U, L, U])
	added.area = [Vector2i(0, 1)] as Array[Vector2i]
	var stun := StunEffect.new()
	stun.turns = 3
	stun.area = [Vector2i(1, 1)] as Array[Vector2i]
	added.effects = [stun] as Array[AbilityEffect]
	design.add_ability(added, design.player.weapons)
	eq(design.save(path), OK, "saved")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "loaded")
	if loaded == null:
		return
	eq(Array(loaded.rows), Array(design.rows), "room")
	eq(loaded.enemy_by_symbol("B").max_health, 11, "enemy tuning")
	eq(loaded.abilities[0].mirrorable, true, "ability flag")
	eq(loaded.invulnerable, true, "testing aid")
	eq(loaded.abilities.size(), 12, "added ability kept")
	var again := loaded.abilities[11]
	eq([again.id, again.sequence], [&"custom_1", pat([U, L, U])], "its id and pattern")
	eq([(again.effects[0] as StunEffect).turns, again.effects[0].area], [3, [Vector2i(1, 1)]], "its effect with its own area")
	eq(loaded.player.weapons[0].abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust", &"custom_1"], "the carried weapon has the added ability")
	check(loaded.player.weapons[0].abilities[2] == again, "as the same entry of the ability list")
	eq(loaded.player.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"spear"], "the carried weapon")
	check(loaded.weapons.has(loaded.player.weapons[0]), "which is still an entry of the weapon list")
	check(loaded.abilities.has(loaded.player.weapons[0].abilities[0]), "with abilities that are entries of the ability list")
	eq(Design.load_saved("res://local/_missing.tres", _base), null, "no file, no design")


## A design as saved before move types existed: the pattern as directions,
## no moves, no version.
const OLD_DESIGN := """[gd_resource type="Resource" script_class="Design" load_steps=8 format=3]

[ext_resource type="Script" path="res://src/core/design.gd" id="1"]
[ext_resource type="Script" path="res://src/core/abilities/ability_def.gd" id="2"]
[ext_resource type="Script" path="res://src/core/player_config.gd" id="3"]
[ext_resource type="Script" path="res://src/core/tiles/tile_def.gd" id="4"]
[ext_resource type="Script" path="res://src/core/enemies/enemy_def.gd" id="5"]

[sub_resource type="Resource" id="hook"]
script = ExtResource("2")
id = &"hook"
display_name = "Hook"
pattern = Array[int]([0, 1, 2, 3])
rotatable = false
area = Array[Vector2i]([Vector2i(0, 1)])

[sub_resource type="Resource" id="player"]
script = ExtResource("3")
max_health = 7
starting_abilities = Array[ExtResource("2")]([SubResource("hook")])

[sub_resource type="Resource" id="floor"]
script = ExtResource("4")
id = &"floor"
symbol = "."

[resource]
script = ExtResource("1")
rows = PackedStringArray("P..", "...", "...")
abilities = Array[ExtResource("2")]([SubResource("hook")])
player = SubResource("player")
enemies = Array[ExtResource("5")]([])
tiles = Array[ExtResource("4")]([SubResource("floor")])
fog_off = true
"""


func test_design_from_before_move_types_is_upgraded() -> void:
	var path := "res://local/_test_old_design.tres"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://local"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(OLD_DESIGN)
	file.close()
	var loaded := Design.load_saved(path, _base)
	check(loaded != null, "an old design still loads")
	if loaded == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	eq(loaded.abilities[0].sequence, pat([U, R, D, L]), "its pattern of directions became offsets")
	eq([loaded.player.max_health, loaded.fog_off], [7, true], "its edits are kept")
	eq(loaded.moves.size(), 4, "it gets the default move types")
	eq(loaded.player.move_list().map(func(m: MoveDef) -> StringName: return m.id), [&"step"], "and a player who steps")
	check(loaded.moves.has(loaded.player.move_list()[0]), "the player's move is an entry of the list")
	eq(loaded.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"fighter", &"mage", &"ranger"], "it gets the default classes")
	eq(loaded.player.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"fighter"], "a player who only steps is a fighter")
	check(loaded.class_by_id(&"mage").moves.all(func(m: MoveDef) -> bool: return loaded.moves.has(m)), "class moves are entries of the list")
	eq(loaded.player.moves.size(), 0, "the player owns no moves directly any more")
	eq(loaded.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"bow", &"halberd", &"runeblade", &"spear", &"staff", &"sword", &"weapon_1"], "it gets the default weapons and one of its own")
	eq([loaded.rarities.size(), loaded.player.weapons[0].rarity], [3, &"common"], "and the rarities, its own weapon being common")
	eq(loaded.player.weapons.map(func(w: WeaponDef) -> String: return w.display_name), [Design.UPGRADED_WEAPON_NAME], "its loose abilities became a weapon the player carries")
	eq(loaded.player.weapons[0].abilities, loaded.abilities.slice(0, 1), "holding exactly those abilities")
	eq(loaded.player.starting_abilities.size(), 0, "the player has no abilities without a weapon any more")
	check(loaded.weapon_by_id(&"staff").abilities.all(func(a: AbilityDef) -> bool: return loaded.abilities.has(a)), "weapon abilities are entries of the list")
	eq(loaded.version, Design.VERSION, "marked as current")
	var game := Game.new(loaded.make_config(_base), loaded.room_text(), loaded.tiles, loaded.enemies)
	eq(game.try_move(R), true, "and it plays")
	eq(game.state.loadout.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"hook"], "with the abilities it had")

	loaded.set_class(loaded.player.classes[0], false)
	eq(loaded.save(path), OK, "saved in the new format")
	var again := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(again != null, "loads again")
	if again == null:
		return
	eq(again.abilities[0].sequence, pat([U, R, D, L]), "pattern kept")
	eq(again.player.classes.size(), 0, "no class stays no class")
	eq([again.moves.size(), again.classes.size()], [4, 3], "the lists are kept")


## A design as saved before classes existed: the player owns moves directly.
const MOVES_ONLY_DESIGN := """[gd_resource type="Resource" script_class="Design" load_steps=9 format=3]

[ext_resource type="Script" path="res://src/core/design.gd" id="1"]
[ext_resource type="Script" path="res://src/core/abilities/ability_def.gd" id="2"]
[ext_resource type="Script" path="res://src/core/player_config.gd" id="3"]
[ext_resource type="Script" path="res://src/core/tiles/tile_def.gd" id="4"]
[ext_resource type="Script" path="res://src/core/enemies/enemy_def.gd" id="5"]
[ext_resource type="Script" path="res://src/core/moves/move_def.gd" id="6"]

[sub_resource type="Resource" id="step"]
script = ExtResource("6")
id = &"step"
display_name = "My Step"
offsets = Array[Vector2i]([Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)])

[sub_resource type="Resource" id="leap"]
script = ExtResource("6")
id = &"leap"
display_name = "Leap"
offsets = Array[Vector2i]([Vector2i(0, 2)])
jumps = true

[sub_resource type="Resource" id="player"]
script = ExtResource("3")
moves = Array[ExtResource("6")]([SubResource("step"), SubResource("leap")])

[sub_resource type="Resource" id="floor"]
script = ExtResource("4")
id = &"floor"
symbol = "."

[resource]
script = ExtResource("1")
rows = PackedStringArray("...", "...", "P..")
abilities = Array[ExtResource("2")]([])
moves = Array[ExtResource("6")]([SubResource("step"), SubResource("leap")])
player = SubResource("player")
version = 2
enemies = Array[ExtResource("5")]([])
tiles = Array[ExtResource("4")]([SubResource("floor")])
"""


func test_design_from_before_classes_is_upgraded() -> void:
	var path := "res://local/_test_moves_only_design.tres"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://local"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(MOVES_ONLY_DESIGN)
	file.close()
	var loaded := Design.load_saved(path, _base)
	check(loaded != null, "a design without classes still loads")
	if loaded == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	eq(loaded.player.classes.size(), 1, "the player's moves became one class")
	var custom := loaded.player.classes[0]
	eq(custom.display_name, Design.UPGRADED_CLASS_NAME, "named as an upgraded class")
	eq(custom.moves.map(func(m: MoveDef) -> StringName: return m.id), [&"step", &"leap"], "holding exactly the old moves")
	check(loaded.classes.has(custom), "it is an entry of the class list")
	eq(loaded.class_by_id(&"fighter").moves[0].display_name, "My Step", "default classes use the design's own edited moves")
	eq(loaded.moves.map(func(m: MoveDef) -> StringName: return m.id), [&"step", &"leap", &"stay", &"diagonal"], "moves the default classes need are added")
	var game := Game.new(loaded.make_config(_base), loaded.room_text(), loaded.tiles, loaded.enemies)
	eq(game.try_offset(Vector2i(0, -2)), true, "and the old leap still plays")
	eq(loaded.save(path), OK, "saved in the new format")
	var again := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(again != null, "loads again")
	if again == null:
		return
	eq(again.player.classes[0].moves.size(), 2, "the class survives saving")
	check(again.moves.has(again.player.classes[0].moves[1]), "its moves are still entries of the list")


func test_design_moves() -> void:
	var design := Design.from_defaults(_base)
	eq(design.moves.size(), 4, "the four shipped move types")
	eq(design.player.move_list().size(), 1, "the player steps")
	check(design.moves.has(design.player.move_list()[0]), "with the design's own copy")
	check(design.player.move_list()[0] != _base.player.move_list()[0], "not the data file's")
	var dash := MoveDef.new()
	dash.id = design.free_move_id()
	dash.offsets = [Vector2i(0, 2)] as Array[Vector2i]
	design.add_move(dash)
	eq([dash.id, design.moves.size(), design.has_move(dash)], [&"move_1", 5, false], "a new move belongs to no class")
	var fighter := design.class_by_id(&"fighter")
	design.set_class_move(fighter, dash, true)
	eq(design.has_move(dash), true, "the player has it through their class")
	var game := Game.new(design.make_config(_base), "...\n...\nP..", design.tiles, design.enemies)
	eq(game.try_offset(Vector2i(0, -2)), true, "and it is played")
	design.remove_move(dash)
	eq([design.moves.size(), fighter.moves.size()], [4, 1], "removed from the list and from the class")


func test_design_classes() -> void:
	var design := Design.from_defaults(_base)
	eq(design.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"fighter", &"mage", &"ranger"], "the shipped classes")
	var fighter := design.class_by_id(&"fighter")
	var mage := design.class_by_id(&"mage")
	var ranger := design.class_by_id(&"ranger")
	eq(design.player.classes, [fighter] as Array[ClassDef], "the player is a fighter, the design's own copy")
	check(fighter != _base.player.classes[0], "not the data file's")
	check(mage.moves[0] == fighter.moves[0] and design.moves.has(mage.moves[0]), "classes share the design's moves")
	eq(design.player_can_move_by(Vector2i(1, 1)), false, "a fighter cannot step diagonally")
	eq(design.set_class(ranger, true), true, "a second class")
	eq(design.player_can_move_by(Vector2i(1, 1)), true, "a fighter and ranger can")
	eq(design.player.move_list().size(), 2, "the shared step counts once")
	eq(design.set_class(mage, true), false, "a third class is over the limit")
	eq(design.has_class(mage), false, "and is not taken")
	design.set_class(fighter, false)
	design.set_class(mage, true)
	eq(design.player.classes, [mage, ranger] as Array[ClassDef], "the player's classes keep list order")
	var knight := design.move_by_id(&"knight")
	design.set_class_move(mage, knight, true)
	eq(mage.moves.map(func(m: MoveDef) -> StringName: return m.id), [&"knight", &"stay", &"step"], "a class's moves keep move-list order")
	var game := Game.new(design.make_config(_base), "...\n...\nP..", design.tiles, design.enemies)
	eq(game.state.loadout.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"mage", &"ranger"], "the game plays the classes")
	eq(game.state.loadout.moves.size(), 4, "with all their moves")
	eq(game.try_offset(Vector2i(1, -2)), true, "the knight jump is played")
	var fresh := ClassDef.new()
	fresh.id = design.free_class_id()
	eq(fresh.id, &"class_1", "first free id")
	design.add_class(fresh)
	design.set_class(ranger, false)
	design.set_class(fresh, true)
	design.remove_class(fresh)
	check(not design.classes.has(fresh) and not design.has_class(fresh), "removed everywhere")


func test_design_weapons() -> void:
	var design := Design.from_defaults(_base)
	eq(design.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"bow", &"halberd", &"runeblade", &"spear", &"staff", &"sword"], "the shipped weapons")
	var spear := design.weapon_by_id(&"spear")
	var sword := design.weapon_by_id(&"sword")
	var bow := design.weapon_by_id(&"bow")
	eq(design.player.weapons, [spear] as Array[WeaponDef], "the player carries the spear, the design's own copy")
	check(spear != _base.player.weapons[0], "not the data file's")
	check(design.player_has_ability(spear.abilities[0]), "its abilities are the player's, through the weapon")
	design.set_weapon(sword, true)
	eq(design.player.weapons, [sword] as Array[WeaponDef], "with room for one, taking another swaps")
	design.player.max_weapons = 2
	design.set_weapon(bow, true)
	eq(design.player.weapons, [sword, bow] as Array[WeaponDef], "with room for two both are carried, in the order taken")
	var lance: AbilityDef = Design._by_id(design.abilities, &"lance")
	design.set_weapon_ability(sword, lance, true)
	eq(sword.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"l_strike", &"lance", &"loop"], "a weapon's abilities keep ability-list order")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.loadout.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"l_strike", &"lance", &"loop", &"piercing_shot", &"volley"], "the game plays the abilities of the carried weapons")
	design.remove_ability(lance)
	eq(sword.abilities.size(), 2, "a deleted ability leaves its weapons")
	var fresh := WeaponDef.new()
	fresh.id = design.free_weapon_id()
	eq(fresh.id, &"weapon_1", "first free id")
	design.add_weapon(fresh)
	design.set_weapon(fresh, true)
	design.remove_weapon(fresh)
	check(not design.weapons.has(fresh) and not design.has_weapon(fresh), "removed everywhere")


func test_equipping_weapons() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	var spear := game.state.loadout.weapons[0]
	eq(spear.id, &"spear", "the shipped player carries the spear")
	var sword := load("res://data/weapons/sword.tres") as WeaponDef
	var staff := load("res://data/weapons/staff.tres") as WeaponDef
	var extra := AbilityDef.new()
	extra.id = &"extra"
	game.state.loadout.learn(extra)
	eq(game.state.loadout.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust", &"extra"], "the spear learns an ability")
	moves(game, "UU")
	check(game.state.last_trigger.has(&"spear_throw"), "the spear throw fired")
	game.state.equip(sword)
	eq(game.state.loadout.weapons, [sword] as Array[WeaponDef], "the sword replaces the spear")
	eq(game.state.loadout.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"l_strike", &"loop"], "and so do its abilities; what the spear learned leaves with it")
	eq(Loadout.new().can_learn(extra), false, "without a weapon nothing can be learned")
	game.state.equip(WeaponDef.new())
	eq(game.state.loadout.abilities.size(), 0, "a weapon without abilities")
	game.state.equip(sword)
	check(not game.state.last_trigger.has(&"spear_throw"), "the dropped weapon's triggers are forgotten")
	check(game.state.loadout.abilities[0] != sword.abilities[0], "the abilities are runtime copies")
	game.state.loadout.max_weapons = 2
	game.state.equip(spear)
	game.state.equip(sword)
	eq(game.state.loadout.weapons, [sword, spear] as Array[WeaponDef], "two fit; carrying one twice changes nothing")
	eq(game.state.loadout.abilities.size(), 4, "abilities of both")
	game.state.equip(staff)
	eq(game.state.loadout.weapons, [spear, staff] as Array[WeaponDef], "a third drops the one carried longest")


func test_moves_limit_the_weapon_pool() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	var staff := load("res://data/weapons/staff.tres") as WeaponDef
	var bow := load("res://data/weapons/bow.tres") as WeaponDef
	var sword := load("res://data/weapons/sword.tres") as WeaponDef
	var offer := EquipWeaponOption.new()
	var offered := func(weapon: WeaponDef) -> bool:
		offer.weapon = weapon
		return offer.is_available(game.state)
	eq([offered.call(sword), offered.call(staff), offered.call(bow)], [true, false, false], "a fighter is offered the sword only")
	eq(offered.call(game.state.loadout.weapons[0]), false, "never the weapon already carried")
	game.state.loadout.moves = (load("res://data/classes/mage.tres") as ClassDef).moves.duplicate()
	eq([offered.call(sword), offered.call(staff), offered.call(bow)], [true, true, false], "a mage also the staff")
	game.state.loadout.moves = (load("res://data/classes/ranger.tres") as ClassDef).moves.duplicate()
	eq([offered.call(sword), offered.call(staff), offered.call(bow)], [true, false, true], "a ranger also the bow")
	game.state.rules.moves_limit_pools = false
	eq(offered.call(staff), true, "everything when the rule is off")
	offer.weapon = staff
	offer.apply(game.state)
	eq(game.state.loadout.weapons, [staff] as Array[WeaponDef], "taking the offer equips it")
	eq(offer.get_description(game.state), "Arcane Bolt, Nova", "described by its abilities")


func shipped_weapons() -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	out.assign(ContentLoader.load_dir(_base.weapons_dir, WeaponDef))
	return out


func shipped_rarities() -> Array[Rarity]:
	var out: Array[Rarity] = []
	for res in ContentLoader.load_dir(_base.rarities_dir, Rarity):
		out.append(res.duplicate())
	return out


func weapon_ids(weapons: Array) -> Array:
	var out := weapons.map(func(w: WeaponDef) -> String: return w.id)
	out.sort()
	return out


func test_shipped_rarities() -> void:
	var rarities := shipped_rarities()
	eq(rarities.map(func(r: Rarity) -> StringName: return r.id), [&"common", &"rare", &"legendary"], "three rarities, most common first")
	check(rarities[0].roll_weight > rarities[1].roll_weight and rarities[1].roll_weight > rarities[2].roll_weight, "rarer rolls less often")
	var known := rarities.map(func(r: Rarity) -> StringName: return r.id)
	check(shipped_weapons().all(func(w: WeaponDef) -> bool: return known.has(w.rarity)), "every shipped weapon has one of them")
	eq(WeaponDef.new().rarity, &"common", "a weapon is common unless it says otherwise")


func test_weapon_roll_picks_rarity_then_weapon() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	var weapons := shipped_weapons()
	var by_id := func(id: StringName) -> WeaponDef: return Design._by_id(weapons, id)
	eq(weapon_ids(WeaponPool.obtainable(weapons, game.state)), ["halberd", "runeblade", "sword"],
			"a fighter with the spear can get the weapons they can walk and do not carry")
	var only := func(id: StringName) -> Array[Rarity]:
		return [rarity(&"common", float(id == &"common")), rarity(&"rare", float(id == &"rare")), rarity(&"legendary", float(id == &"legendary"))] as Array[Rarity]
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"common")).id, &"sword", "common rolled: the common weapon")
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"rare")).id, &"halberd", "rare rolled: the rare one, not the staff a fighter cannot walk")
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"legendary")).id, &"runeblade", "legendary rolled: the legendary one")

	game.state.equip(by_id.call(&"halberd"))
	eq(WeaponPool.roll_for(game.state, weapons, [rarity(&"common", 1.0), rarity(&"rare", 1000000.0)] as Array[Rarity]).rarity, &"common",
			"a rarity with nothing left to get is not rolled, however heavy")
	eq(WeaponPool.roll_for(game.state, weapons, [rarity(&"rare", 1.0)] as Array[Rarity]), null, "nothing to get: no weapon")
	eq(WeaponPool.roll_for(game.state, weapons, [] as Array[Rarity]), null, "no rarities: no weapon")
	eq(WeaponPool.roll([] as Array[WeaponDef], shipped_rarities(), game.state.rng), null, "no weapons: no weapon")

	var stray := WeaponDef.new()
	stray.rarity = &"mythic"
	eq(WeaponPool.roll([stray] as Array[WeaponDef], shipped_rarities(), game.state.rng), null, "a weapon of an unknown rarity is never rolled")

	game.state.loadout.moves = (load("res://data/classes/mage.tres") as ClassDef).moves.duplicate()
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"rare")).id, &"staff", "a mage carrying the halberd rolls the staff as rare")


func test_weapon_roll_chances() -> void:
	var sword := WeaponDef.new()
	var axe := WeaponDef.new()
	var staff := WeaponDef.new()
	staff.rarity = &"rare"
	var weapons: Array[WeaponDef] = [sword, axe, staff]
	var rarities: Array[Rarity] = [rarity(&"common", 3.0), rarity(&"rare", 1.0), rarity(&"legendary", 4.0)]
	var chances := WeaponPool.chances(weapons, rarities)
	eq([chances[sword], chances[axe], chances[staff]], [0.375, 0.375, 0.25],
			"rarity by weight among rarities with a weapon, then evenly within it")
	eq(WeaponPool.chances([] as Array[WeaponDef], rarities), {}, "nothing to roll, no chances")

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	var rolled_rare := 0
	const ROLLS := 4000
	for i in ROLLS:
		if WeaponPool.roll(weapons, rarities, rng) == staff:
			rolled_rare += 1
	check(absf(float(rolled_rare) / ROLLS - 0.25) < 0.03, "rolls follow the chances (rare in %d of %d)" % [rolled_rare, ROLLS])


func test_design_rarities() -> void:
	var design := Design.from_defaults(_base)
	eq(design.rarities.map(func(r: Rarity) -> StringName: return r.id), [&"common", &"rare", &"legendary"], "the shipped rarities")
	check(design.rarities[0] != ContentLoader.load_dir(_base.rarities_dir, Rarity)[0], "as the design's own copies")
	eq(weapon_ids(design.rollable_weapons()), ["halberd", "runeblade", "sword"], "what the design's player can roll")
	var chances := design.weapon_roll_chances()
	eq(roundi(chances[design.weapon_by_id(&"sword")] * 100.0), 70, "the sword at the common weight")
	design.rarity_by_id(&"common").roll_weight = 0.0
	design.rarity_by_id(&"legendary").roll_weight = 0.0
	var rng := RandomNumberGenerator.new()
	eq(design.roll_weapon(rng).id, &"halberd", "the design rolls with its own weights")
	design.weapon_by_id(&"halberd").rarity = &"common"
	eq(design.roll_weapon(rng), null, "and its own rarities per weapon")


func test_design_from_before_rarities_is_upgraded() -> void:
	var path := "user://_test_design_v5.tres"
	var old := Design.from_defaults(_base)
	old.version = 5
	old.rarities.clear()
	old.remove_weapon(old.weapon_by_id(&"halberd"))
	old.remove_weapon(old.weapon_by_id(&"runeblade"))
	old.weapon_by_id(&"staff").rarity = &"common"
	old.weapon_by_id(&"sword").display_name = "My Sword"
	eq(old.save(path), OK, "saved as it was before rarities")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq([loaded.version, loaded.rarities.size()], [Design.VERSION, 3], "current, with the default rarities")
	eq(weapon_ids(loaded.weapons), ["bow", "halberd", "runeblade", "spear", "staff", "sword"], "the new default weapons are added")
	eq([loaded.weapon_by_id(&"staff").rarity, loaded.weapon_by_id(&"sword").display_name], [&"rare", "My Sword"], "known weapons get their rarity and keep their edits")
	check(loaded.weapon_by_id(&"halberd").abilities.all(func(a: AbilityDef) -> bool: return loaded.abilities.has(a)), "new weapons use the design's own abilities")
	eq(weapon_ids(loaded.rollable_weapons()), ["halberd", "runeblade", "sword"], "and it rolls")


func test_shipped_weapons_play() -> void:
	var mage := make(OPEN_ROOM, NO_KILL_WIN)
	mage.state.loadout.moves = (load("res://data/classes/mage.tres") as ClassDef).moves.duplicate()
	mage.state.equip(load("res://data/weapons/staff.tres"))
	var fired := record_abilities(mage)
	mage.try_move(U)
	mage.try_offset(Vector2i.ZERO)
	eq(fired.get(2), ["Arcane Bolt"], "step and stand: arcane bolt")
	mage.try_offset(Vector2i.ZERO)
	eq(fired.get(3), ["Nova"], "stand twice: nova, sharing the bolt's stand")

	var ranger := make(OPEN_ROOM, NO_KILL_WIN)
	ranger.state.loadout.moves = (load("res://data/classes/ranger.tres") as ClassDef).moves.duplicate()
	ranger.state.equip(load("res://data/weapons/bow.tres"))
	fired = record_abilities(ranger)
	ranger.try_offset(Vector2i(1, -1))
	ranger.try_offset(Vector2i(1, -1))
	eq(fired.get(2), ["Piercing Shot"], "two diagonal steps the same way: piercing shot")
	ranger.try_offset(Vector2i(-1, 1))
	ranger.try_offset(Vector2i(-1, -1))
	eq(fired.get(4), ["Volley"], "a zigzag: volley")


func test_moves_limit_the_ability_pool() -> void:
	var diagonal_only := """
.....
.....
..PA.
.....
"""
	var lance := load("res://data/abilities/lance.tres") as AbilityDef
	var game := make(diagonal_only, NO_KILL_WIN)
	eq(game.state.is_in_pool(lance), true, "a stepping player can walk the lance")
	var diagonal := load("res://data/moves/diagonal.tres") as MoveDef
	game.state.loadout.moves = [diagonal] as Array[MoveDef]
	eq(game.state.is_in_pool(lance), false, "a player who only moves diagonally cannot")
	game.state.loadout.moves.append(MoveDef.step())
	moves(game, "R")
	eq(game.state.current_choice().options.size(), 2, "with steps the pickup offers both abilities")

	game = make(diagonal_only, NO_KILL_WIN)
	game.state.loadout.moves = [diagonal] as Array[MoveDef]
	var slanted := AbilityDef.new()
	slanted.id = &"slanted"
	slanted.sequence = [Vector2i(1, 1), Vector2i(1, 1)] as Array[Vector2i]
	var offer := GainAbilityOption.new()
	offer.ability = slanted
	eq(offer.is_available(game.state), true, "a diagonal pattern is offered to them")
	offer.ability = lance
	eq(offer.is_available(game.state), false, "the lance is not")
	game.state.rules.moves_limit_pools = false
	eq(offer.is_available(game.state), true, "unless the rule is switched off")


# --- small own designs -------------------------------------------------------

const SAVED_DESIGN_PATH := "user://_test_small_design.tres"
const ROOM_WITH_START_IN_THE_MIDDLE := "...\n.P.\n..."


func own_tile(id: StringName, symbol: String) -> TileDef:
	var tile := TileDef.new()
	tile.id = id
	tile.symbol = symbol
	return tile


func own_move(id: StringName, offset: Vector2i) -> MoveDef:
	var move := MoveDef.new()
	move.id = id
	move.offsets = [offset] as Array[Vector2i]
	return move


func own_ability(id: StringName) -> AbilityDef:
	var ability := AbilityDef.new()
	ability.id = id
	ability.sequence = pat([U, U])
	return ability


func own_weapon(id: StringName, abilities: Array[AbilityDef]) -> WeaponDef:
	var weapon := WeaponDef.new()
	weapon.id = id
	weapon.abilities = abilities
	return weapon


func own_class(id: StringName, class_moves: Array[MoveDef]) -> ClassDef:
	var player_class := ClassDef.new()
	player_class.id = id
	player_class.moves = class_moves
	return player_class


func small_design(room := ROOM_WITH_START_IN_THE_MIDDLE) -> Design:
	var design := Design.new()
	design.version = Design.VERSION
	design.player = PlayerConfig.new()
	design.tiles = [own_tile(&"ground", "."), own_tile(&"stone", "#")] as Array[TileDef]
	var step := MoveDef.step()
	var slash := own_ability(&"slash")
	design.moves = [step] as Array[MoveDef]
	design.classes = [own_class(&"walker", [step] as Array[MoveDef])] as Array[ClassDef]
	design.abilities = [slash] as Array[AbilityDef]
	design.weapons = [own_weapon(&"knife", [slash] as Array[AbilityDef])] as Array[WeaponDef]
	design.rarities = [rarity(&"common", 1.0)] as Array[Rarity]
	design.player.classes = design.classes.duplicate()
	design.player.weapons = design.weapons.duplicate()
	design.set_room_text(room)
	return design


func play(design: Design, rule_overrides: Dictionary = {}) -> Game:
	var base: GameConfig = _base.duplicate()
	base.rules = _base.rules.duplicate()
	base.rules.player_moves_per_turn = 1
	base.rules.win_on_all_enemies_dead = false
	for rule in rule_overrides:
		base.rules.set(rule, rule_overrides[rule])
	return Game.new(design.make_config(base), design.room_text(), design.tiles, design.enemies)


func save_and_load(design: Design) -> Design:
	eq(design.save(SAVED_DESIGN_PATH), OK, "saved")
	var loaded := Design.load_saved(SAVED_DESIGN_PATH, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVED_DESIGN_PATH))
	return loaded


func ids(list: Array) -> Array:
	return list.map(func(entry: Resource) -> StringName: return entry.get(&"id"))


func by_id(list: Array, id: StringName) -> Resource:
	return list.filter(func(entry: Resource) -> bool: return entry.get(&"id") == id).front()


## Everything stored in `value`, with a number instead of a resource met
## before. `met` collects the resources.
func stored_content(value: Variant, met: Array[Resource]) -> Variant:
	if value is Array:
		return value.map(func(entry: Variant) -> Variant: return stored_content(entry, met))
	if value is Script or not value is Resource:
		return value
	if met.has(value):
		return met.find(value)
	met.append(value)
	var content := {}
	for property: Dictionary in value.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE and not property.name.begins_with("resource_"):
			content[property.name] = stored_content(value.get(property.name), met)
	return content


func test_default_design_equals_the_data_and_shares_nothing_with_it() -> void:
	var design := Design.from_defaults(_base)
	var copies := [design.abilities, design.moves, design.classes, design.weapons, design.rarities, design.tiles, design.enemies, design.player]
	var data := [
		ContentLoader.load_dir(_base.abilities_dir, AbilityDef), ContentLoader.load_dir(_base.moves_dir, MoveDef),
		ContentLoader.load_dir(_base.classes_dir, ClassDef), ContentLoader.load_dir(_base.weapons_dir, WeaponDef),
		ContentLoader.load_dir(_base.rarities_dir, Rarity), ContentLoader.load_dir(_base.tiles_dir, TileDef),
		ContentLoader.load_dir(_base.enemies_dir, EnemyDef), _base.player,
	]
	var copied: Array[Resource] = []
	var original: Array[Resource] = []
	check(stored_content(copies, copied) == stored_content(data, original), "the same content, shared between the same parts")
	check(not copied.any(func(copy: Resource) -> bool: return original.has(copy)), "no resource of the data files is used")
	eq(design.version, Design.VERSION, "a new design is current")


func test_default_design_lists_what_the_player_starts_with() -> void:
	var base: GameConfig = _base.duplicate()
	var hop := own_move(&"own_hop", Vector2i(0, 2))
	var slash := own_ability(&"own_slash")
	base.player = PlayerConfig.new()
	base.player.classes = [own_class(&"own_class", [hop] as Array[MoveDef])] as Array[ClassDef]
	base.player.weapons = [own_weapon(&"own_weapon", [slash] as Array[AbilityDef])] as Array[WeaponDef]
	var design := Design.from_defaults(base)
	check(design.classes.has(design.player.classes[0]), "a class that is in no data folder")
	check(design.weapons.has(design.player.weapons[0]), "a weapon that is in no data folder")
	check(design.moves.has(design.player.classes[0].moves[0]), "the moves of that class")
	check(design.abilities.has(design.player.weapons[0].abilities[0]), "the abilities of that weapon")


func test_design_that_cannot_be_played_is_unusable() -> void:
	check(small_design().is_usable(), "a small design is usable")
	var breaks := {
		"no player": func(design: Design) -> void: design.player = null,
		"no room": func(design: Design) -> void: design.rows = [],
		"a room without tiles": func(design: Design) -> void: design.rows = [""],
		"no player start": func(design: Design) -> void: design.rows = ["...", "..."],
		"rows of different length": func(design: Design) -> void: design.rows = ["P..", ".."],
		"no floor type": func(design: Design) -> void: design.tiles.remove_at(0),
		"an empty tile type": func(design: Design) -> void: design.tiles.append(null),
		"an empty enemy type": func(design: Design) -> void: design.enemies.append(null),
		"an empty ability": func(design: Design) -> void: design.abilities.append(null),
		"an empty move": func(design: Design) -> void: design.moves.append(null),
		"an empty class": func(design: Design) -> void: design.classes.append(null),
		"an empty class of the player": func(design: Design) -> void: design.player.classes.append(null),
		"an empty move of a class": func(design: Design) -> void: design.classes[0].moves.append(null),
		"an empty weapon": func(design: Design) -> void: design.weapons.append(null),
		"an empty weapon of the player": func(design: Design) -> void: design.player.weapons.append(null),
		"an empty ability of a weapon": func(design: Design) -> void: design.weapons[0].abilities.append(null),
		"an empty rarity": func(design: Design) -> void: design.rarities.append(null),
	}
	for what: String in breaks:
		var design := small_design()
		breaks[what].call(design)
		eq(design.is_usable(), false, what)


func test_unusable_file_is_not_loaded() -> void:
	check(save_and_load(small_design()) != null, "a small design loads")
	eq(save_and_load(small_design_without_start()), null, "a design without a player start does not")
	var without_player := small_design()
	without_player.player = null
	eq(save_and_load(without_player), null, "nor one without a player")
	eq(ResourceSaver.save(MoveDef.step(), SAVED_DESIGN_PATH), OK, "another resource saved in its place")
	eq(Design.load_saved(SAVED_DESIGN_PATH, _base), null, "nor a file that is no design")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVED_DESIGN_PATH))


func small_design_without_start() -> Design:
	var design := small_design()
	design.rows = ["...", "..."]
	return design


func test_saving_and_loading_keeps_everything() -> void:
	var design := Design.from_defaults(_base)
	design.set_room_text("P#c\n...")
	design.generated_rooms = false
	design.fog_off = true
	design.player.max_health = 8
	design.player.max_weapons = 3
	design.enemies[0].threat = 55
	design.enemies[1].idle = null
	design.tiles[0].enemies_avoid = true
	design.rarities.remove_at(0)
	design.rarities[0].roll_weight = 0.5
	design.remove_weapon(design.weapons[0])
	design.remove_class(design.classes[1])
	design.remove_move(design.moves[0])
	var hop := own_move(&"hop", Vector2i(0, 2))
	design.add_move(hop)
	for listed in design.classes:
		design.set_class_move(listed, hop, true)
	var loaded := save_and_load(design)
	check(loaded != null, "it loads")
	if loaded != null:
		check(stored_content(loaded, []) == stored_content(design, []), "the same content, shared between the same parts, no default brought back")


func test_room_text_is_completed_to_a_playable_room() -> void:
	var design := small_design("; a comment\n..\n\n.#..\n")
	eq(Array(design.rows), ["P...", ".#.."], "comments dropped, short rows filled with floor, a start in the corner")
	check(design.is_usable(), "usable")


func test_room_size_has_a_maximum_and_keeps_the_start() -> void:
	var design := small_design()
	design.resize(Design.MAX_SIZE + 1, Design.MAX_SIZE + 2)
	eq([design.width(), design.height()], [Design.MAX_SIZE, Design.MAX_SIZE], "no larger than the maximum")
	eq(design.player_pos(), Vector2i(1, 1), "the start stays when the room grows")
	design.resize(4, 5)
	eq([design.width(), design.height(), design.player_pos()], [4, 5, Vector2i(1, 1)], "and when it shrinks around it")
	design.set_cell(Vector2i(3, 0), design.player_symbol)
	design.resize(3, 5)
	eq(design.player_pos(), Vector2i(2, 0), "a cut-off start stays in its row")
	design = small_design_without_start()
	design.resize(4, 4)
	eq(design.player_pos(), Vector2i.ZERO, "a room without a start gets one in the corner")


func test_deleting_content_used_elsewhere() -> void:
	var design := small_design("...\n...\n.P.")
	var hop := own_move(&"hop", Vector2i(0, 2))
	var stab := own_ability(&"stab")
	design.add_move(hop)
	design.add_ability(stab)
	var hopper := own_class(&"hopper", [hop] as Array[MoveDef])
	var spare := own_weapon(&"spare", [stab] as Array[AbilityDef])
	design.add_class(hopper)
	design.add_weapon(spare)
	design.set_class(hopper, true)
	design.set_class_move(design.classes[0], hop, true)
	design.set_weapon_ability(design.weapons[0], stab, true)
	eq(play(design).try_offset(Vector2i(0, -2)), true, "the hop is played")
	eq(ids(play(design).state.loadout.abilities), [&"slash", &"stab"], "and both abilities")

	design.remove_move(hop)
	eq(ids(design.moves) + ids(design.classes[0].moves) + ids(hopper.moves), [&"step", &"step"], "a deleted move leaves every class")
	eq(play(design).try_offset(Vector2i(0, -2)), false, "and the game")
	design.remove_ability(stab)
	eq([ids(design.abilities), design.weapons_with(stab).size()], [[&"slash"], 0], "a deleted ability leaves every weapon")
	eq(ids(play(design).state.loadout.abilities), [&"slash"], "and the game")
	design.remove_weapon(spare)
	eq([ids(design.weapons), ids(design.player.weapons)], [[&"knife"], [&"knife"]], "deleting a weapon leaves the carried one")
	design.remove_weapon(design.weapons[0])
	eq([design.weapons.size(), play(design).state.loadout.weapons.size()], [0, 0], "a deleted weapon is not carried any more")
	design.remove_class(hopper)
	eq([ids(design.classes), ids(play(design).state.loadout.classes)], [[&"walker"], [&"walker"]], "a deleted class is not the player's any more")


func test_ids_stay_unique() -> void:
	var design := small_design()
	for n in 3:
		design.add_ability(own_ability(design.free_ability_id("cut")))
		design.add_move(own_move(design.free_move_id("hop"), Vector2i(0, 2)))
		design.add_class(own_class(design.free_class_id("guard"), []))
		design.add_weapon(own_weapon(design.free_weapon_id("axe"), []))
	eq(ids(design.abilities), [&"slash", &"cut_1", &"cut_2", &"cut_3"], "abilities")
	eq(ids(design.moves), [&"step", &"hop_1", &"hop_2", &"hop_3"], "moves")
	eq(ids(design.classes), [&"walker", &"guard_1", &"guard_2", &"guard_3"], "classes")
	eq(ids(design.weapons), [&"knife", &"axe_1", &"axe_2", &"axe_3"], "weapons")


func test_game_plays_the_edited_tiles_and_enemies() -> void:
	var design := small_design("....\n.P..\n...m")
	var burn := TileDamageEffect.new()
	burn.amount = 2
	var ember := own_tile(&"ember", "x")
	ember.on_end_step = [burn] as Array[TileEffect]
	design.tiles.append(ember)
	var mouse := EnemyDef.new()
	mouse.id = &"mouse"
	mouse.symbol = "m"
	mouse.max_health = 4
	design.enemies.append(mouse)
	design.player.max_health = 5
	design.set_cell(Vector2i(2, 1), "x")
	design.set_cell(Vector2i(0, 1), "#")
	design.tile_by_symbol("#").blocks_movement = true
	var game := play(design)
	eq(game.state.enemies.map(func(enemy: Unit) -> Array: return [enemy.def.id, enemy.pos, enemy.hp]), [[&"mouse", Vector2i(3, 2), 4]], "the own enemy, where it was placed")
	eq(game.try_move(L), false, "the painted wall blocks")
	eq([game.try_move(R), game.state.player.hp], [true, 3], "the own tile deals its damage")


func test_testing_aids_only_add_to_the_rules() -> void:
	var design := small_design()
	var switches := func(rules: Dictionary) -> Array:
		var played := play(design, rules).config.rules
		return [played.fog_enabled, played.player_invulnerable]
	eq(switches.call({"fog_enabled": false, "player_invulnerable": true}), [false, true], "aids off: the rules decide")
	eq(switches.call({"fog_enabled": true, "player_invulnerable": false}), [true, false], "aids off: the rules decide the other way")
	design.fog_off = true
	eq(switches.call({"fog_enabled": true, "player_invulnerable": false}), [false, false], "fog off alone")
	design.fog_off = false
	design.invulnerable = true
	eq(switches.call({"fog_enabled": true, "player_invulnerable": false}), [true, true], "invulnerable alone")


# --- designs of older versions -----------------------------------------------

func test_loose_abilities_become_a_carried_weapon() -> void:
	var old := small_design()
	old.version = 4
	old.player.weapons.clear()
	old.player.starting_abilities = old.weapons[0].abilities.duplicate()
	var loaded := save_and_load(old)
	eq([ids(loaded.player.weapons), loaded.player.starting_abilities.size()], [[&"knife"], 0], "the listed weapon with exactly these abilities")
	check(loaded.weapons.has(loaded.player.weapons[0]), "as the entry of the weapon list")
	eq(loaded.weapons.filter(func(weapon: WeaponDef) -> bool: return ids(weapon.abilities) == [&"slash"]).size(), 1, "no weapon is made for them")

	old = small_design()
	old.version = 4
	var stab := own_ability(&"stab")
	old.add_ability(stab)
	old.player.starting_abilities = [stab] as Array[AbilityDef]
	loaded = save_and_load(old)
	eq(loaded.player.weapons.map(func(weapon: WeaponDef) -> Array: return ids(weapon.abilities)), [[&"slash"], [&"stab"]], "other abilities become a weapon beside the carried one")
	eq(loaded.player.max_weapons, 2, "with room for both")
	eq(ids(play(loaded).state.loadout.abilities), [&"slash", &"stab"], "and the game plays them all")


func test_upgrade_keeps_edited_rarities() -> void:
	var old := small_design()
	old.version = 5
	old.rarities[0].roll_weight = 9.0
	var loaded := save_and_load(old)
	eq(loaded.rarity_by_id(&"common").roll_weight, 9.0, "the own weight of a known rarity")
	eq(loaded.rarities.size(), ContentLoader.load_dir(_base.rarities_dir, Rarity).size(), "the missing ones are added once")
	eq(loaded.weapon_by_id(&"knife").rarity, &"common", "an own weapon keeps its rarity")


func test_upgrade_gives_known_enemies_idle_patterns_and_adds_missing_ones() -> void:
	const SHIPPED_IDS: Array[StringName] = [&"chaser", &"kiter", &"turret", &"shooter"]
	var shipped := SHIPPED_IDS.map(func(id: StringName) -> EnemyDef: return by_id(_enemies, id))
	var symbols := shipped.map(func(enemy: EnemyDef) -> String: return enemy.symbol)
	var old := small_design()
	old.version = 7
	var own_chaser := (shipped[0] as EnemyDef).duplicate() as EnemyDef
	own_chaser.idle = null
	own_chaser.max_health = 17
	var mouse := EnemyDef.new()
	mouse.id = &"mouse"
	mouse.symbol = symbols[1]
	old.enemies = [own_chaser, mouse] as Array[EnemyDef]
	old.tiles.append(own_tile(&"ember", symbols[2]))
	old.player_symbol = symbols[3]
	old.set_room_text("..%s" % symbols[3])
	var way_out := own_tile(&"way_out", "x")
	way_out.on_enter = [TileExitEffect.new()] as Array[TileEffect]
	old.tiles.append(way_out)
	var loaded := save_and_load(old)
	check(loaded != null, "it loads")
	if loaded == null:
		return
	var chaser: EnemyDef = by_id(loaded.enemies, &"chaser")
	check(chaser.idle != null and stored_content(chaser.idle, []) == stored_content(shipped[0].idle, []), "a known enemy gets its default idle pattern")
	check(chaser.idle != shipped[0].idle, "as the design's own copy")
	eq(chaser.max_health, 17, "and keeps its edits")
	eq((by_id(loaded.enemies, &"mouse") as EnemyDef).idle, null, "an own enemy still has none")
	var wanted: Array[StringName] = [&"boss", &"kiter", &"turret", &"shooter"]
	eq(wanted.map(func(id: StringName) -> bool: return ids(loaded.enemies).has(id)), [true, false, false, false], "a default enemy is added unless an enemy, a tile or the player start has its symbol")
	check(by_id(loaded.enemies, &"boss") != by_id(_enemies, &"boss"), "as the design's own copy")
	eq(loaded.tiles.map(func(tile: TileDef) -> bool: return tile.enemies_avoid), [false, false, false, true], "enemies avoid the exit, no other tile")
	eq(loaded.version, Design.VERSION, "marked as current")


func test_upgrade_adds_defaults_only_for_what_the_version_lacked() -> void:
	const FIRST_VERSION_WITH_CLASSES := 3
	const FIRST_VERSION_WITH_RARITIES := 6
	const FIRST_VERSION_WITH_GENERATED_ROOMS := 7
	for version in range(FIRST_VERSION_WITH_CLASSES, Design.VERSION + 1):
		var old := small_design()
		old.version = version
		var loaded := save_and_load(old)
		eq([ids(loaded.classes), ids(loaded.moves)], [[&"walker"], [&"step"]], "version %d: no default class or move" % version)
		if version >= FIRST_VERSION_WITH_RARITIES:
			eq([ids(loaded.weapons), ids(loaded.rarities)], [[&"knife"], [&"common"]], "version %d: no default weapon or rarity" % version)
		eq(loaded.generated_rooms, version >= FIRST_VERSION_WITH_GENERATED_ROOMS, "version %d: generated rooms only if it knew them" % version)


func test_moves_without_a_class_become_a_class_with_its_own_id() -> void:
	var old := small_design()
	old.version = 2
	old.classes.clear()
	old.player.classes.clear()
	var hop := own_move(&"hop", Vector2i(0, 2))
	old.add_move(hop)
	old.player.moves = [hop] as Array[MoveDef]
	var loaded := save_and_load(old)
	eq(loaded.player.classes.map(func(owned: ClassDef) -> Array: return ids(owned.moves)), [[&"hop"]], "one class with the move")
	var id := loaded.player.classes[0].id
	check(id != &"" and ids(loaded.classes).count(id) == 1, "its id is no other class's")


func test_full_hands_drop_the_longest_carried_weapon() -> void:
	var design := small_design()
	design.player.weapons.clear()
	design.player.max_weapons = 2
	var axe := own_weapon(&"axe", [] as Array[AbilityDef])
	var bow := own_weapon(&"bow", [] as Array[AbilityDef])
	design.add_weapon(axe)
	design.add_weapon(bow)
	for weapon: WeaponDef in [bow, design.weapons[0], axe]:
		design.set_weapon(weapon, true)
	eq(ids(design.player.weapons), [&"knife", &"axe"], "the bow was taken first")


func test_deleted_ability_leaves_pickups() -> void:
	var design := small_design()
	var stab := own_ability(&"stab")
	design.add_ability(stab)
	var options: Array[ChoiceOption] = []
	for ability: AbilityDef in [stab, design.abilities[0]]:
		var option := GainAbilityOption.new()
		option.ability = ability
		options.append(option)
	var effect := TilePickupEffect.new()
	effect.options = options
	var shrine := own_tile(&"shrine", "o")
	shrine.on_enter = [effect] as Array[TileEffect]
	design.tiles.append(shrine)
	design.remove_ability(stab)
	eq(effect.options.map(func(option: GainAbilityOption) -> StringName: return option.ability.id), [&"slash"], "the other one stays")

	effect.options = options
	var loaded := save_and_load(design)
	var left: Array = (loaded.tiles[-1].on_enter[0] as TilePickupEffect).options
	eq(left.map(func(option: GainAbilityOption) -> StringName: return option.ability.id), [&"slash"], "also in a design saved with the deleted one")


func test_rollable_weapons_follow_the_pool_rule() -> void:
	var base: GameConfig = _base.duplicate()
	base.rules = _base.rules.duplicate()
	base.rules.moves_limit_pools = false
	var design := Design.from_defaults(base)
	eq(design.rollable_weapons().size(), design.weapons.size() - design.player.weapons.size(), "every weapon not carried")

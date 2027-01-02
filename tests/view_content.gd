extends RefCounted
## A small game of its own for the view test, so changes in data/ do not
## break it. Written as files, since the game loads its content from folders.

const DIR := "res://local/_smoke_content"
const ROOM := """
P.....
......
......
#...d.
.....E
"""
const UP := Vector2i(0, 1)
const RIGHT := Vector2i(1, 0)
const STAY := Vector2i.ZERO
const HOP := Vector2i(1, 2)

var config := GameConfig.new()
var tonic := _item(&"tonic", "Tonic", ItemDef.Kind.CONSUMABLE, HealEffect.new())
var clock := _item(&"clock", "Clock", ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new())
var bell := _item(&"bell", "Bell", ItemDef.Kind.ACTIVE, AreaStunEffect.new())
var scroll := _item(&"scroll", "Scroll", ItemDef.Kind.CONSUMABLE, TeleportEffect.new())
var charm := _item(&"charm", "Charm", ItemDef.Kind.PASSIVE, MaxHealthEffect.new())


func _init() -> void:
	bell.cooldown = 3
	var step := _move(&"step", "Step", [UP, RIGHT, -UP, -RIGHT])
	var stay := _move(&"stay", "Stay", [STAY])
	var slant := _move(&"slant", "Slant", [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(-1, 1)])
	var hop := _move(&"hop", "Hop", [HOP])
	hop.jumps = true
	_save("moves", [step, stay, slant, hop])
	var walker := _class(&"walker", "Walker", [step])
	_save("classes", [walker, _class(&"monk", "Monk", [step, stay]), _class(&"dancer", "Dancer", [step, slant])])
	var poke := _ability(&"poke", "Poke", [UP])
	var sweep := _ability(&"sweep", "Sweep", [UP, UP])
	var prayer := _ability(&"prayer", "Prayer", [STAY])
	_save("abilities", [poke, sweep, prayer])
	var stick := _weapon(&"stick", "Stick", &"common", [poke])
	_save("weapons", [stick, _weapon(&"club", "Club", &"common", [sweep]),
			_weapon(&"wand", "Wand", &"rare", [prayer]), _weapon(&"crown", "Crown", &"legendary", [poke, sweep])])
	_save("rarities", [_rarity(&"common", "Common", 3.0), _rarity(&"rare", "Rare", 1.0), _rarity(&"legendary", "Legendary", 0.0)])
	_save("items", [tonic, clock, bell, scroll, charm])
	_save("tiles", [_tile(&"floor", "Floor", "."), _wall(), _exit(), _thorns()])
	_save("enemies", [_enemy(&"dummy", "Dummy", "d", 4), _brute()])
	_write_room()

	config.player = PlayerConfig.new()
	config.player.max_health = 5
	config.player.classes = [walker] as Array[ClassDef]
	config.player.weapons = [stick] as Array[WeaponDef]
	config.player.max_weapons = 1
	config.player.max_classes = 2
	config.rules = _rules()
	config.rewards = RewardTable.new()
	config.rewards.item_count = 1
	config.rewards.weapon_count = 1
	config.room_file = DIR.path_join("room.txt")
	config.random_seed = 1
	for folder: String in ["abilities", "moves", "weapons", "rarities", "classes", "tiles", "enemies", "items"]:
		config.set(folder + "_dir", DIR.path_join(folder))


static func remove() -> void:
	for folder in DirAccess.get_directories_at(DIR):
		_remove_folder(DIR.path_join(folder))
	_remove_folder(DIR)


static func _remove_folder(path: String) -> void:
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _save(folder: String, resources: Array) -> void:
	var path := DIR.path_join(folder)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	for i in resources.size():
		var resource: Resource = resources[i]
		resource.take_over_path(path.path_join("%d.tres" % i))
		ResourceSaver.save(resource)


func _write_room() -> void:
	var file := FileAccess.open(DIR.path_join("room.txt"), FileAccess.WRITE)
	file.store_string(ROOM)
	file.close()


func _rules() -> GameRules:
	var rules: GameRules = load("res://data/rules.tres").duplicate()
	rules.boxed_in = GameRules.BoxedIn.PASS_TURN
	rules.player_moves_per_turn = 2
	rules.rooms_per_run = 2
	rules.win_on_all_enemies_dead = false
	rules.win_on_exit = true
	rules.fog_enabled = true
	rules.moves_limit_pools = true
	rules.active_item_slots = 1
	rules.consumable_slots = 3
	rules.item_use_costs_a_move = false
	rules.player_invulnerable = false
	return rules


func _named(resource: Resource, id: StringName, title: String) -> Resource:
	resource.set(&"id", id)
	resource.set(&"display_name", title)
	return resource


func _move(id: StringName, title: String, offsets: Array) -> MoveDef:
	var move: MoveDef = _named(MoveDef.new(), id, title)
	move.offsets.assign(offsets)
	return move


func _class(id: StringName, title: String, moves: Array) -> ClassDef:
	var made: ClassDef = _named(ClassDef.new(), id, title)
	made.moves.assign(moves)
	return made


func _ability(id: StringName, title: String, sequence: Array) -> AbilityDef:
	var ability: AbilityDef = _named(AbilityDef.new(), id, title)
	ability.sequence.assign(sequence)
	ability.area.assign([UP])
	ability.effects.assign([DamageEffect.new()])
	return ability


func _weapon(id: StringName, title: String, rarity: StringName, abilities: Array) -> WeaponDef:
	var weapon: WeaponDef = _named(WeaponDef.new(), id, title)
	weapon.rarity = rarity
	weapon.abilities.assign(abilities)
	return weapon


func _rarity(id: StringName, title: String, weight: float) -> Rarity:
	var rarity: Rarity = _named(Rarity.new(), id, title)
	rarity.roll_weight = weight
	return rarity


func _item(id: StringName, title: String, kind: ItemDef.Kind, effect: ItemEffect) -> ItemDef:
	var item: ItemDef = _named(ItemDef.new(), id, title)
	item.kind = kind
	item.effects.assign([effect])
	return item


func _tile(id: StringName, title: String, symbol: String) -> TileDef:
	var tile: TileDef = _named(TileDef.new(), id, title)
	tile.symbol = symbol
	return tile


func _wall() -> TileDef:
	var wall := _tile(&"wall", "Wall", "#")
	wall.blocks_movement = true
	wall.blocks_sight = true
	return wall


func _exit() -> TileDef:
	var exit := _tile(&"exit", "Exit", "E")
	exit.on_enter.assign([TileExitEffect.new()])
	return exit


func _thorns() -> TileDef:
	var thorns := _tile(&"thorns", "Thorns", "^")
	thorns.on_end_step.assign([TileDamageEffect.new()])
	return thorns


func _enemy(id: StringName, title: String, symbol: String, health: int) -> EnemyDef:
	var enemy: EnemyDef = _named(EnemyDef.new(), id, title)
	enemy.symbol = symbol
	enemy.max_health = health
	enemy.sight_range = 9.0
	return enemy


func _brute() -> EnemyDef:
	var brute := _enemy(&"brute", "Brute", "b", 2)
	brute.behavior = ChaseBehavior.new()
	return brute

class_name GameContent
extends RefCounted
## Everything rooms and rewards are made of: from the data folders, or a
## sandbox design's own (Design.make_content).

const UNKNOWN_RARITY_COLOR := Color(0.5, 0.5, 0.5)

var tiles: Array[TileDef] = []
var enemies: Array[EnemyDef] = []
var items: Array[ItemDef] = []
var weapons: Array[WeaponDef] = []
## Most common first.
var rarities: Array[Rarity] = []


static func from_folders(config: GameConfig) -> GameContent:
	var content := GameContent.new()
	content.tiles.assign(ContentLoader.load_dir(config.tiles_dir, TileDef))
	content.enemies.assign(ContentLoader.load_dir(config.enemies_dir, EnemyDef))
	content.items.assign(ContentLoader.load_dir(config.items_dir, ItemDef))
	content.weapons.assign(ContentLoader.load_dir(config.weapons_dir, WeaponDef))
	content.rarities.assign(ContentLoader.load_dir(config.rarities_dir, Rarity))
	return content


func rarity_by_id(id: StringName) -> Rarity:
	for rarity in rarities:
		if rarity != null and rarity.id == id:
			return rarity
	return null


func rarity_color(id: StringName) -> Color:
	var rarity := rarity_by_id(id)
	return rarity.color if rarity != null else UNKNOWN_RARITY_COLOR


func is_rarest(rarity: Rarity) -> bool:
	return not rarities.is_empty() and rarities[-1] == rarity

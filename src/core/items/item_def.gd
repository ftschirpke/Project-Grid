class_name ItemDef
extends Resource
## An item is data: a name, a kind, a rarity and a list of composable
## effects. New items are new .tres files in data/items. The player keeps
## items for the whole run (RunState.items).

enum Kind {
	PASSIVE, ## Works on its own (ItemEffect.on_gain, on_room_start).
	ACTIVE, ## Used by the player, then waits `cooldown` turns.
	CONSUMABLE, ## Used once by the player, then gone.
}

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
@export var kind: Kind = Kind.PASSIVE
## Id of a Rarity in data/rarities, as for weapons.
@export var rarity: StringName = &"common"
## Ids of the classes (data/classes) the item belongs to: it is only offered
## to players who have one of them. Empty: offered to everyone. Once owned,
## the item works whatever classes the player has.
@export var classes: Array[StringName] = []
## ACTIVE only: turns to wait after a use. Ready again at every room start.
@export_range(0, 99) var cooldown := 0
@export var color := Color(0.6, 0.6, 0.65)
@export var effects: Array[ItemEffect] = []


## The player uses it (an active item or a consumable).
func is_usable() -> bool:
	return kind != Kind.PASSIVE


## A player with `player_classes` can be offered this item.
func is_offered_to(player_classes: Array[ClassDef]) -> bool:
	return classes.is_empty() or player_classes.any(func(c: ClassDef) -> bool: return classes.has(c.id))


## Rarity and, for a class item, its classes: "Common, Fighter".
func tags() -> String:
	var parts: PackedStringArray = [String(rarity).capitalize()]
	for id in classes:
		parts.append(String(id).capitalize())
	return ", ".join(parts)


## The description, or the effects' own texts if there is none, after the
## kind of item.
func describe() -> String:
	var text := description
	if text == "":
		var parts: PackedStringArray = []
		for effect in effects:
			if effect != null and effect.describe() != "":
				parts.append(effect.describe())
		text = ", ".join(parts)
	match kind:
		Kind.ACTIVE:
			return "Active, every %d turns: %s" % [cooldown, text]
		Kind.CONSUMABLE:
			return "Single use: %s" % text
	return text

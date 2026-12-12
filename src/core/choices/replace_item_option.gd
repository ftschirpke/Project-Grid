class_name ReplaceItemOption
extends ChoiceOption
## Makes room for `item` by giving up `old`, or (with no `old`) leaves
## `item` behind. Offered when the item's slots are full.

@export var old: ItemDef
@export var item: ItemDef


static func make(old_item: ItemDef, new_item: ItemDef) -> ReplaceItemOption:
	var option := ReplaceItemOption.new()
	option.old = old_item
	option.item = new_item
	return option


func get_label(_state: GameState) -> String:
	if old == null:
		return "Leave %s behind" % item.display_name
	return "Give up %s" % old.display_name


func get_description(_state: GameState) -> String:
	if old == null:
		return "Keep the items you have."
	return "%s: %s" % [old.display_name, old.describe()]


func apply(state: GameState) -> void:
	if old != null:
		state.replace_item(old, item)

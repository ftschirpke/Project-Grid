class_name ItemEffect
extends Resource
## Base class for one effect of an item. A new effect kind is one new script
## extending this; every item can then list it. Passive effects work through
## the hooks below; active effects (cooldowns, consumables) come later.


## Once, when the player gains the item.
func on_gain(_state: GameState) -> void:
	pass


## At the start of every room while the player has the item, including the
## room it was gained in if it was gained before that room started.
func on_room_start(_state: GameState) -> void:
	pass


func describe() -> String:
	return ""

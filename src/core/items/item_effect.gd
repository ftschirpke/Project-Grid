class_name ItemEffect
extends Resource
## Base class for one effect of an item. A new effect kind is one new script
## extending this; every item can then list it. Passive items work through
## on_gain and on_room_start, active items and consumables through on_use.


## Once, when the player gains the item.
func on_gain(_state: GameState) -> void:
	pass


## At the start of every room while the player has the item, including the
## room it was gained in if it was gained before that room started.
func on_room_start(_state: GameState) -> void:
	pass


## Whether using the item makes sense right now (healing at full health
## does not). An item can be used only if all its effects allow it.
func can_use(_state: GameState) -> bool:
	return true


## When the player uses the item.
func on_use(_state: GameState) -> void:
	pass


func describe() -> String:
	return ""

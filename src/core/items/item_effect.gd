class_name ItemEffect
extends Resource
## Base class for one effect of an item. A new effect kind is one new script
## extending this; every item can then list it. Passive items work through
## the hooks below (GameState calls them for every item in the inventory),
## active items and consumables through on_use.
## Hooks that get `item` can report what they did with
## GameState.item_note(item, text), which shows in the log.


## Once, when the player gains the item.
func on_gain(_state: GameState) -> void:
	pass


## At the start of every room while the player has the item, including the
## room it was gained in if it was gained before that room started.
func on_room_start(_state: GameState) -> void:
	pass


## At the start of every turn, the first turn of a room included, before the
## player's first move. GameState.turn_moves can still be changed here.
func on_turn_start(_state: GameState, _item: ItemDef) -> void:
	pass


## At the end of every turn, after the enemies and projectiles have acted.
func on_turn_end(_state: GameState, _item: ItemDef) -> void:
	pass


## The player moved from `from` to `to` by one of their moves (standing
## still and teleporting do not count; a move into slow terrain counts once,
## when it arrives).
func on_player_moved(_state: GameState, _item: ItemDef, _from: Vector2i, _to: Vector2i) -> void:
	pass


## An enemy walked from `from` to `to`.
func on_enemy_moved(_state: GameState, _item: ItemDef, _enemy: Unit, _from: Vector2i, _to: Vector2i) -> void:
	pass


## An enemy died, whatever killed it. Called once per enemy.
func on_enemy_killed(_state: GameState, _item: ItemDef, _enemy: Unit) -> void:
	pass


## The player is about to damage an enemy, with an ability or an item.
## Change `hit` with add() and multiply().
func on_player_strikes(_state: GameState, _item: ItemDef, _hit: Hit) -> void:
	pass


## Something is about to hit the player: the moment to avoid the hit
## altogether (set `hit.cancelled`).
func on_player_attacked(_state: GameState, _item: ItemDef, _hit: Hit) -> void:
	pass


## A hit the player did not avoid, before the shield takes its part. Set
## `hit.limit` or `hit.cancelled` to soften it.
func on_player_hurt(_state: GameState, _item: ItemDef, _hit: Hit) -> void:
	pass


## Rarity tiers the rolls of the next reward offer go up (Four Leaf Clover).
func reward_tier_boost(_state: GameState, _item: ItemDef) -> int:
	return 0


## A reward offer was rolled while the player had the item.
func on_reward_offered(_state: GameState, _item: ItemDef) -> void:
	pass


## Whether using the item makes sense right now (healing at full health
## does not). An item can be used only if all its effects allow it.
func can_use(_state: GameState) -> bool:
	return true


## When the player uses the item.
func on_use(_state: GameState) -> void:
	pass


## A short state shown after the item's name in the status column, such as
## "23/40", or "" for none.
func status_text(_state: GameState, _item: ItemDef) -> String:
	return ""


func describe() -> String:
	return ""

class_name Hit
extends RefCounted
## One blow about to land: who strikes whom and for how much. Items look at
## it and change it on its way (see GameState.deal and the hooks
## on_player_strikes, on_player_attacked and on_player_hurt of ItemEffect).

var target: Unit
## Who strikes; null for terrain.
var source: Unit
## The damage before any item: what the attack itself says.
var base := 0
## Close combat damage: from an ability ticked as melee, or from an item
## that says its damage counts as melee.
var melee := false
## A projectile hitting, as opposed to the shooter itself.
var projectile := false
## All multiplications come before all additions.
var multiplier := 1
var bonus := 0
## The most damage the hit may do; -1 for no limit.
var limit := -1
## Set to call the hit off altogether.
var cancelled := false
## What changed the damage, for the log ("Spinach +1").
var notes: PackedStringArray = []


func _init(hit_target: Unit, amount: int, hit_source: Unit = null) -> void:
	target = hit_target
	base = amount
	source = hit_source


func add(amount: int, item: ItemDef) -> void:
	bonus += amount
	notes.append("%s +%d" % [item.display_name, amount])


func multiply(factor: int, item: ItemDef) -> void:
	multiplier *= factor
	notes.append("%s x%d" % [item.display_name, factor])


func total() -> int:
	var amount := base * multiplier + bonus
	return amount if limit < 0 else mini(amount, limit)

class_name RunState
extends RefCounted
## One run: a series of rooms played one after the other. Holds what belongs
## to the run rather than to a room. What the player carries from room to
## room (health, abilities, moves) stays on the room's GameState and is
## handed over by GameState.carry_over_from().

## The room being played, counted from 1.
var room_number := 1
## Rooms to clear to complete the run; 0 means the run never ends.
var rooms_per_run := 0
## The player's inventory, in the order the items were gained.
var items: Array[ItemDef] = []
## Counts items keep over the whole run, by item id (Walking Stick steps).
var counters: Dictionary = {}


func _init(length := 0) -> void:
	rooms_per_run = maxi(0, length)


## Owned items of one kind, in inventory order.
func items_of(kind: ItemDef.Kind) -> Array[ItemDef]:
	var out: Array[ItemDef] = []
	for item in items:
		if item.kind == kind:
			out.append(item)
	return out


func counter(id: StringName) -> int:
	return int(counters.get(id, 0))


## True for the last room of a run of fixed length.
func is_last_room() -> bool:
	return rooms_per_run > 0 and room_number >= rooms_per_run

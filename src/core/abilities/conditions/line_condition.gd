class_name LineCondition
extends AbilityCondition
## Looks along a straight line from the tile where the pattern ends, from
## `from_distance` to `to_distance` tiles away, and either needs an enemy
## there or needs the stretch to be free of enemies. The line stops at the
## first wall. Only enemies the player can see count.

enum Mode { ENEMY_REQUIRED, NO_ENEMY }

## Direction of the line, written like an area offset (x right, y UP); it
## turns and mirrors with the pattern. (0, 1) is "in front".
@export var direction := Vector2i(0, 1)
@export var mode: Mode = Mode.ENEMY_REQUIRED
@export_range(1, 40) var from_distance := 1
@export_range(1, 40) var to_distance := 1


func kind() -> StringName:
	return &"no_enemy_ahead" if mode == Mode.NO_ENEMY else &"enemy_ahead"


func is_met(state: GameState, check: ConditionCheck) -> bool:
	var anchor := check.anchor
	var step := Grid.orient(direction, check.rotation, check.mirrored)
	for distance in range(1, to_distance + 1):
		var pos := anchor + step * distance
		if not state.in_bounds(pos) or state.tile_at(pos).blocks_movement:
			break
		if distance < from_distance:
			continue
		var enemy := state.enemy_at(pos)
		if enemy != null and state.is_visible(pos):
			return mode == Mode.ENEMY_REQUIRED
	return mode == Mode.NO_ENEMY


func describe() -> String:
	var span := "%d" % from_distance if from_distance == to_distance else "%d-%d" % [from_distance, to_distance]
	if mode == Mode.NO_ENEMY:
		return "no enemy %s ahead" % span
	return "enemy %s ahead" % span

class_name EchoAttack
extends BossAttack
## Throws the player's abilities back: every ability the player fired since
## the boss last looked is marked again around the boss, mirrored left to
## right, and hits on its next action. Not counted down by `interval`.

## unit.memory key: step up to which fired abilities were echoed.
const SEEN_UNTIL := "echoed_until"


func _init() -> void:
	damage = 1


func is_timed() -> bool:
	return false


func is_due(unit: Unit, state: GameState) -> bool:
	var seen := int(unit.memory.get(SEEN_UNTIL, -1))
	return state.fired_log.any(func(entry: Dictionary) -> bool: return entry.step > seen)


func tiles(unit: Unit, state: GameState) -> Array[Vector2i]:
	var seen := int(unit.memory.get(SEEN_UNTIL, -1))
	unit.memory[SEEN_UNTIL] = state.step_count
	var out: Array[Vector2i] = []
	for entry: Dictionary in state.fired_log:
		if entry.step <= seen:
			continue
		for tile: Vector2i in entry.tiles:
			var pos: Vector2i = unit.pos + MirrorBehavior.mirrored(tile - entry.anchor)
			if pos != unit.pos and state.in_bounds(pos) and not state.tile_at(pos).blocks_movement and not out.has(pos):
				out.append(pos)
	return out


func hidden_fields() -> Array[StringName]:
	return [&"interval"]

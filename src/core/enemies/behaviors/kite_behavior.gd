class_name KiteBehavior
extends TurretBehavior

const ANY_DISTANCE := 0

@export_range(1, 99) var keep_distance := 3
@export var avoid_hazards := true


func _reposition(unit: Unit, state: GameState, lined_up: bool) -> Vector2i:
	var from_player := Pathing.distance_map(state, state.player.pos, false)
	var too_close := Pathing.steps(from_player, unit.pos) < keep_distance
	if too_close:
		var retreat := _retreat_step(unit, state, from_player)
		if retreat != unit.pos:
			return retreat
	if lined_up:
		return unit.pos
	return _line_up_step(unit, state, from_player, ANY_DISTANCE if too_close else keep_distance)


func _retreat_step(unit: Unit, state: GameState, from_player: Dictionary) -> Vector2i:
	var retreat := unit.pos
	for v in Grid.VECTORS:
		var next := unit.pos + v
		if not from_player.has(next) or from_player[next] <= from_player[unit.pos]:
			continue
		if not may_step(next, unit, state, avoid_hazards):
			continue
		if _firing_direction(next, state.player.pos, state) >= 0:
			return next
		if retreat == unit.pos:
			retreat = next
	return retreat


func _line_up_step(unit: Unit, state: GameState, from_player: Dictionary, closest_allowed: int) -> Vector2i:
	var first_steps := {unit.pos: unit.pos}
	var queue: Array[Vector2i] = [unit.pos]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur != unit.pos and _firing_direction(cur, state.player.pos, state) >= 0:
			return first_steps[cur]
		for v in Grid.VECTORS:
			var next := cur + v
			if first_steps.has(next) or Pathing.steps(from_player, next) < closest_allowed:
				continue
			if not may_step(next, unit, state, avoid_hazards):
				continue
			first_steps[next] = next if cur == unit.pos else first_steps[cur]
			queue.append(next)
	return unit.pos

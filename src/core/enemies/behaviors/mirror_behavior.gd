class_name MirrorBehavior
extends EnemyBehavior
## Walks the player's moves of this turn mirrored left to right: a step to
## the right is a step to the left, up stays up. It does not care where it
## ends up, so it walks into hazards the player steers it into.


func decide(unit: Unit, state: GameState) -> UnitAction:
	var targets: Array[Vector2i] = []
	var pos := unit.pos
	for i in range(state.turn_start_index, state.history.size()):
		var step: Vector2i = state.history[i]
		if step == Vector2i.ZERO:
			continue
		pos += mirrored(step)
		targets.append(pos)
	return UnitActions.MovePath.new(targets) if not targets.is_empty() else null


func search(unit: Unit, state: GameState) -> UnitAction:
	return decide(unit, state)


static func mirrored(offset: Vector2i) -> Vector2i:
	return Vector2i(-offset.x, offset.y)

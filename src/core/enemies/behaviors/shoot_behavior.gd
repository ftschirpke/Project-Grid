class_name ShootBehavior
extends TurretBehavior
## Ranged: fires like a turret when the player is lined up, otherwise moves to
## line up. Out of sight it walks to where it last saw them.

@export var avoid_hazards := true


func search(unit: Unit, state: GameState) -> UnitAction:
	return walk_toward(unit, state, unit.last_seen, avoid_hazards)


func _reposition(unit: Unit, state: GameState, lined_up: bool) -> Vector2i:
	return unit.pos if lined_up else _line_up_step(unit, state)


func _line_up_step(unit: Unit, state: GameState) -> Vector2i:
	var delta := state.player.pos - unit.pos
	if delta.x != 0 and delta.y != 0:
		# Close the smaller offset first: the quickest way into a firing line.
		var along_x := unit.pos + Vector2i(signi(delta.x), 0)
		var along_y := unit.pos + Vector2i(0, signi(delta.y))
		var first := along_x if absi(delta.x) <= absi(delta.y) else along_y
		var second := along_y if first == along_x else along_x
		for option: Vector2i in [first, second]:
			if state.can_enemy_enter(option, unit) and not avoids(option, state, avoid_hazards):
				return option
	# Lined up but blocked or out of range, or both sidesteps are blocked.
	return Pathing.next_step(state, unit, state.player.pos, avoid_hazards)

class_name PillarCrackAttack
extends BossAttack
## Right after each gaze (see GazeAttack), usually from phase 2 on: the boss
## shoots at the `count` breaking tiles (pillars) nearest to the player, and
## each takes a hit. The player's cover shrinks and they have to move on.
## Not telegraphed.

@export_range(1, 9) var count := 3


func _init() -> void:
	below_health_percent = 50
	damage = 0


func is_timed() -> bool:
	return false


func is_telegraphed() -> bool:
	return false


func is_due(unit: Unit, _state: GameState) -> bool:
	return unit.memory.get(GazeAttack.GAZED_AT, false)


func act(unit: Unit, state: GameState) -> UnitAction:
	unit.memory.erase(GazeAttack.GAZED_AT)
	var pillars: Array[Vector2i] = []
	for y in state.height:
		for x in state.width:
			var pos := Vector2i(x, y)
			if state.tile_at(pos).breaks_after_hits > 0:
				pillars.append(pos)
	var target := state.player.pos
	pillars.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Grid.manhattan(a, target) < Grid.manhattan(b, target))
	pillars.resize(mini(count, pillars.size()))
	return UnitActions.CrackTiles.new(pillars) if not pillars.is_empty() else null


func hidden_fields() -> Array[StringName]:
	return [&"interval", &"damage"]

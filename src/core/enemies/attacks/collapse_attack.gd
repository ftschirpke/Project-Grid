class_name CollapseAttack
extends BossAttack
## Once (usually in phase 2, see below_health_percent): every tile of type
## `from_tile` turns into `to_tile` (bridges fall into the abyss), except
## where someone stands. With `throw_player_down` the boss first throws the
## player into the middle of the largest area it cannot walk to (the arena
## below its platform), for `damage` (none by default), and makes its leap (LeapAttack) follow
## at once. Not telegraphed.

const DONE := "collapsed"

@export var from_tile := &"bridge"
@export var to_tile := &"abyss"
@export var throw_player_down := true


func _init() -> void:
	below_health_percent = 50
	damage = 0


func is_timed() -> bool:
	return false


func is_telegraphed() -> bool:
	return false


func is_due(unit: Unit, _state: GameState) -> bool:
	return not unit.memory.has(DONE)


func act(unit: Unit, state: GameState) -> UnitAction:
	unit.memory[DONE] = true
	var landing := landing_for(unit, state) if throw_player_down else GameState.NO_TILE
	if landing != GameState.NO_TILE:
		unit.memory[LeapAttack.FOLLOW] = true
	return UnitActions.ChangeTiles.new(from_tile, to_tile, landing, damage_for(unit))


## The free tile nearest to the middle of the largest walkable area the boss
## cannot reach once the bridges are gone; NO_TILE if there is none.
func landing_for(unit: Unit, state: GameState) -> Vector2i:
	var seen := {}
	var best: Array[Vector2i] = []
	for y in state.height:
		for x in state.width:
			var start := Vector2i(x, y)
			if seen.has(start) or not _walkable(start, state):
				continue
			var area: Array[Vector2i] = []
			var queue: Array[Vector2i] = [start]
			seen[start] = true
			while not queue.is_empty():
				var pos: Vector2i = queue.pop_back()
				area.append(pos)
				for next: Vector2i in [pos + Vector2i.RIGHT, pos + Vector2i.LEFT, pos + Vector2i.UP, pos + Vector2i.DOWN]:
					if not seen.has(next) and _walkable(next, state):
						seen[next] = true
						queue.append(next)
			if not area.has(unit.pos) and area.size() > best.size():
				best = area
	if best.is_empty():
		return GameState.NO_TILE
	var middle := Vector2.ZERO
	for pos in best:
		middle += Vector2(pos)
	middle /= best.size()
	var landing := GameState.NO_TILE
	var nearest := INF
	for pos in best:
		var d := Vector2(pos).distance_squared_to(middle)
		if d < nearest and state.unit_at(pos) == null and not state.tile_at(pos).enemies_avoid:
			nearest = d
			landing = pos
	return landing


func _walkable(pos: Vector2i, state: GameState) -> bool:
	if not state.in_bounds(pos):
		return false
	var tile := state.tile_at(pos)
	return tile.id != from_tile and not tile.blocks_movement


func hidden_fields() -> Array[StringName]:
	return [&"interval"]

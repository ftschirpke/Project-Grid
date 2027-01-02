class_name LineAttack
extends BossAttack
## A beam along the row or column the player stands in: the countdown runs
## while the player is in line within `reach` tiles with nothing blocking in
## between. It marks every tile from the boss in that direction, up to
## `reach` tiles or the first tile that blocks, so the player dodges by
## leaving the line.

@export_range(1, 99) var reach := 6
## The player must be at least this many tiles away; closer, the boss uses
## its other attacks.
@export_range(1, 99) var min_reach := 1


func in_reach(unit: Unit, state: GameState) -> bool:
	var dir := direction(unit.pos, state.player.pos)
	if dir == Vector2i.ZERO:
		return false
	var distance := absi(state.player.pos.x - unit.pos.x) + absi(state.player.pos.y - unit.pos.y)
	return distance >= min_reach and _beam(unit.pos, dir, state).has(state.player.pos)


func tiles(unit: Unit, state: GameState) -> Array[Vector2i]:
	var dir := direction(unit.pos, state.player.pos)
	return _beam(unit.pos, dir, state) if dir != Vector2i.ZERO else [] as Array[Vector2i]


## The tiles from `from` in `dir`, up to `reach` or the first blocking tile.
## A blocking tile that breaks under hits (a pillar) is included: the beam
## cracks it.
func _beam(from: Vector2i, dir: Vector2i, state: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var pos := from
	for i in reach:
		pos += dir
		if not state.in_bounds(pos):
			break
		if state.tile_at(pos).blocks_movement:
			if state.tile_at(pos).breaks_after_hits > 0:
				out.append(pos)
			break
		out.append(pos)
	return out


## One of the four directions if `to` shares a row or column with `from`.
static func direction(from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to or (from.x != to.x and from.y != to.y):
		return Vector2i.ZERO
	return Vector2i(signi(to.x - from.x), signi(to.y - from.y))

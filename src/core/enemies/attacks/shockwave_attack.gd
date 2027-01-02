class_name ShockwaveAttack
extends BossAttack
## A wave rolling out from the boss towards the player: `length` tiles along
## the axis the player is farther off on, `width` tiles wide (walls stop a
## lane). On the boss's next action everyone in it takes `damage` and is
## pushed `push` tiles in that direction; a slam into a wall or pillar costs
## `impact` more. The telegraph shows where the player would land.

@export_range(1, 9) var length := 3
## Lanes side by side; odd numbers keep the wave centred on the boss.
@export_range(1, 7) var width := 3
@export_range(0, 9) var push := 3
@export_range(0, 9) var impact := 2


func _init() -> void:
	interval = 2
	damage = 1


func in_reach(unit: Unit, state: GameState) -> bool:
	return tiles(unit, state).has(state.player.pos)


func tiles(unit: Unit, state: GameState) -> Array[Vector2i]:
	var dir := axis_toward(unit.pos, state.player.pos)
	var out: Array[Vector2i] = []
	if dir == Vector2i.ZERO:
		return out
	var side := Vector2i(dir.y, dir.x)
	for lane in range(-(width / 2), width / 2 + 1):
		for i in range(1, length + 1):
			var pos := unit.pos + dir * i + side * lane
			if not state.in_bounds(pos) or state.tile_at(pos).blocks_movement:
				break
			out.append(pos)
	return out


func push_tiles() -> int:
	return push


func push_direction_for(unit: Unit, state: GameState) -> Vector2i:
	return axis_toward(unit.pos, state.player.pos)


func impact_damage() -> int:
	return impact


## Right, left, down or up: along the axis `to` is farther off on.
static func axis_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var d := to - from
	if d == Vector2i.ZERO:
		return d
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))

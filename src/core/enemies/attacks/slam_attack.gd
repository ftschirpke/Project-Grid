class_name SlamAttack
extends BossAttack
## Marks the square around the boss: radius 1 is the 3x3, 2 the 5x5. The
## countdown only runs while the player is within `reach` walking steps.

@export_range(1, 9) var radius := 1
@export_range(1, 99) var reach := 3
## Tiles everyone hit is pushed away from the boss, and the damage of a slam
## into a wall or pillar (a blink that throws the player off).
@export_range(0, 9) var push := 0
@export_range(0, 9) var impact := 0


func in_reach(unit: Unit, state: GameState) -> bool:
	var from_player := Pathing.distance_map(state, state.player.pos, false)
	return Pathing.steps(from_player, unit.pos) <= reach


func tiles(unit: Unit, state: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var pos := unit.pos + Vector2i(dx, dy)
			if state.in_bounds(pos) and not state.tile_at(pos).blocks_movement:
				out.append(pos)
	return out


func push_tiles() -> int:
	return push


func impact_damage() -> int:
	return impact

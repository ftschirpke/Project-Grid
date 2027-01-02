class_name SummonAttack
extends BossAttack
## Calls `count` enemies of type `minion` onto free tiles between
## `min_distance` and `max_distance` walking steps from the player, spread
## out so they come from different sides. Happens once, the first time the
## boss acts on the player (a pack leader's howl). Not telegraphed.

## unit.memory key: the boss has summoned.
const DONE := "summoned"

@export var minion: EnemyDef
@export_range(1, 9) var count := 3
@export_range(1, 20) var min_distance := 3
@export_range(1, 30) var max_distance := 7


func is_timed() -> bool:
	return false


func is_telegraphed() -> bool:
	return false


func is_due(unit: Unit, _state: GameState) -> bool:
	return minion != null and not unit.memory.has(DONE)


func act(unit: Unit, state: GameState) -> UnitAction:
	unit.memory[DONE] = true
	var spots := spots_for(state)
	return UnitActions.Summon.new(minion, spots) if not spots.is_empty() else null


## Up to `count` free tiles in the distance band around the player, each as
## far from the others as possible.
func spots_for(state: GameState) -> Array[Vector2i]:
	var from_player := Pathing.distance_map(state, state.player.pos, false)
	var candidates: Array[Vector2i] = []
	for pos: Vector2i in from_player:
		var steps := Pathing.steps(from_player, pos)
		if steps < min_distance or steps > max_distance:
			continue
		var tile := state.tile_at(pos)
		if tile.blocks_movement or tile.enemies_avoid or state.unit_at(pos) != null:
			continue
		candidates.append(pos)
	candidates.sort()
	var chosen: Array[Vector2i] = []
	if candidates.is_empty():
		return chosen
	chosen.append(candidates[state.rng.randi_range(0, candidates.size() - 1)])
	while chosen.size() < count and chosen.size() < candidates.size():
		var best := candidates[0]
		var best_gap := -1
		for pos in candidates:
			if chosen.has(pos):
				continue
			var gap := 1 << 30
			for taken in chosen:
				gap = mini(gap, Grid.manhattan(pos, taken))
			if gap > best_gap:
				best_gap = gap
				best = pos
		chosen.append(best)
	return chosen


func hidden_fields() -> Array[StringName]:
	return [&"interval", &"damage"]

class_name GuardBehavior
extends EnemyBehavior

@export var damage := 1
@export_range(1, 99) var strike_reach := 2
@export_range(0, 99) var engage_distance := 3
@export_range(1, 99) var hold_distance := 2
@export_range(1, 99) var leash := 4
@export var avoid_hazards := true


func decide(unit: Unit, state: GameState) -> UnitAction:
	var player_pos := state.player.pos
	var from_player := Pathing.distance_map(state, player_pos, false)
	var distance := Pathing.steps(from_player, unit.pos)
	if distance <= strike_reach:
		var tiles: Array[Vector2i] = [player_pos]
		return UnitActions.Attack.new(tiles, damage)
	var blocking := _blocking_tile(unit, state, player_pos)
	if blocking == GameState.NO_TILE:
		return walk_toward(unit, state, player_pos, avoid_hazards)
	if distance <= engage_distance:
		var next := Pathing.next_step(state, unit, player_pos, avoid_hazards)
		if Pathing.steps(from_player, next) < distance and _within_leash(next, state):
			return UnitActions.Move.new(next)
	return walk_toward(unit, state, blocking, avoid_hazards)


func search(unit: Unit, state: GameState) -> UnitAction:
	var blocking := _blocking_tile(unit, state, unit.last_seen)
	var target := blocking if blocking != GameState.NO_TILE else unit.last_seen
	return walk_toward(unit, state, target, avoid_hazards)


func _within_leash(pos: Vector2i, state: GameState) -> bool:
	var exits := state.exit_tiles()
	return exits.is_empty() or Pathing.steps(Pathing.distances_from(state, exits, false), pos) <= leash


func _blocking_tile(unit: Unit, state: GameState, intruder: Vector2i) -> Vector2i:
	var to_exit := Pathing.distances_from(state, state.exit_tiles(), false)
	if not to_exit.has(intruder) or to_exit[intruder] <= hold_distance:
		return GameState.NO_TILE
	var tile := intruder
	while to_exit[tile] > hold_distance:
		var closer := tile
		for v in Grid.VECTORS:
			var next := tile + v
			if not to_exit.has(next) or to_exit[next] >= to_exit[tile]:
				continue
			if closer == tile or Grid.manhattan(next, unit.pos) < Grid.manhattan(closer, unit.pos):
				closer = next
		tile = closer
	return tile

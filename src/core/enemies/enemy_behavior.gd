class_name EnemyBehavior
extends Resource
## Base class for enemy behaviours. The step resolution only knows EnemyDef,
## which asks one behaviour for one action per step. All enemies decide from
## the same board state before any action is executed, so decide() and search()
## must not change the board. The resource is shared by all enemies of a type;
## keep per-enemy state in `unit.memory`. A behaviour that telegraphs must
## attack on its next decide(), which then also runs without sight.


func decide(_unit: Unit, _state: GameState) -> UnitAction:
	return null


func search(_unit: Unit, _state: GameState) -> UnitAction:
	return null


func firing_range() -> int:
	return 0


static func walk_toward(unit: Unit, state: GameState, target: Vector2i, avoid_hazards: bool) -> UnitAction:
	if target == GameState.NO_TILE:
		return null
	var next := Pathing.next_step(state, unit, target, avoid_hazards)
	var stops_beside_target := next == target and avoids(target, state, avoid_hazards)
	return null if next == unit.pos or stops_beside_target else UnitActions.Move.new(next)


static func avoids(pos: Vector2i, state: GameState, avoid_hazards: bool) -> bool:
	return avoid_hazards and state.rules.terrain_affects_enemies and state.tile_at(pos).enemies_avoid


static func may_step(pos: Vector2i, unit: Unit, state: GameState, avoid_hazards: bool) -> bool:
	return state.can_enemy_enter(pos, unit) and not avoids(pos, state, avoid_hazards)

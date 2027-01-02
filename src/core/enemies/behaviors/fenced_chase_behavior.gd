class_name FencedChaseBehavior
extends ChaseBehavior
## Chases like ChaseBehavior, but never steps onto tiles whose id is in
## `never_enters` (a boss that keeps to its platform instead of crossing the
## bridges). It still strikes a player next to it.

@export var never_enters: Array[StringName] = [&"bridge"]


func decide(unit: Unit, state: GameState) -> UnitAction:
	return _fenced(super.decide(unit, state), state)


func search(unit: Unit, state: GameState) -> UnitAction:
	return _fenced(super.search(unit, state), state)


func _fenced(action: UnitAction, state: GameState) -> UnitAction:
	var target := GameState.NO_TILE
	if action is UnitActions.Move:
		target = (action as UnitActions.Move).target
	elif action is UnitActions.MoveAndAttack:
		target = (action as UnitActions.MoveAndAttack).target
	if target != GameState.NO_TILE and never_enters.has(state.tile_at(target).id):
		return null
	return action

class_name CollapseAttack
extends BossAttack
## Once (usually in phase 2, see below_health_percent): every tile of type
## `from_tile` turns into `to_tile` (bridges fall into the abyss), except
## where someone stands. Not telegraphed.

const DONE := "collapsed"

@export var from_tile := &"bridge"
@export var to_tile := &"abyss"


func _init() -> void:
	below_health_percent = 50


func is_timed() -> bool:
	return false


func is_telegraphed() -> bool:
	return false


func is_due(unit: Unit, _state: GameState) -> bool:
	return not unit.memory.has(DONE)


func act(unit: Unit, _state: GameState) -> UnitAction:
	unit.memory[DONE] = true
	return UnitActions.ChangeTiles.new(from_tile, to_tile)


func hidden_fields() -> Array[StringName]:
	return [&"interval", &"damage"]

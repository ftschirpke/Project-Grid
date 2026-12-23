class_name AbilityCondition
extends Resource
## Base class for one extra requirement of an ability, checked on the move
## that completes its pattern. A new condition kind is one new script
## extending this; every ability can then list it.


## Short identifier, shown in the sandbox (e.g. &"enemy_ahead").
func kind() -> StringName:
	return &""


## See ConditionCheck for what `check` holds.
func is_met(_state: GameState, _check: ConditionCheck) -> bool:
	return true


## Id of the weapon whose ammo pool this condition looks at, or empty (see
## AbilityEffect.ammo_pool).
func ammo_pool() -> StringName:
	return &""


func describe() -> String:
	return ""

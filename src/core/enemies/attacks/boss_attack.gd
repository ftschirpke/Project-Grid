class_name BossAttack
extends Resource
## One telegraphed attack of a boss (see BossBehavior). Every `interval`
## actions in reach it marks its tiles; on the boss's next action they take
## `damage`. A new kind of attack is a subclass that answers in_reach() and
## tiles(); its exported numbers show up in the sandbox by themselves.

## Actions in reach between two telegraphs.
@export_range(1, 99) var interval := 4
@export_range(0, 99) var damage := 2


## True if the countdown to this attack should run now.
func in_reach(_unit: Unit, _state: GameState) -> bool:
	return false


## The tiles to mark. Empty: nothing to hit from here, try again next action.
func tiles(_unit: Unit, _state: GameState) -> Array[Vector2i]:
	return []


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


## False for attacks that decide themselves when they are due (is_due())
## instead of counting down `interval` while in reach.
func is_timed() -> bool:
	return true


func is_due(_unit: Unit, _state: GameState) -> bool:
	return false


## Damage when it lands; may depend on the boss (its health, for example).
func damage_for(_unit: Unit) -> int:
	return damage


## Tiles everyone hit is pushed away from the boss.
func push_tiles() -> int:
	return 0


## Exported properties the sandbox leaves out because this kind ignores them.
func hidden_fields() -> Array[StringName]:
	return []


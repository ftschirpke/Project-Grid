class_name BossAttack
extends Resource
## One attack of a boss (see BossBehavior). Every `interval` actions in
## reach it marks its tiles; on the boss's next action strike() carries it
## out (by default: everything hostile there takes `damage`). A new kind of
## attack is a subclass that answers in_reach() and tiles(), and strike() if
## it does more than hit; its exported numbers show up in the sandbox by
## themselves. Attacks that are not telegraphed act at once (act()).

## Actions in reach between two telegraphs.
@export_range(1, 99) var interval := 4
@export_range(0, 99) var damage := 2
## Only used while the boss is at or below this share of its health
## (percent); 100 is always, 50 makes it a phase 2 attack.
@export_range(1, 100) var below_health_percent := 100


## A strike of this attack opens the boss up (see BossBehavior.exposed_moves).
@export var opens_boss := true
## A strike of this attack unlocks the next attack that `needs_priming` (a
## blink that has to come before the big gaze).
@export var primes := false
## Only usable after an attack that `primes` struck, once per such strike.
@export var needs_priming := false
## Boss actions from marking the tiles to the strike: 1 strikes on the next
## action, 2 leaves a whole extra action to get away (a big attack).
@export_range(1, 5) var windup := 1


func usable(unit: Unit) -> bool:
	return unit.hp * 100 <= unit.max_hp * below_health_percent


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


## True if the attack must go on this action, whatever its countdown and
## reach (one attack setting up another).
func is_forced(_unit: Unit) -> bool:
	return false


## Actions until the next telegraph after one; may depend on the room.
func interval_for(_unit: Unit, _state: GameState) -> int:
	return interval


## False for attacks that act at once instead of marking tiles first.
func is_telegraphed() -> bool:
	return true


## The action of an attack that is not telegraphed; null: nothing to do.
func act(_unit: Unit, _state: GameState) -> UnitAction:
	return null


## The action on the boss's next action after the telegraph.
func strike(unit: Unit, _state: GameState) -> UnitAction:
	return UnitActions.Attack.new(unit.telegraph.duplicate(), damage_for(unit), push_tiles(), unit.telegraph_push_dir, impact_damage())


## Damage when it lands; may depend on the boss (its health, for example).
func damage_for(_unit: Unit) -> int:
	return damage


## Tiles everyone hit is pushed away from the boss.
func push_tiles() -> int:
	return 0


## Direction of the push; ZERO pushes away from the boss.
func push_direction_for(_unit: Unit, _state: GameState) -> Vector2i:
	return Vector2i.ZERO


## Damage of a push that slams into a wall or pillar.
func impact_damage() -> int:
	return 0


## Exported properties the sandbox leaves out because this kind ignores them.
func hidden_fields() -> Array[StringName]:
	return []


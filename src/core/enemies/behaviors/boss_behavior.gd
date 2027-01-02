class_name BossBehavior
extends EnemyBehavior
## Wraps another behaviour and adds telegraphed attacks (BossAttack): each
## counts down while the player is in its reach, then marks its tiles, and on
## the boss's next action everything hostile there takes its damage. Attacks
## are tried in list order; the first one due wins. Between attacks the boss
## does what `base` does.

## unit.memory key: index of the attack whose tiles are marked, or -1.
const ARMED := "armed_attack"
## Saved designs from before attacks were parts store the one slam on the
## behaviour itself: old property -> property of the SlamAttack.
const LEGACY_SLAM := {&"slam_interval": &"interval", &"slam_radius": &"radius", &"slam_damage": &"damage", &"slam_range": &"reach"}

## What the boss does between attacks (for example a GuardBehavior).
@export var base: EnemyBehavior
@export var attacks: Array[BossAttack] = []
## Swallows hits and pushes the player back; none if null.
@export var shield: BossShield


func decide(unit: Unit, state: GameState) -> UnitAction:
	var armed: int = unit.memory.get(ARMED, -1)
	if armed >= 0:
		unit.memory[ARMED] = -1
		var attack: BossAttack = attacks[armed] if armed < attacks.size() else null
		if attack == null:
			return UnitActions.Attack.new(unit.telegraph.duplicate(), unit.telegraph_damage)
		return UnitActions.Attack.new(unit.telegraph.duplicate(), attack.damage_for(unit), attack.push_tiles())

	for i in attacks.size():
		var attack := attacks[i]
		if attack == null:
			continue
		if not attack.is_timed():
			if attack.is_due(unit, state):
				var ring := attack.tiles(unit, state)
				if not ring.is_empty():
					unit.memory[ARMED] = i
					return UnitActions.Telegraph.new(ring, attack.damage_for(unit))
			continue
		if not attack.in_reach(unit, state):
			continue
		var key := timer_key(i)
		var timer: int = unit.memory.get(key, attack.interval) - 1
		if timer > 0:
			unit.memory[key] = timer
			continue
		var marked := attack.tiles(unit, state)
		if marked.is_empty():
			unit.memory[key] = 1
			continue
		unit.memory[key] = attack.interval
		unit.memory[ARMED] = i
		return UnitActions.Telegraph.new(marked, attack.damage_for(unit))

	return base.decide(unit, state) if base != null else null


func search(unit: Unit, state: GameState) -> UnitAction:
	return base.search(unit, state) if base != null else null


func firing_range() -> int:
	return base.firing_range() if base != null else 0


## unit.memory key of the countdown of attack `index`.
static func timer_key(index: int) -> String:
	return "attack_%d_timer" % index


func _set(property: StringName, value: Variant) -> bool:
	if not LEGACY_SLAM.has(property):
		return false
	if attacks.is_empty() or not attacks[0] is SlamAttack:
		attacks.insert(0, SlamAttack.new())
	attacks[0].set(LEGACY_SLAM[property], value)
	return true

class_name BossBehavior
extends EnemyBehavior
## Wraps another behaviour and adds telegraphed attacks (BossAttack): each
## counts down while the player is in its reach, then marks its tiles, and on
## the boss's next action everything hostile there takes its damage. Attacks
## are tried in list order; the first one due wins. Between attacks the boss
## does what `base` does.

## unit.memory key: index of the attack whose tiles are marked, or -1.
const ARMED := "armed_attack"
## unit.memory key: step of the boss's last strike (see exposed_moves).
const STRUCK_AT := "struck_at"
## unit.memory key: an attack that primes has struck (see BossAttack.primes).
const PRIMED := "primed"
## unit.memory key: the next action goes to `base` (see moves_after_strike).
const REPOSITION := "reposition"
## Saved designs from before attacks were parts store the one slam on the
## behaviour itself: old property -> property of the SlamAttack.
const LEGACY_SLAM := {&"slam_interval": &"interval", &"slam_radius": &"radius", &"slam_damage": &"damage", &"slam_range": &"reach"}

## What the boss does between attacks (for example a GuardBehavior).
@export var base: EnemyBehavior
@export var attacks: Array[BossAttack] = []
## Swallows hits and pushes the player back; none if null.
@export var shield: BossShield
## Above 0 the boss only takes damage for this many player moves after each
## of its strikes (it opens up to attack); every other hit glances off.
@export_range(0, 99) var exposed_moves := 0
## After each strike the boss spends its next action on `base` (moving into
## a new position) before it may mark the next attack. Without it a boss
## whose attacks are always due never moves.
@export var moves_after_strike := false
## Keeps attacking while the player is out of sight (an eye that watches the
## whole room); otherwise it only searches with `base`.
@export var attacks_unseen := false
## When the boss dies, every other enemy skips this many actions (a pack
## that loses its leader).
@export_range(0, 9) var followers_stunned_on_death := 0


## True while hits land on the boss (see exposed_moves).
func is_exposed(unit: Unit, state: GameState) -> bool:
	if exposed_moves <= 0:
		return true
	return unit.memory.has(STRUCK_AT) and state.step_count - int(unit.memory[STRUCK_AT]) <= exposed_moves


func decide(unit: Unit, state: GameState) -> UnitAction:
	var armed: int = unit.memory.get(ARMED, -1)
	if armed >= 0 and unit.telegraph_wait > 0:
		# Still winding up: the marked tiles stay, nothing else happens.
		unit.telegraph_wait -= 1
		return null
	if armed >= 0:
		unit.memory[ARMED] = -1
		var attack: BossAttack = attacks[armed] if armed < attacks.size() else null
		if attack == null or attack.opens_boss:
			unit.memory[STRUCK_AT] = state.step_count
		if attack != null and attack.primes:
			unit.memory[PRIMED] = true
		if moves_after_strike:
			unit.memory[REPOSITION] = true
		if attack == null:
			return UnitActions.Attack.new(unit.telegraph.duplicate(), unit.telegraph_damage)
		return attack.strike(unit, state)

	if unit.memory.get(REPOSITION, false):
		unit.memory.erase(REPOSITION)
		var step := base.decide(unit, state) if base != null else null
		if step != null:
			return step

	for i in attacks.size():
		var attack := attacks[i]
		if attack == null or not attack.usable(unit):
			continue
		if attack.needs_priming and not unit.memory.get(PRIMED, false):
			continue
		var key := timer_key(i)
		if attack.is_forced(unit):
			pass
		elif attack.is_timed():
			if not attack.in_reach(unit, state):
				continue
			var timer: int = unit.memory.get(key, attack.interval_for(unit, state)) - 1
			if timer > 0:
				unit.memory[key] = timer
				continue
		elif not attack.is_due(unit, state):
			continue
		if not attack.is_telegraphed():
			var action := attack.act(unit, state)
			if action != null:
				return action
			continue
		var marked := attack.tiles(unit, state)
		if marked.is_empty():
			unit.memory[key] = 1
			continue
		unit.memory[key] = attack.interval_for(unit, state)
		unit.memory[ARMED] = i
		if attack.needs_priming:
			unit.memory.erase(PRIMED)
		return UnitActions.Telegraph.new(marked, attack.damage_for(unit), attack.push_tiles(), attack.push_direction_for(unit, state), attack.impact_damage(), attack.windup - 1)

	return base.decide(unit, state) if base != null else null


func search(unit: Unit, state: GameState) -> UnitAction:
	if attacks_unseen:
		return decide(unit, state)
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

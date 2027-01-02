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
## unit.memory keys of the weak pillar (see weak_pillar): the marked tile,
## the boss is dazed, a hit has landed while dazed.
const MARKED := "marked_pillar"
const DAZED := "dazed"
const HIT_WHILE_DAZED := "hit_while_dazed"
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
## The boss keeps one breaking tile (a pillar) marked as its weak point.
## Hits glance off it, until the marked pillar is broken: then the boss is
## dazed, does nothing and takes damage until the player's next attack lands
## (every hit of that turn counts). Then its guard is back and it marks
## another standing pillar. Replaces `exposed_moves`.
@export var weak_pillar := false
## When the boss dies, every other enemy skips this many actions (a pack
## that loses its leader).
@export_range(0, 9) var followers_stunned_on_death := 0


## True while hits land on the boss (see exposed_moves).
func is_exposed(unit: Unit, state: GameState) -> bool:
	if weak_pillar:
		return is_dazed(unit)
	if exposed_moves <= 0:
		return true
	return unit.memory.has(STRUCK_AT) and state.step_count - int(unit.memory[STRUCK_AT]) <= exposed_moves


func is_dazed(unit: Unit) -> bool:
	return unit.memory.get(DAZED, false)


## The marked weak pillar, or NO_TILE.
func marked_pillar(unit: Unit) -> Vector2i:
	return unit.memory.get(MARKED, GameState.NO_TILE)


## Marks a standing breaking tile at random as the weak pillar, one the
## player can hide behind (it shelters at least one tile from the boss's
## sight, so a gaze can break it); none if there is no such pillar (then the
## boss stays dazed: nothing left to hide it).
func mark_pillar(unit: Unit, state: GameState) -> void:
	var sheltering := {}
	for y in state.height:
		for x in state.width:
			var pos := Vector2i(x, y)
			if pos == unit.pos or state.tile_at(pos).blocks_movement or state.has_line_of_sight(unit.pos, pos):
				continue
			var cover := GazeAttack.shelter(state, unit.pos, pos)
			if cover != GameState.NO_TILE:
				sheltering[cover] = true
	var standing: Array[Vector2i] = []
	for pos: Vector2i in sheltering:
		standing.append(pos)
	standing.sort()
	if standing.is_empty():
		unit.memory.erase(MARKED)
		unit.memory[DAZED] = true
		return
	unit.memory[MARKED] = standing[state.rng.randi_range(0, standing.size() - 1)]
	state.emit_event(&"pillar_marked", {"unit": unit, "pos": unit.memory[MARKED]})


func decide(unit: Unit, state: GameState) -> UnitAction:
	if weak_pillar:
		if is_dazed(unit):
			if not unit.memory.get(HIT_WHILE_DAZED, false):
				return null
			unit.memory.erase(DAZED)
			unit.memory.erase(HIT_WHILE_DAZED)
			state.emit_event(&"recovered", {"unit": unit})
			mark_pillar(unit, state)
		elif marked_pillar(unit) == GameState.NO_TILE:
			mark_pillar(unit, state)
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

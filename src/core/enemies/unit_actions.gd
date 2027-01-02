class_name UnitActions
extends RefCounted
## Stock actions that behaviours can return.


## Step onto an adjacent tile (takes several steps on slow terrain).

## Forgets the unit's marked attack once it is carried out.
static func clear_telegraph(unit: Unit) -> void:
	unit.telegraph = []
	unit.telegraph_damage = 0
	unit.telegraph_push = 0
	unit.telegraph_push_dir = Vector2i.ZERO
	unit.telegraph_impact = 0
	unit.telegraph_wait = 0

class Move extends UnitAction:
	var target: Vector2i

	func _init(target_tile: Vector2i) -> void:
		target = target_tile

	func execute(unit: Unit, state: GameState) -> void:
		state.try_move_enemy(unit, target)


## Step onto an adjacent tile, then strike the next tile in the same
## direction. The strike only happens if the step succeeded and something
## hostile stands there.
class MoveAndAttack extends UnitAction:
	var target: Vector2i
	var damage: int

	func _init(target_tile: Vector2i, amount: int) -> void:
		target = target_tile
		damage = amount

	func execute(unit: Unit, state: GameState) -> void:
		var step := target - unit.pos
		if not state.try_move_enemy(unit, target):
			return
		var ahead: Array[Vector2i] = [unit.pos + step]
		if state.targets_on(ahead, unit).is_empty():
			return
		Attack.new(ahead, damage).execute(unit, state)


## Damage everything hostile on the given tiles. Clears the unit's telegraph.
class Attack extends UnitAction:
	var tiles: Array[Vector2i]
	var damage: int
	## Tiles everyone hit is pushed afterwards: in `push_dir`, or away from
	## the attacker when that is ZERO. A slam into a wall costs `impact`.
	var push: int
	var push_dir: Vector2i
	var impact: int

	func _init(target_tiles: Array[Vector2i], amount: int, push_tiles := 0, direction := Vector2i.ZERO, impact_damage := 0) -> void:
		tiles = target_tiles
		damage = amount
		push = push_tiles
		push_dir = direction
		impact = impact_damage

	func execute(unit: Unit, state: GameState) -> void:
		UnitActions.clear_telegraph(unit)
		state.emit_event(&"attack", {"unit": unit, "tiles": tiles})
		var targets := state.targets_on(tiles, unit)
		for target in targets:
			state.damage_unit(target, damage, unit)
		if push > 0:
			for target in targets:
				if push_dir != Vector2i.ZERO:
					state.push_along(target, push_dir, push, impact)
				else:
					state.push_away(target, unit.pos, push, impact)
		for pos in tiles:
			state.hit_tile(pos)


## Launch a projectile from the unit's tile.
class Shoot extends UnitAction:
	var dir: int
	var speed: int
	var damage: int

	func _init(direction: int, tiles_per_step: int, amount: int) -> void:
		dir = direction
		speed = tiles_per_step
		damage = amount

	func execute(unit: Unit, state: GameState) -> void:
		state.spawn_projectile(unit.pos, dir, speed, damage, unit)


## Mark tiles as a visible warning for an attack on a later step, and how
## much damage it will deal there.
class Telegraph extends UnitAction:
	var tiles: Array[Vector2i]
	var damage: int
	var push: int
	var push_dir: Vector2i
	var impact: int

	var wait: int

	func _init(marked_tiles: Array[Vector2i], amount := 0, push_tiles := 0, direction := Vector2i.ZERO, impact_damage := 0, wait_actions := 0) -> void:
		tiles = marked_tiles
		damage = amount
		push = push_tiles
		push_dir = direction
		impact = impact_damage
		wait = wait_actions

	func execute(unit: Unit, _state: GameState) -> void:
		unit.telegraph = tiles
		unit.telegraph_damage = damage
		unit.telegraph_push = push
		unit.telegraph_push_dir = push_dir
		unit.telegraph_impact = impact
		unit.telegraph_wait = wait


## Run along marked tiles (a charge): hit whoever stands on the next one and
## stop there; stop at anything blocking. Ending against a wall or the room
## edge stuns the runner, who then takes more damage (see
## GameState.STUNNED_DAMAGE_FACTOR).
class Charge extends UnitAction:
	var path: Array[Vector2i]
	var damage: int
	var stun: int
	var damage_factor: int

	func _init(marked: Array[Vector2i], amount: int, stun_on_crash: int, stunned_damage_factor: int) -> void:
		path = marked
		damage = amount
		stun = stun_on_crash
		damage_factor = stunned_damage_factor

	func execute(unit: Unit, state: GameState) -> void:
		UnitActions.clear_telegraph(unit)
		if path.is_empty():
			return
		state.emit_event(&"attack", {"unit": unit, "tiles": path})
		var dir := path[0] - unit.pos
		for pos in path:
			var other := state.unit_at(pos)
			if other != null:
				if other.is_player != unit.is_player:
					state.damage_unit(other, damage, unit)
				return
			if not state.can_enemy_enter(pos, unit):
				break
			unit.pos = pos
			state.run_tile_effects(state.tile_at(pos).on_enter, unit, pos)
		var ahead := unit.pos + dir
		if stun > 0 and (not state.in_bounds(ahead) or state.tile_at(ahead).blocks_movement):
			state.stun_unit(unit, stun)
			unit.memory[GameState.STUNNED_DAMAGE_FACTOR] = damage_factor
			state.emit_event(&"crashed", {"unit": unit, "pos": unit.pos})


## Walk several tiles in one action, one after the other, as far as they
## are free.
class MovePath extends UnitAction:
	var targets: Array[Vector2i]

	func _init(path: Array[Vector2i]) -> void:
		targets = path

	func execute(unit: Unit, state: GameState) -> void:
		for target in targets:
			if not state.try_move_enemy(unit, target):
				break


## Call new enemies onto the given tiles (as far as they are still free).
class Summon extends UnitAction:
	var def: EnemyDef
	var positions: Array[Vector2i]

	func _init(enemy: EnemyDef, tiles: Array[Vector2i]) -> void:
		def = enemy
		positions = tiles

	func execute(_unit: Unit, state: GameState) -> void:
		for pos in positions:
			state.spawn_enemy(def, pos)


## Throw a minion onto the marked tile: whoever stands there takes the
## damage, then the minion lands there or on the nearest free tile next to it.
class Throw extends UnitAction:
	var tiles: Array[Vector2i]
	var damage: int
	var minion: EnemyDef

	func _init(marked: Array[Vector2i], amount: int, thrown: EnemyDef) -> void:
		tiles = marked
		damage = amount
		minion = thrown

	func execute(unit: Unit, state: GameState) -> void:
		UnitActions.clear_telegraph(unit)
		if tiles.is_empty():
			return
		state.emit_event(&"attack", {"unit": unit, "tiles": tiles})
		for target in state.targets_on(tiles, unit):
			state.damage_unit(target, damage, unit)
		if minion == null:
			return
		var landing := tiles[0]
		for pos: Vector2i in [landing] + Grid.neighbors8(landing):
			if state.spawn_enemy(minion, pos) != null:
				return


## Jump onto the marked square: hit everyone on it, land in the middle or on
## another free marked tile, then rest.
class Leap extends UnitAction:
	var tiles: Array[Vector2i]
	var damage: int
	var rest: int

	func _init(marked: Array[Vector2i], amount: int, rest_actions: int) -> void:
		tiles = marked
		damage = amount
		rest = rest_actions

	func execute(unit: Unit, state: GameState) -> void:
		UnitActions.clear_telegraph(unit)
		if tiles.is_empty():
			return
		state.emit_event(&"attack", {"unit": unit, "tiles": tiles})
		for target in state.targets_on(tiles, unit):
			state.damage_unit(target, damage, unit)
		var middle := tiles[tiles.size() / 2]
		# The middle if free, else the free marked tile closest to it (next to
		# the player rather than diagonal, so it can strike right away).
		var spots := tiles.duplicate()
		spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Grid.manhattan(a, middle) < Grid.manhattan(b, middle))
		for pos: Vector2i in spots:
			if state.can_enemy_enter(pos, unit):
				unit.pos = pos
				break
		if rest > 0:
			state.stun_unit(unit, rest)


## Turn every tile of one type into another, except where someone stands.
## With a `throw_to` tile the player is first thrown there and takes
## `damage`.
class ChangeTiles extends UnitAction:
	var from_id: StringName
	var to_id: StringName
	var throw_to: Vector2i
	var damage: int

	func _init(from_tile: StringName, to_tile: StringName, throw_target := GameState.NO_TILE, amount := 0) -> void:
		from_id = from_tile
		to_id = to_tile
		throw_to = throw_target
		damage = amount

	func execute(unit: Unit, state: GameState) -> void:
		if throw_to != GameState.NO_TILE and state.unit_at(throw_to) == null:
			var from := state.player.pos
			state.player.pos = throw_to
			state.trail.append(throw_to)
			state.emit_event(&"attack", {"unit": unit, "tiles": [from] as Array[Vector2i]})
			state.emit_event(&"pushed", {"unit": state.player, "from": from, "to": throw_to})
			state.damage_unit(state.player, damage, unit)
		var into := state.tile_type(to_id)
		if into == null:
			return
		var changed: Array[Vector2i] = []
		for y in state.height:
			for x in state.width:
				var pos := Vector2i(x, y)
				if state.tile_at(pos).id == from_id and state.unit_at(pos) == null:
					state.set_tile(pos, into)
					changed.append(pos)
		if not changed.is_empty():
			state.emit_event(&"tiles_changed", {"tiles": changed, "to": to_id})


## A gaze over the marked tiles: everyone still there takes the damage. A
## player out of sight behind a breaking tile (a pillar) cracks it instead.
class Gaze extends UnitAction:
	var tiles: Array[Vector2i]
	var damage: int

	func _init(marked: Array[Vector2i], amount: int) -> void:
		tiles = marked
		damage = amount

	func execute(unit: Unit, state: GameState) -> void:
		UnitActions.clear_telegraph(unit)
		state.emit_event(&"gaze", {"unit": unit, "tiles": tiles})
		for target in state.targets_on(tiles, unit):
			state.damage_unit(target, damage, unit)
		var player := state.player
		if not tiles.has(player.pos):
			var cover := GazeAttack.shelter(state, unit.pos, player.pos)
			if cover != GameState.NO_TILE:
				state.hit_tile(cover)


## Short beams at the given tiles: each takes a hit (see GameState.hit_tile).
class CrackTiles extends UnitAction:
	var targets: Array[Vector2i]

	func _init(tiles: Array[Vector2i]) -> void:
		targets = tiles

	func execute(unit: Unit, state: GameState) -> void:
		state.emit_event(&"attack", {"unit": unit, "tiles": targets})
		for pos in targets:
			state.hit_tile(pos)

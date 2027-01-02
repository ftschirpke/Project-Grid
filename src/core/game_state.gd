class_name GameState
extends RefCounted
## The complete state of one room plus the queries and mutations the rules
## need. No dependency on rendering or input: the view only reads this object
## and listens to `event`.

## Everything worth showing or logging. Types used by the core:
## ability_fired {ability, tiles, rotation, mirrored} · damaged {unit, amount, pos, source}
## died {unit, pos} · attack {unit, tiles} · alerted {unit} · lost_track {unit}
## projectile_spawned {projectile} · projectile_hit {projectile, unit}
## choice_opened {choice} · choice_resolved {option} · weapon_equipped {weapon}
## item_gained {item} · item_used {item} · healed {unit, amount}
## shield_blocked {unit, amount, pos} · area_hit {tiles, color} · teleported {from, to}
## won {reason} · lost {reason} · exploring {} · step_finished {}
## pushed {unit, from, to} · fell {unit, pos} · spawned {unit, pos} · followers_scattered {unit}
## tile_cracked {pos} · tile_broke {pos} · crashed {unit, pos}
signal event(type: StringName, data: Dictionary)

## unit.memory key: damage factor while the unit is stunned (a crashed ram).
const STUNNED_DAMAGE_FACTOR := "stunned_damage_factor"

enum Status { PLAYING, WON, LOST }

const NO_TILE := Vector2i(-9999, -9999)

var rules: GameRules
## The run this room belongs to. Game replaces it with the run's own.
var run := RunState.new()
var width := 0
var height := 0
var tiles: Array[TileDef] = []
var tile_types: Dictionary = {} ## symbol -> TileDef

var player: Unit
var player_color := Color.BLUE
var vision_radius := 6.0
var enemies: Array[Unit] = []
var projectiles: Array[Projectile] = []

## Runtime copies of the abilities of the carried weapons; upgrades modify
## these.
var abilities: Array[AbilityDef] = []
var classes: Array[ClassDef] = []
var weapons: Array[WeaponDef] = []
var max_weapons := 1
## WeaponDef -> the entries of `abilities` it brought.
var weapon_abilities: Dictionary = {}
## The kinds of move the player can make.
var moves: Array[MoveDef] = []
## Successful player moves, each the grid offset (y down) the player moved
## by; (0, 0) for standing still. Never altered by anything else.
var history: Array[Vector2i] = []
## Player positions, one per history entry plus the start tile.
var trail: Array[Vector2i] = []
## ability id -> history index of the last move of its last trigger.
var last_trigger: Dictionary = {}

var status: Status = Status.PLAYING
var end_reason := ""
var exit_reached := false
var step_count := 0
## Health the player lost in this room (shield-blocked damage not counted).
var health_lost := 0
## The end of room rewards have been offered.
var rewards_offered := false
## Boss types the player has beaten in this room.
var defeated_bosses: Array[EnemyDef] = []
## Abilities the player fired: [{step, tiles, anchor}] (anchor: where the
## player stood). Bosses that echo the player read it.
var fired_log: Array[Dictionary] = []
## Tiles hit by attacks that break tiles: position -> hits so far.
var tile_hits: Dictionary = {}
## Pushes waiting for the end of the attack that caused them, so the rest of
## the attack still lands where it was aimed: [{unit, from, tiles}].
var pending_pushes: Array[Dictionary] = []
## The room was won and the player went back into it: no more win for an
## empty room, only entering the exit again (or Enter) ends it.
var exploring := false
## Active items cooling down: ItemDef -> turns left. Empty at room start.
var cooldowns: Dictionary = {}
## Set by an item that restarts the room; Game carries it out.
var restart_requested := false
## Completed turns, steps already taken in the current turn, and the history
## index of the current turn's first move.
var turn_count := 0
var turn_step := 0
var turn_start_index := 0

var visible_tiles: Dictionary = {} ## Vector2i -> true, current vision
var seen_tiles: Dictionary = {} ## Vector2i -> true, ever seen
var pending_choices: Array[Choice] = []
## Tile the player is committed to (slow terrain); enemies may not take it.
var reserved_tile := NO_TILE
var rng := RandomNumberGenerator.new()
## Separate, so idle enemies do not shift the draws of `rng`.
var idle_rng := RandomNumberGenerator.new()


func emit_event(type: StringName, data: Dictionary = {}) -> void:
	event.emit(type, data)


# --- Board queries -----------------------------------------------------------

func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < width and pos.y < height


func tile_at(pos: Vector2i) -> TileDef:
	return tiles[pos.y * width + pos.x]


func set_tile(pos: Vector2i, tile: TileDef) -> void:
	tiles[pos.y * width + pos.x] = tile


func enemy_at(pos: Vector2i) -> Unit:
	for e in enemies:
		if e.pos == pos and e.is_alive():
			return e
	return null


func unit_at(pos: Vector2i) -> Unit:
	if player.pos == pos:
		return player
	return enemy_at(pos)


func all_units() -> Array[Unit]:
	var units: Array[Unit] = [player]
	units.append_array(enemies)
	return units


func can_player_enter(pos: Vector2i) -> bool:
	if not in_bounds(pos) or tile_at(pos).blocks_movement:
		return false
	if enemy_at(pos) != null:
		return rules.move_into_enemy == GameRules.MoveIntoEnemy.SWAP
	return true


## Every grid offset one of the player's moves offers, in move-list order.
func move_offsets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for move in moves:
		for offset in move.grid_offsets():
			if not out.has(offset):
				out.append(offset)
	return out


## True if the player can move by `offset` right now: the landing tile can be
## entered and one of their moves offers the offset. A move that does not
## jump also needs the tiles it passes over to be free. If several moves
## offer the same offset, one that allows it is enough.
func can_player_move(offset: Vector2i) -> bool:
	var target := player.pos + offset
	if offset != Vector2i.ZERO and not can_player_enter(target):
		return false
	for move in moves:
		if move.allows(offset) and (move.jumps or _path_free(player.pos, target)):
			return true
	return false


## True if no wall and no enemy stands strictly between a and b, on the
## straight line a rook, bishop or anything else would take (Grid.line).
func _path_free(a: Vector2i, b: Vector2i) -> bool:
	var points := Grid.line(a, b)
	for i in range(1, points.size() - 1):
		if tile_at(points[i]).blocks_movement or enemy_at(points[i]) != null:
			return false
	return true


func player_has_valid_move() -> bool:
	for offset in move_offsets():
		if can_player_move(offset):
			return true
	return false


func can_enemy_enter(pos: Vector2i, unit: Unit) -> bool:
	if not in_bounds(pos) or tile_at(pos).blocks_movement:
		return false
	if pos == reserved_tile:
		return false
	var other := unit_at(pos)
	return other == null or other == unit


func terrain_affects(unit: Unit) -> bool:
	return rules.terrain_affects_player if unit.is_player else rules.terrain_affects_enemies


## Number of world steps a unit needs to enter the tile (slow terrain > 1).
func move_cost(unit: Unit, pos: Vector2i) -> int:
	if not terrain_affects(unit):
		return 1
	return maxi(1, tile_at(pos).move_cost)


## True if no sight-blocking tile lies strictly between a and b.
func has_line_of_sight(a: Vector2i, b: Vector2i) -> bool:
	return _line_clear(Grid.line(a, b)) or _line_clear(Grid.line(b, a))


func _line_clear(points: Array[Vector2i]) -> bool:
	for i in range(1, points.size() - 1):
		if tile_at(points[i]).blocks_sight:
			return false
	return true


func is_visible(pos: Vector2i) -> bool:
	return not rules.fog_enabled or visible_tiles.has(pos)


func is_seen(pos: Vector2i) -> bool:
	if is_visible(pos) or tile_at(pos).always_visible:
		return true
	return rules.remember_seen_tiles and seen_tiles.has(pos)


# --- Units -------------------------------------------------------------------

func begin_step() -> void:
	step_count += 1
	for unit in all_units():
		unit.prev_pos = unit.pos


func move_player(target: Vector2i) -> void:
	var from := player.pos
	if target == from:
		# Standing still: nothing is entered, so no tile effect and no hit.
		trail.append(target)
		return
	var other := enemy_at(target)
	if other != null:
		other.pos = from
	player.pos = target
	trail.append(target)
	# With several moves per turn the player can walk into a projectile between
	# two projectile phases; running into it is a hit.
	for p in projectiles.duplicate():
		if p.pos == target:
			hit_player_with(p)
	run_tile_effects(tile_at(target).on_enter, player, target)


## Moves an enemy, honouring slow terrain. Returns true once it has arrived.
func try_move_enemy(unit: Unit, target: Vector2i) -> bool:
	if not can_enemy_enter(target, unit):
		unit.wade_target = NO_TILE
		unit.wade_progress = 0
		return false
	var cost := move_cost(unit, target)
	if cost > 1:
		if unit.wade_target != target:
			unit.wade_target = target
			unit.wade_progress = 0
		unit.wade_progress += 1
		if unit.wade_progress < cost:
			return false
	unit.wade_target = NO_TILE
	unit.wade_progress = 0
	unit.pos = target
	run_tile_effects(tile_at(target).on_enter, unit, target)
	return true


func run_tile_effects(effects: Array[TileEffect], unit: Unit, pos: Vector2i) -> void:
	for effect in effects:
		if effect == null:
			continue
		if effect.is_terrain() and not terrain_affects(unit):
			continue
		effect.apply(self, unit, pos)


func damage_unit(unit: Unit, amount: int, source: Unit = null) -> void:
	if amount <= 0 or not unit.is_alive():
		return
	if unit.is_player and rules.player_invulnerable:
		return
	var parts := unit.def.behavior as BossBehavior if unit.def != null else null
	if parts != null and not parts.is_exposed(unit, self):
		emit_event(&"shield_blocked", {"unit": unit, "amount": amount, "pos": unit.pos})
		return
	if parts != null and parts.weak_pillar and parts.is_dazed(unit):
		unit.memory[BossBehavior.HIT_WHILE_DAZED] = true
	if unit.stun > 0 and unit.memory.has(STUNNED_DAMAGE_FACTOR):
		amount *= int(unit.memory[STUNNED_DAMAGE_FACTOR])
	var boss_shield := unit.def.boss_shield() if unit.def != null else null
	if boss_shield != null and boss_shield.absorb(unit, self):
		emit_event(&"shield_blocked", {"unit": unit, "amount": amount, "pos": unit.pos})
		if source != null and source.is_player and boss_shield.knockback > 0:
			pending_pushes.append({"unit": source, "from": unit.pos, "tiles": boss_shield.knockback, "impact": boss_shield.impact_damage})
		return
	if unit.shield > 0:
		var blocked := mini(unit.shield, amount)
		unit.shield -= blocked
		amount -= blocked
		emit_event(&"shield_blocked", {"unit": unit, "amount": blocked, "pos": unit.pos})
		if amount <= 0:
			return
	unit.hp -= amount
	if unit.is_player:
		health_lost += amount
	var hit_by_player := source != null and source.is_player and not unit.is_player
	if hit_by_player and unit.is_alive() and rules.damage_alerts_enemies:
		alert(unit)
	emit_event(&"damaged", {"unit": unit, "amount": amount, "pos": unit.pos, "source": source})


## Carries out the pushes of the attack that just ended (see pending_pushes).
func resolve_pushes() -> void:
	var pushes := pending_pushes.duplicate()
	pending_pushes.clear()
	for push: Dictionary in pushes:
		push_away(push.unit, push.from, push.tiles, int(push.get("impact", 0)))


## Pushes `unit` up to `tiles` tiles straight away from `from`: along the
## axis it is farther off on, diagonally when both are equal. It stops before
## anything that blocks or holds a unit. A tile with fall damage (an abyss)
## hurts it instead, and it stays. Slammed into a wall, a pillar or the room
## edge before the push is done, it takes `impact` damage.
func push_away(unit: Unit, from: Vector2i, tiles: int, impact := 0) -> void:
	push_along(unit, push_direction(from, unit.pos), tiles, impact)


## Like push_away(), in a fixed direction.
func push_along(unit: Unit, dir: Vector2i, tiles: int, impact := 0) -> void:
	if dir == Vector2i.ZERO or not unit.is_alive() or tiles <= 0:
		return
	var start := unit.pos
	var path := push_preview(unit.pos, dir, tiles)
	for pos: Vector2i in path.tiles:
		unit.pos = pos
		if unit.is_player:
			trail.append(pos)
		run_tile_effects(tile_at(pos).on_enter, unit, pos)
	if unit.pos != start:
		emit_event(&"pushed", {"unit": unit, "from": start, "to": unit.pos})
	if path.falls != NO_TILE:
		emit_event(&"fell", {"unit": unit, "pos": path.falls})
		damage_unit(unit, tile_at(path.falls).fall_damage)
	elif path.slams != NO_TILE and impact > 0:
		emit_event(&"slammed", {"unit": unit, "pos": unit.pos, "against": path.slams, "amount": impact})
		damage_unit(unit, impact)


## Where a push of `tiles` tiles from `from` in `dir` ends, without changing
## anything: {tiles: the tiles passed (the last is where it ends), falls:
## an abyss tile it would go over or NO_TILE, slams: the wall, pillar or
## edge it would hit before the end or NO_TILE}. Units stop it without a slam.
func push_preview(from: Vector2i, dir: Vector2i, tiles: int) -> Dictionary:
	var passed: Array[Vector2i] = []
	var out := {"tiles": passed, "falls": NO_TILE, "slams": NO_TILE}
	var pos := from
	for i in tiles:
		var target := pos + dir
		if not in_bounds(target):
			out.slams = target
			break
		if unit_at(target) != null and target != from:
			break
		var tile := tile_at(target)
		if tile.fall_damage > 0:
			out.falls = target
			break
		if tile.blocks_movement:
			out.slams = target
			break
		pos = target
		passed.append(pos)
	return out


static func push_direction(from: Vector2i, to: Vector2i) -> Vector2i:
	var d := to - from
	if d == Vector2i.ZERO:
		return d
	if absi(d.x) > absi(d.y):
		return Vector2i(signi(d.x), 0)
	if absi(d.y) > absi(d.x):
		return Vector2i(0, signi(d.y))
	return Vector2i(signi(d.x), signi(d.y))


## A new enemy of type `def` on `pos`, aware of the player (it was called
## in by a boss). Returns it, or null if the tile is taken or blocked.
func spawn_enemy(def: EnemyDef, pos: Vector2i) -> Unit:
	if def == null or not in_bounds(pos) or tile_at(pos).blocks_movement or unit_at(pos) != null:
		return null
	var unit := RoomLoader.make_enemy(def, pos)
	enemies.append(unit)
	alert(unit)
	emit_event(&"spawned", {"unit": unit, "pos": pos})
	return unit


## An attack hit the tile at `pos`: a tile that breaks after some hits counts
## it, and becomes its `broken_into` tile type on the last one.
func hit_tile(pos: Vector2i) -> void:
	if not in_bounds(pos) or tile_at(pos).breaks_after_hits <= 0:
		return
	var tile := tile_at(pos)
	tile_hits[pos] = int(tile_hits.get(pos, 0)) + 1
	if tile_hits[pos] < tile.breaks_after_hits:
		emit_event(&"tile_cracked", {"pos": pos})
		return
	tile_hits.erase(pos)
	var broken := tile_type(tile.broken_into)
	if broken != null:
		set_tile(pos, broken)
	emit_event(&"tile_broke", {"pos": pos})
	_daze_bosses_marking(pos)


## A boss whose weak pillar (BossBehavior.weak_pillar) was at `pos` is dazed:
## its marked attack is called off and it waits for the player's hit.
func _daze_bosses_marking(pos: Vector2i) -> void:
	for e in enemies:
		var parts := e.def.behavior as BossBehavior if e.is_alive() and e.def != null else null
		if parts == null or not parts.weak_pillar or parts.marked_pillar(e) != pos:
			continue
		e.memory.erase(BossBehavior.MARKED)
		e.memory[BossBehavior.DAZED] = true
		e.memory[BossBehavior.ARMED] = -1
		UnitActions.clear_telegraph(e)
		emit_event(&"dazed", {"unit": e, "pos": e.pos})


## The tile type with `id` (any type the room knows), or null.
func tile_type(id: StringName) -> TileDef:
	for tile: TileDef in tile_types.values():
		if tile != null and tile.id == id:
			return tile
	return null


## In a main boss's chamber the whole room is known from the start and the
## boss is aware of the player: the fight begins at once.
func reveal_main_boss() -> void:
	var boss := main_boss()
	if boss == null:
		return
	for y in height:
		for x in width:
			seen_tiles[Vector2i(x, y)] = true
	alert(boss)
	var parts := boss.def.behavior as BossBehavior
	if parts != null and parts.weak_pillar and parts.marked_pillar(boss) == NO_TILE:
		parts.mark_pillar(boss, self)


## The living main boss of this room, or null.
func main_boss() -> Unit:
	for e in enemies:
		if e.is_alive() and e.def != null and e.def.is_main_boss():
			return e
	return null


## True while a main boss is alive: its chamber's exit does not open.
func exit_sealed() -> bool:
	return enemies.any(func(e: Unit) -> bool: return e.is_alive() and e.def != null and e.def.is_main_boss())


func stun_unit(unit: Unit, turns: int) -> void:
	unit.stun = maxi(unit.stun, turns)


## Units an attack by `source` on `tiles` would affect: everyone on the other
## side, plus the source itself if the self-damage rule is on.
func targets_on(tiles_hit: Array[Vector2i], source: Unit) -> Array[Unit]:
	var out: Array[Unit] = []
	for unit in all_units():
		if not unit.is_alive() or not tiles_hit.has(unit.pos):
			continue
		if unit == source:
			if rules.self_damage:
				out.append(unit)
		elif source == null or unit.is_player != source.is_player:
			out.append(unit)
	return out


func remove_dead_enemies() -> void:
	for e in enemies.duplicate():
		if not e.is_alive():
			enemies.erase(e)
			if e.def != null and e.def.is_boss():
				defeated_bosses.append(e.def)
			var parts := e.def.behavior as BossBehavior if e.def != null else null
			if parts != null and parts.followers_stunned_on_death > 0:
				for other in enemies:
					if other.is_alive():
						stun_unit(other, parts.followers_stunned_on_death)
				emit_event(&"followers_scattered", {"unit": e})
			emit_event(&"died", {"unit": e, "pos": e.pos})


# --- Abilities ---------------------------------------------------------------

## Board tiles an ability hits when its pattern ends on `anchor`: those of
## one effect, or of all its effects together when `effect` is null.
func effect_tiles(ability: AbilityDef, anchor: Vector2i, rotation: int, effect: AbilityEffect = null, mirrored := false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for pos in ability.area_tiles(anchor, rotation, effect, mirrored):
		if not in_bounds(pos):
			continue
		if rules.walls_block_effects:
			if tile_at(pos).blocks_sight or not has_line_of_sight(anchor, pos):
				continue
		out.append(pos)
	return out


## Abilities completed by the last move of `made`. With the rule switch
## `abilities_only_at_turn_end`, a pattern no longer than a turn must lie
## inside the turn starting at history index `turn_start`; otherwise any
## pattern may reach into earlier turns.
func ability_matches(made: Array[Vector2i], turn_start: int) -> Array[PatternMatcher.Match]:
	var turn_length := rules.player_moves_per_turn if rules.abilities_only_at_turn_end else 0
	return PatternMatcher.find_matches(made, abilities, last_trigger, turn_start, turn_length)


## Content limits its own pool by having `is_walkable_with(move_offsets)`;
## content without that method is always in the pool.
func is_in_pool(content: Resource) -> bool:
	if not rules.moves_limit_pools or not content.has_method(&"is_walkable_with"):
		return true
	var offered: Array[Vector2i] = []
	for move in moves:
		offered.append_array(move.offsets)
	return content.call(&"is_walkable_with", offered)


## Carries `weapon`. With no room left, the weapon carried longest is dropped.
func equip(weapon: WeaponDef) -> void:
	if weapon == null or weapons.has(weapon):
		return
	while weapons.size() >= maxi(1, max_weapons):
		unequip(weapons[0])
	var brought: Array[AbilityDef] = []
	for ability in weapon.abilities:
		if ability != null and find_ability(ability.id) == null:
			brought.append(ability.instantiate())
			abilities.append(brought[-1])
	weapons.append(weapon)
	weapon_abilities[weapon] = brought
	emit_event(&"weapon_equipped", {"weapon": weapon})


## The weapon carried longest gains `ability`, and takes it along when it is
## dropped. Without a weapon there is nothing to learn it with.
func learn(ability: AbilityDef) -> void:
	if not can_learn(ability):
		return
	var learned := ability.instantiate()
	weapon_abilities[weapons[0]].append(learned)
	abilities.append(learned)


func can_learn(ability: AbilityDef) -> bool:
	return ability != null and not weapons.is_empty() and find_ability(ability.id) == null


func unequip(weapon: WeaponDef) -> void:
	for ability: AbilityDef in weapon_abilities.get(weapon, []):
		abilities.erase(ability)
		last_trigger.erase(ability.id)
	weapon_abilities.erase(weapon)
	weapons.erase(weapon)


## The player's loadout: classes, moves, carried weapons and their
## abilities. The abilities are own copies, so later upgrades do not change
## the saved ones. See load_loadout().
func save_loadout() -> Dictionary:
	var copy := _copy_abilities(abilities, weapon_abilities)
	return {
		"classes": classes.duplicate(),
		"moves": moves.duplicate(),
		"max_weapons": max_weapons,
		"weapons": weapons.duplicate(),
		"abilities": copy.abilities,
		"weapon_abilities": copy.weapon_abilities,
	}


## Puts back a loadout from save_loadout(), again as own copies, so it can be
## loaded more than once.
func load_loadout(saved: Dictionary) -> void:
	classes.assign(saved.classes)
	moves.assign(saved.moves)
	max_weapons = saved.max_weapons
	weapons.assign(saved.weapons)
	var copy := _copy_abilities(saved.abilities, saved.weapon_abilities)
	abilities.assign(copy.abilities)
	weapon_abilities = copy.weapon_abilities
	last_trigger.clear()


## Copies of `list`, and the weapon -> abilities map pointing at the copies.
static func _copy_abilities(list: Array, by_weapon: Dictionary) -> Dictionary:
	var copies := {}
	var out: Array[AbilityDef] = []
	for ability: AbilityDef in list:
		copies[ability] = ability.instantiate()
		out.append(copies[ability])
	var out_by_weapon := {}
	for weapon in by_weapon:
		var brought: Array[AbilityDef] = []
		for ability: AbilityDef in by_weapon[weapon]:
			brought.append(copies.get(ability, ability.instantiate()))
		out_by_weapon[weapon] = brought
	return {"abilities": out, "weapon_abilities": out_by_weapon}


func find_ability(id: StringName) -> AbilityDef:
	for a in abilities:
		if a.id == id:
			return a
	return null


# --- Projectiles -------------------------------------------------------------

func spawn_projectile(pos: Vector2i, dir: int, speed: int, damage: int, source: Unit = null) -> Projectile:
	var p := Projectile.new()
	p.pos = pos
	p.dir = dir
	p.speed = speed
	p.damage = damage
	p.source = source
	projectiles.append(p)
	emit_event(&"projectile_spawned", {"projectile": p})
	return p


func hit_player_with(p: Projectile) -> void:
	p.alive = false
	projectiles.erase(p)
	emit_event(&"projectile_hit", {"projectile": p, "unit": player})
	damage_unit(player, p.damage, p.source)


func destroy_projectiles_on(tiles_hit: Array[Vector2i]) -> void:
	for p in projectiles.duplicate():
		if tiles_hit.has(p.pos):
			projectiles.erase(p)


# --- Vision and awareness ----------------------------------------------------

func update_vision() -> void:
	visible_tiles.clear()
	var r := int(ceil(vision_radius))
	for y in range(player.pos.y - r, player.pos.y + r + 1):
		for x in range(player.pos.x - r, player.pos.x + r + 1):
			var pos := Vector2i(x, y)
			if not in_bounds(pos):
				continue
			if not Grid.within(player.pos, pos, vision_radius, rules.distance_metric):
				continue
			if has_line_of_sight(player.pos, pos):
				visible_tiles[pos] = true
				seen_tiles[pos] = true


## Measured from the positions of this moment, not from `visible_tiles`,
## which is only brought up to date at the end of a step.
func enemy_sees_player(unit: Unit) -> bool:
	var sight_range := unit.def.sight_range
	if rules.enemy_sight_capped_by_vision:
		sight_range = minf(sight_range, vision_radius)
	if not Grid.within(player.pos, unit.pos, sight_range, rules.distance_metric):
		return false
	return has_line_of_sight(unit.pos, player.pos)


func alert(unit: Unit) -> void:
	var noticed := not unit.alerted
	unit.alerted = true
	unit.last_seen = player.pos
	unit.unseen_steps = 0
	if noticed:
		emit_event(&"alerted", {"unit": unit})


func lose_track(unit: Unit) -> void:
	unit.alerted = false
	unit.last_seen = NO_TILE
	unit.unseen_steps = 0
	emit_event(&"lost_track", {"unit": unit})


func update_awareness() -> void:
	for e in enemies:
		if e.is_alive() and e.def != null and enemy_sees_player(e):
			alert(e)


func exit_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in height:
		for x in width:
			var pos := Vector2i(x, y)
			if tile_at(pos).is_exit():
				out.append(pos)
	return out


# --- Choices (pickups) -------------------------------------------------------

func offer_choice(choice: Choice) -> void:
	pending_choices.append(choice)
	emit_event(&"choice_opened", {"choice": choice})


func current_choice() -> Choice:
	return pending_choices[0] if not pending_choices.is_empty() else null


func resolve_choice(index: int) -> bool:
	var choice := current_choice()
	if choice == null or index < 0 or index >= choice.options.size():
		return false
	var option := choice.options[index]
	pending_choices.pop_front()
	option.apply(self)
	emit_event(&"choice_resolved", {"option": option})
	return true


# --- Items -------------------------------------------------------------------

## Puts `item` into the inventory and applies its gain effects. If its slots
## are full, asks first which item to replace (or to leave the new one).
func gain_item(item: ItemDef) -> void:
	var owned := run.items_of(item.kind)
	var slots := item_slots(item.kind)
	if slots >= 0 and owned.size() >= slots:
		var options: Array[ChoiceOption] = []
		for old in owned:
			options.append(ReplaceItemOption.make(old, item))
		options.append(ReplaceItemOption.make(null, item))
		offer_choice(Choice.new("No room for %s - replace an item?" % item.display_name, options))
		return
	run.items.append(item)
	for effect in item.effects:
		if effect != null:
			effect.on_gain(self)
	emit_event(&"item_gained", {"item": item})


## Swaps `old` (one copy) for `item`.
func replace_item(old: ItemDef, item: ItemDef) -> void:
	run.items.erase(old)
	cooldowns.erase(old)
	gain_item(item)


## Slots for items of `kind`; -1 means no limit.
func item_slots(kind: ItemDef.Kind) -> int:
	match kind:
		ItemDef.Kind.ACTIVE:
			return rules.active_item_slots
		ItemDef.Kind.CONSUMABLE:
			return rules.consumable_slots
	return -1


## Runs the room start effects of every item in the inventory.
func start_room_items() -> void:
	for item in run.items:
		for effect in item.effects:
			if effect != null:
				effect.on_room_start(self)


## Turns until an active item can be used again; 0 when ready.
func cooldown_left(item: ItemDef) -> int:
	return cooldowns.get(item, 0)


## The player owns `item`, it is an active item or a consumable, it is not
## cooling down, and every effect makes sense right now.
func can_use_item(item: ItemDef) -> bool:
	if item == null or not item.is_usable() or not run.items.has(item) or cooldown_left(item) > 0:
		return false
	for effect in item.effects:
		if effect != null and not effect.can_use(self):
			return false
	return true


## Applies the item's use effects: an active item starts its cooldown, a
## consumable is used up. Checks nothing; see can_use_item().
func use_item(item: ItemDef) -> void:
	if item.kind == ItemDef.Kind.CONSUMABLE:
		run.items.erase(item)
	elif item.cooldown > 0:
		# Counted down at every turn end: used in turn 1 with cooldown 4,
		# it is ready again in turn 5.
		cooldowns[item] = item.cooldown
	emit_event(&"item_used", {"item": item})
	for effect in item.effects:
		if effect != null:
			effect.on_use(self)


## One turn passed: every cooldown runs down by one.
func tick_cooldowns() -> void:
	for item in cooldowns.keys():
		cooldowns[item] -= 1
		if cooldowns[item] <= 0:
			cooldowns.erase(item)


## Restores up to `amount` health. Returns how much it restored.
func heal_player(amount: int) -> int:
	var healed := clampi(amount, 0, player.max_hp - player.hp)
	player.hp += healed
	if healed > 0:
		emit_event(&"healed", {"unit": player, "amount": healed})
	return healed


## Enemies within `radius` tiles of `center`, diagonals included.
## Living enemies whose telegraphed attack covers `pos`.
func attackers_of(pos: Vector2i) -> Array[Unit]:
	var out: Array[Unit] = []
	for e in enemies:
		if e.is_alive() and e.telegraph.has(pos):
			out.append(e)
	return out


## Damage the telegraphed attacks will deal on `pos`, added up.
func threat_at(pos: Vector2i) -> int:
	var total := 0
	for e in attackers_of(pos):
		total += e.telegraph_damage
	return total


## Health the player loses if they stay where they are and the telegraphed
## attacks land (after the shield).
func threatened_health() -> int:
	return clampi(threat_at(player.pos) - player.shield, 0, maxi(player.hp, 0))


func enemies_around(center: Vector2i, radius: int) -> Array[Unit]:
	var out: Array[Unit] = []
	for e in enemies:
		if e.is_alive() and Grid.within(center, e.pos, radius, Grid.Metric.CHEBYSHEV):
			out.append(e)
	return out


## Tiles within `radius` of `center`, diagonals included, without `center`.
func tiles_around(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var pos := Vector2i(x, y)
			if pos != center and in_bounds(pos):
				out.append(pos)
	return out


## A random tile the player could stand on safely: walkable, with no tile
## effect (no hazard, pickup or exit), no unit and no projectile. NO_TILE if
## there is none.
func random_free_tile() -> Vector2i:
	var free: Array[Vector2i] = []
	for y in height:
		for x in width:
			var pos := Vector2i(x, y)
			var tile := tile_at(pos)
			if tile.blocks_movement or not tile.on_enter.is_empty() or not tile.on_end_step.is_empty():
				continue
			if unit_at(pos) != null or projectiles.any(func(p: Projectile) -> bool: return p.pos == pos):
				continue
			free.append(pos)
	if free.is_empty():
		return NO_TILE
	return free[rng.randi_range(0, free.size() - 1)]


# --- End of room -------------------------------------------------------------

## The room went by without losing health.
func is_flawless() -> bool:
	return health_lost == 0


## Takes over what the player keeps from the room before: health (no
## healing in between) and the loadout: classes, moves, weapons and their
## abilities with the upgrades (the same objects, not copies).
func carry_over_from(previous: GameState) -> void:
	player.max_hp = previous.player.max_hp
	player.hp = previous.player.hp
	classes = previous.classes
	moves = previous.moves
	max_weapons = previous.max_weapons
	weapons = previous.weapons
	abilities = previous.abilities
	weapon_abilities = previous.weapon_abilities


## True if the room is won because no enemy is left, which does not count
## again while the player keeps exploring a won room.
func is_cleared() -> bool:
	return rules.win_on_all_enemies_dead and enemies.is_empty() and not exploring


func win(reason: String) -> void:
	if status != Status.PLAYING:
		return
	status = Status.WON
	end_reason = reason
	emit_event(&"won", {"reason": reason})


func lose(reason: String) -> void:
	if status != Status.PLAYING:
		return
	status = Status.LOST
	end_reason = reason
	emit_event(&"lost", {"reason": reason})

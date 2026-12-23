class_name GameState
extends RefCounted
## The complete state of one room plus the queries and mutations the rules
## need. No dependency on rendering or input: the view only reads this object
## and listens to `event`.

## Everything worth showing or logging. Types used by the core:
## ability_fired {ability, tiles, rotation, mirrored} · damaged {unit, amount, pos, source}
## (damaged also has notes: what items added, "Spinach +1")
## died {unit, pos} · attack {unit, tiles} · activated {unit}
## projectile_spawned {projectile} · projectile_hit {projectile, unit}
## choice_opened {choice} · choice_resolved {option} · weapon_equipped {weapon}
## item_gained {item} · item_used {item} · healed {unit, amount}
## item_note {item, text} · shield_blocked {unit, amount, pos} · area_hit {tiles, color} · teleported {from, to}
## ammo_stuck {unit, weapon} · ammo_pulled {unit, weapon, count}
## ammo_dropped {pos, weapon, count} · ammo_collected {pos, weapon, count}
## won {reason} · lost {reason} · step_finished {}
signal event(type: StringName, data: Dictionary)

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
## Every kind of weapon there is (Game.weapon_types). An ability that uses
## the ammo of a weapon the player does not carry (a knife move on another
## weapon) takes the pool's size and name from here.
var weapon_types: Array[WeaponDef] = []
## Ammo pools, by the id of the weapon the ammo belongs to (WeaponDef.ammo):
## what is in the player's hand, and the pool size. A pool is there while
## the player carries its weapon or any ability that uses its ammo.
var ammo: Dictionary = {}
var ammo_max: Dictionary = {}
## Ammo lying on the ground: Vector2i -> {weapon id: count}.
var ground: Dictionary = {}
## Weapon id -> ammo that was in hand when the weapon was dropped in this
## room. Taking the weapon again in the same room brings back exactly that
## much, so dropping and taking it is no refill. Cleared in every new room.
var stowed_ammo: Dictionary = {}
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
## Active items cooling down: ItemDef -> turns left. Empty at room start.
var cooldowns: Dictionary = {}
## Set by an item that restarts the room; Game carries it out.
var restart_requested := false
## Completed turns, steps already taken in the current turn, and the history
## index of the current turn's first move.
var turn_count := 0
var turn_step := 0
var turn_start_index := 0
## Moves of the current turn: steps the player takes before the enemies act.
## Starts at the rule `player_moves_per_turn`; items can change it (Shiny
## Sneakers at the turn start, Vikings Amulet on a kill).
var turn_moves := 1
## What `turn_moves` was once the turn had started (after the turn start
## effects): what a refresh of the moves fills up to.
var turn_max_moves := 1
## Moves added to the next turn (Vikings Amulet, a kill in the enemy phase).
var extra_moves_next_turn := 0
## The ability whose effects are being applied right now, or null.
var resolving_ability: AbilityDef = null
## A step is being resolved (between Game's phases), as opposed to an item
## used between two moves.
var step_in_progress := false
## The enemy phase of the current turn has begun.
var enemy_phase_started := false
## Free storage for items, cleared at the start of every turn.
var turn_memory: Dictionary = {}
## Added to every enemy's activation range (Wide Cloak).
var activation_range_bonus := 0.0
## Trail tiles the player left (Jar of Snails): Vector2i -> the last turn
## whose enemy phase the tile lasts through.
var slime_trail: Dictionary = {}
## Events emitted while nothing listened (while a room is being set up),
## so the view can show them once it connects.
var unheard_events: Array = []

var visible_tiles: Dictionary = {} ## Vector2i -> true, current vision
var seen_tiles: Dictionary = {} ## Vector2i -> true, ever seen
var pending_choices: Array[Choice] = []
## Tile the player is committed to (slow terrain); enemies may not take it.
var reserved_tile := NO_TILE
var rng := RandomNumberGenerator.new()


func emit_event(type: StringName, data: Dictionary = {}) -> void:
	if event.get_connections().is_empty():
		unheard_events.append([type, data])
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
	_item_hook(&"on_player_moved", [from, target])
	collect_ground(target)
	# With several moves per turn the player can walk into a projectile between
	# two projectile phases; running into it is a hit.
	for p in projectiles.duplicate():
		if p.pos == target:
			hit_player_with(p)
	run_tile_effects(tile_at(target).on_enter, player, target)


## Moves an enemy, honouring slow terrain. Returns true once it has arrived
## (alive: an item may strike it on the way).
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
	var from := unit.pos
	unit.pos = target
	if from != target:
		_item_hook(&"on_enemy_moved", [unit, from, target])
		if not unit.is_alive():
			return false
	run_tile_effects(tile_at(target).on_enter, unit, target)
	return true


func run_tile_effects(effects: Array[TileEffect], unit: Unit, pos: Vector2i) -> void:
	for effect in effects:
		if effect == null:
			continue
		if effect.is_terrain() and not terrain_affects(unit):
			continue
		effect.apply(self, unit, pos)


## `source` (null for terrain) deals `amount` damage to `unit`. Damage by the
## player counts as melee while a melee ability is resolving. `projectile`
## marks a hit by a projectile rather than by the source itself.
func damage_unit(unit: Unit, amount: int, source: Unit = null, projectile := false) -> void:
	var hit := Hit.new(unit, amount, source)
	hit.projectile = projectile
	hit.melee = source == player and resolving_ability != null and resolving_ability.melee
	deal(hit)


## Lands a hit, after the player's items had their say. On the player: first
## whether it hits at all (a parry), then what is left of it, then the
## shield, then health.
func deal(hit: Hit) -> void:
	var unit := hit.target
	if hit.base <= 0 or not unit.is_alive():
		return
	if unit.is_player:
		_item_hook(&"on_player_attacked", [hit])
		if hit.cancelled or rules.player_invulnerable:
			return
		_item_hook(&"on_player_hurt", [hit])
	elif hit.source == player:
		_item_hook(&"on_player_strikes", [hit])
	var amount := hit.total()
	if hit.cancelled or amount <= 0:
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
	if not unit.is_player and rules.damage_activates_enemies:
		unit.active = true
	emit_event(&"damaged", {"unit": unit, "amount": amount, "pos": unit.pos, "source": hit.source, "notes": hit.notes})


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
			emit_event(&"died", {"unit": e, "pos": e.pos})
			for weapon_id in e.stuck.keys():
				drop_ammo(e.pos, weapon_id, e.stuck[weapon_id])
			e.stuck.clear()
			_item_hook(&"on_enemy_killed", [e])


# --- Abilities ---------------------------------------------------------------

## Board tiles an ability hits when its pattern ends on `anchor`: those of
## one effect, or of all its effects together when `effect` is null.
func effect_tiles(ability: AbilityDef, anchor: Vector2i, rotation: int, effect: AbilityEffect = null, mirrored := false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if effect == null and not ability.effects.is_empty():
		for each in ability.effects:
			if each == null:
				continue
			for pos in effect_tiles(ability, anchor, rotation, each, mirrored):
				if not out.has(pos):
					out.append(pos)
		return out
	if effect != null:
		var own: Variant = effect.board_tiles(self, anchor, rotation, mirrored)
		if own != null:
			out.assign(own)
			return out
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
## Pattern matches only, in priority order; conditions are not checked.
func ability_matches(made: Array[Vector2i], turn_start: int) -> Array[PatternMatcher.Match]:
	var turn_length := turn_moves if rules.abilities_only_at_turn_end else 0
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
		_drop_weapon(weapons[0])
	var brought: Array[AbilityDef] = []
	for ability in weapon.abilities:
		if ability != null and find_ability(ability.id) == null:
			brought.append(ability.instantiate())
			abilities.append(brought[-1])
	weapons.append(weapon)
	weapon_abilities[weapon] = brought
	update_ammo_pools()
	emit_event(&"weapon_equipped", {"weapon": weapon})


## The weapon carried longest gains `ability`, and takes it along when it is
## dropped. Without a weapon there is nothing to learn it with.
func learn(ability: AbilityDef) -> void:
	if not can_learn(ability):
		return
	var learned := ability.instantiate()
	weapon_abilities[weapons[0]].append(learned)
	abilities.append(learned)
	update_ammo_pools()


func can_learn(ability: AbilityDef) -> bool:
	return ability != null and not weapons.is_empty() and find_ability(ability.id) == null


func unequip(weapon: WeaponDef) -> void:
	_drop_weapon(weapon)
	update_ammo_pools()


## Drops `weapon` and its abilities, leaving the ammo pools to the caller, so
## swapping one knife weapon for another keeps the knives where they are.
func _drop_weapon(weapon: WeaponDef) -> void:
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
		"ammo": ammo.duplicate(),
		"ammo_max": ammo_max.duplicate(),
		"stowed_ammo": stowed_ammo.duplicate(),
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
	# Ammo as it was then; knives stuck in enemies or lying around belong to
	# the room, which is rebuilt anyway.
	ammo = saved.ammo.duplicate()
	ammo_max = saved.ammo_max.duplicate()
	stowed_ammo = saved.stowed_ammo.duplicate()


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


## True if every condition of the matched ability holds with the pattern
## ending on `anchor`. `hand` defaults to the ammo actually in hand, `made`
## to the real history and `turn_start` to the current turn's first move.
func conditions_met(m: PatternMatcher.Match, anchor: Vector2i, hand: Variant = null, made: Variant = null, turn_start := -1) -> bool:
	if m.ability.conditions.is_empty():
		return true
	var check := ConditionCheck.new()
	check.anchor = anchor
	check.rotation = m.rotation
	check.mirrored = m.mirrored
	check.ammo = ammo if hand == null else hand
	check.history.assign(history if made == null else made)
	check.start_index = m.start_index
	check.turn_start = turn_start_index if turn_start < 0 else turn_start
	for condition in m.ability.conditions:
		if condition != null and not condition.is_met(self, check):
			return false
	return true


func find_ability(id: StringName) -> AbilityDef:
	for a in abilities:
		if a.id == id:
			return a
	return null


# --- Ammo (knives) -----------------------------------------------------------
# Ammo belongs to a weapon (WeaponDef.ammo) and is kept by the weapon's id.
# The pool is there while the player carries that weapon or any ability that
# uses its ammo (a knife move on a custom or another weapon, a learned one).

## Ids of the ammo pools the player needs now.
func needed_ammo_pools() -> Array[StringName]:
	var needed: Array[StringName] = []
	for weapon in weapons:
		if weapon.ammo > 0 and not needed.has(weapon.id):
			needed.append(weapon.id)
	for ability in abilities:
		for pool in ability.ammo_pools():
			if not needed.has(pool) and ammo_weapon(pool) != null:
				needed.append(pool)
	return needed


## Brings the ammo pools in line with what the player carries: a pool that
## became needed comes, full or with what was in hand when it went earlier in
## this room; a pool no longer needed goes. Called after every loadout change.
func update_ammo_pools() -> void:
	var needed := needed_ammo_pools()
	for pool: StringName in ammo_max.keys():
		if not needed.has(pool):
			_put_away_ammo(pool)
	for pool in needed:
		if not ammo_max.has(pool):
			_take_up_ammo(pool)


## The weapon that defines the ammo pool `pool` (its size and name): a
## carried one first, otherwise one of weapon_types. Null if there is none
## or it has no ammo.
func ammo_weapon(pool: StringName) -> WeaponDef:
	for list: Array[WeaponDef] in [weapons, weapon_types]:
		for weapon in list:
			if weapon != null and weapon.id == pool and weapon.ammo > 0:
				return weapon
	return null


## A pool became needed: it comes full, or with what was in hand when it
## went earlier in this room.
func _take_up_ammo(pool: StringName) -> void:
	var weapon := ammo_weapon(pool)
	if weapon == null:
		return
	ammo_max[pool] = weapon.ammo
	ammo[pool] = int(stowed_ammo.get(pool, weapon.ammo))
	stowed_ammo.erase(pool)


## A pool is no longer needed: its ammo disappears, in hand, stuck in enemies
## and on the ground. What was in hand is remembered for this room.
func _put_away_ammo(pool: StringName) -> void:
	if not ammo_max.has(pool):
		return
	stowed_ammo[pool] = ammo_in_hand(pool)
	ammo.erase(pool)
	ammo_max.erase(pool)
	for e in enemies:
		e.stuck.erase(pool)
	for pos in ground.keys():
		var pile: Dictionary = ground[pos]
		pile.erase(pool)
		if pile.is_empty():
			ground.erase(pos)


## A new room: every needed pool is back in hand, in full.
func refill_ammo() -> void:
	ammo.clear()
	ammo_max.clear()
	stowed_ammo.clear()
	ground.clear()
	update_ammo_pools()


func ammo_in_hand(weapon_id: StringName) -> int:
	return int(ammo.get(weapon_id, 0))


## What one unit of the weapon's ammo is called ("Knives").
func ammo_name(weapon_id: StringName) -> String:
	var weapon := ammo_weapon(weapon_id)
	if weapon == null:
		return String(weapon_id)
	return weapon.ammo_name if weapon.ammo_name != "" else weapon.display_name


## Takes one from the hand and sticks it into `unit`. False if none is left.
func stick_ammo(unit: Unit, weapon_id: StringName) -> bool:
	if ammo_in_hand(weapon_id) <= 0:
		return false
	ammo[weapon_id] = ammo_in_hand(weapon_id) - 1
	unit.stuck[weapon_id] = unit.stuck_count(weapon_id) + 1
	emit_event(&"ammo_stuck", {"unit": unit, "weapon": weapon_id})
	return true


## Pulls all ammo of the weapon out of `unit` back into the hand; returns how
## many.
func pull_ammo(unit: Unit, weapon_id: StringName) -> int:
	var count := unit.stuck_count(weapon_id)
	if count <= 0:
		return 0
	unit.stuck.erase(weapon_id)
	ammo[weapon_id] = ammo_in_hand(weapon_id) + count
	emit_event(&"ammo_pulled", {"unit": unit, "weapon": weapon_id, "count": count})
	return count


## Takes one from the hand and puts it on the ground at `pos`.
func throw_ammo_to(pos: Vector2i, weapon_id: StringName) -> bool:
	if ammo_in_hand(weapon_id) <= 0:
		return false
	ammo[weapon_id] = ammo_in_hand(weapon_id) - 1
	drop_ammo(pos, weapon_id, 1)
	return true


## Puts ammo on the ground; on the player's own tile it goes straight back
## into the hand. Ammo of a weapon the player no longer carries is gone.
func drop_ammo(pos: Vector2i, weapon_id: StringName, count: int) -> void:
	if count <= 0 or not ammo_max.has(weapon_id):
		return
	if pos == player.pos:
		ammo[weapon_id] = ammo_in_hand(weapon_id) + count
		emit_event(&"ammo_collected", {"pos": pos, "weapon": weapon_id, "count": count})
		return
	var pile: Dictionary = ground.get(pos, {})
	pile[weapon_id] = int(pile.get(weapon_id, 0)) + count
	ground[pos] = pile
	emit_event(&"ammo_dropped", {"pos": pos, "weapon": weapon_id, "count": count})


## The player picks up everything lying on `pos`.
func collect_ground(pos: Vector2i) -> void:
	if not ground.has(pos):
		return
	var pile: Dictionary = ground[pos]
	ground.erase(pos)
	for weapon_id in pile:
		ammo[weapon_id] = ammo_in_hand(weapon_id) + int(pile[weapon_id])
		emit_event(&"ammo_collected", {"pos": pos, "weapon": weapon_id, "count": pile[weapon_id]})


func ground_count(pos: Vector2i, weapon_id: StringName) -> int:
	return int(ground.get(pos, {}).get(weapon_id, 0))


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
	damage_unit(player, p.damage, p.source, true)


func destroy_projectiles_on(tiles_hit: Array[Vector2i]) -> void:
	for p in projectiles.duplicate():
		if tiles_hit.has(p.pos):
			projectiles.erase(p)


# --- Vision and activation ---------------------------------------------------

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


func update_activation() -> void:
	for e in enemies:
		if e.active or e.def == null:
			continue
		# Never larger than the vision radius, so nothing activates unseen.
		var activation_range := minf(maxf(0.0, e.def.activation_range + activation_range_bonus), vision_radius)
		if not Grid.within(player.pos, e.pos, activation_range, rules.distance_metric):
			continue
		if rules.activation_requires_sight and not is_visible(e.pos):
			continue
		e.active = true
		emit_event(&"activated", {"unit": e})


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


## Calls the hook `method` (see ItemEffect) on every effect of every item
## in the inventory, with the state, the item, then `args`.
func _item_hook(method: StringName, args: Array = []) -> void:
	for item in run.items.duplicate():
		for effect in item.effects:
			if effect != null:
				effect.callv(method, [self, item] + args)


## An item did something worth telling the player (shown in the log).
func item_note(item: ItemDef, text: String) -> void:
	emit_event(&"item_note", {"item": item, "text": text})


## A new turn begins: the moves for it, then the items' turn start effects.
func start_turn() -> void:
	turn_moves = maxi(1, rules.player_moves_per_turn) + extra_moves_next_turn
	extra_moves_next_turn = 0
	enemy_phase_started = false
	turn_memory.clear()
	_item_hook(&"on_turn_start")
	turn_max_moves = turn_moves


## The current turn is over (the enemies and projectiles have acted).
func end_turn() -> void:
	_item_hook(&"on_turn_end")


## Steps of the current turn the player has used, the one being resolved
## included.
func steps_used() -> int:
	return turn_step + (1 if step_in_progress else 0)


## The moves made in the current turn so far, oldest first (grid offsets).
func moves_this_turn() -> Array[Vector2i]:
	return history.slice(turn_start_index)


## As many moves left as the turn started with (Vikings Amulet).
func refresh_moves() -> void:
	turn_moves = steps_used() + turn_max_moves


## Rarity tiers the next reward offer goes up, from the items held.
func reward_tier_boost() -> int:
	var boost := 0
	for item in run.items:
		for effect in item.effects:
			if effect != null:
				boost += effect.reward_tier_boost(self, item)
	return boost


## A reward offer has been rolled: items that act on it (and may be used up).
func reward_offered() -> void:
	_item_hook(&"on_reward_offered")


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
## healing in between), shield (never recovered, so what is left stays) and
## the loadout: classes, moves, weapons and their abilities with the upgrades
## (the same objects, not copies). Every ammo pool the player needs starts
## full again.
func carry_over_from(previous: GameState) -> void:
	player.max_hp = previous.player.max_hp
	player.hp = previous.player.hp
	player.shield = previous.player.shield
	classes = previous.classes
	moves = previous.moves
	max_weapons = previous.max_weapons
	weapons = previous.weapons
	abilities = previous.abilities
	weapon_abilities = previous.weapon_abilities
	refill_ammo()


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

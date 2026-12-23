class_name Game
extends RefCounted
## Entry point of the rules layer: owns the configuration, the run and the
## GameState of its current room, turns a direction input into world steps, and answers preview
## queries. Usable without a scene tree (see tests/run_tests.gd).

var config: GameConfig
var state: GameState
## The run of rooms `state` belongs to.
var run: RunState
var tile_types: Array[TileDef] = []
var enemy_types: Array[EnemyDef] = []
## Every item in the content folder: the pool rewards are drawn from.
var item_types: Array[ItemDef] = []
## The rarity tiers (data/rarities), most common first.
var rarities: Array[Rarity] = []
## Every weapon (data/weapons): the pool weapon rewards are rolled from.
## The sandbox replaces this and `rarities` with its edited copies. The
## room's GameState gets it too: a knife move on another weapon takes the
## size of the knife pool from the Fan of Knives here.
var weapon_types: Array[WeaponDef] = []:
	set(value):
		weapon_types = value
		if state != null:
			state.weapon_types = value
			state.update_ammo_pools()
var _room_text := ""
## Stop before the enemy phase of each turn until resume_enemy_phase() is
## called. Presentation only: the outcome is identical either way.
var pause_before_enemies := false
## Steps of the current key press still to run (several on slow terrain).
var _queue: Array[StepContext] = []
## Index of the phase the paused step continues with, or -1.
var _paused_at := -1
## The room as the player entered it, for items that restart the room:
## { text, hp, max_hp, shield, loadout (GameState.save_loadout), items,
## counters (RunState.counters) }.
var _room_entry: Dictionary = {}


## `room_text` overrides the configured room file (used by tests). `tiles`
## and `enemies` together override the content folders (used by the sandbox,
## which plays its own edited copies).
func _init(game_config: GameConfig, room_text: String = "", tiles: Array[TileDef] = [], enemies: Array[EnemyDef] = []) -> void:
	config = game_config
	if tiles.is_empty():
		tile_types.assign(ContentLoader.load_dir(config.tiles_dir, TileDef))
		enemy_types.assign(ContentLoader.load_dir(config.enemies_dir, EnemyDef))
	else:
		tile_types = tiles
		enemy_types = enemies
	item_types.assign(ContentLoader.load_dir(config.items_dir, ItemDef))
	rarities.assign(ContentLoader.load_dir(config.rarities_dir, Rarity))
	weapon_types.assign(ContentLoader.load_dir(config.weapons_dir, WeaponDef))
	_room_text = room_text if room_text != "" else FileAccess.get_file_as_string(config.room_file)
	restart()


## Starts a new run in its first room. `state` is a new object afterwards.
func restart() -> void:
	run = RunState.new(config.rules.rooms_per_run)
	_enter_room(null)


## True once the room is won and nothing is left to pick, unless that was
## the last room of the run.
func can_enter_next_room() -> bool:
	return state.status == GameState.Status.WON and state.current_choice() == null and not run.is_last_room()


## True once the last room of a run of fixed length is won.
func is_run_complete() -> bool:
	return state.status == GameState.Status.WON and run.is_last_room()


## Moves on to the next room of the run, keeping what the player carries.
## `state` is a new object afterwards. Returns false if the room is not done.
func next_room() -> bool:
	if not can_enter_next_room():
		return false
	run.room_number += 1
	_enter_room(state)
	return true


## The layout of the next room. For now every room of a run uses the same
## one; a random pick from several rooms goes here.
func _next_room_text() -> String:
	return _room_text


func _enter_room(previous: GameState) -> void:
	var text := _next_room_text()
	_build_room(text)
	if previous != null:
		state.carry_over_from(previous)
	_room_entry = {
		"text": text,
		"hp": state.player.hp,
		"max_hp": state.player.max_hp,
		"shield": state.player.shield,
		"loadout": state.save_loadout(),
		"items": run.items.duplicate(),
		"counters": run.counters.duplicate(),
	}
	_open_room()


## Rebuilds the room as the player entered it, inventory included, minus
## `used` (the item that restarts it, so it cannot be used again).
func _restart_room(used: ItemDef) -> void:
	_room_entry.items.erase(used)
	_build_room(_room_entry.text)
	state.player.max_hp = _room_entry.max_hp
	state.player.hp = _room_entry.hp
	state.player.shield = _room_entry.shield
	state.load_loadout(_room_entry.loadout)
	run.items = _room_entry.items.duplicate()
	run.counters = _room_entry.counters.duplicate()
	_open_room()
	state.emit_event(&"room_restarted")


func _build_room(text: String) -> void:
	_queue.clear()
	_paused_at = -1
	state = RoomLoader.build(config, text, tile_types, enemy_types)
	state.run = run
	state.weapon_types = weapon_types
	state.update_ammo_pools()


func _open_room() -> void:
	state.start_room_items()
	state.update_vision()
	state.update_activation()
	state.start_turn()


## True if the player can use `item` right now (see GameState.can_use_item):
## during their turn, with no choice open.
func can_use_item(item: ItemDef) -> bool:
	if state.status != GameState.Status.PLAYING or state.current_choice() != null or is_enemy_phase_pending():
		return false
	return state.can_use_item(item)


## Uses an active item or a consumable. Free, unless the rule
## `item_use_costs_a_move` makes it a step without moving. `state` is a new
## object afterwards if the item restarted the room. Returns true if used.
func use_item(item: ItemDef) -> bool:
	if not can_use_item(item):
		return false
	state.use_item(item)
	if state.restart_requested:
		_restart_room(item)
		return true
	if config.rules.item_use_costs_a_move:
		_queue.append(StepContext.new())
		_run_queue()
		return true
	# Outside the step pipeline: settle what the item changed by hand.
	state.remove_dead_enemies()
	if state.rules.win_on_all_enemies_dead and state.enemies.is_empty():
		state.win("All enemies defeated")
	state.update_vision()
	state.update_activation()
	_offer_rewards()
	return true


## A step in one of the four directions (Grid.Dir). See try_offset().
func try_move(dir: int) -> bool:
	return try_offset(Grid.vec(dir))


## Handles one move input: the player moves by `offset` (grid space, y down;
## (0, 0) is standing still) if one of their moves allows it. Returns true if
## time passed.
func try_offset(offset: Vector2i) -> bool:
	if state.status != GameState.Status.PLAYING or state.current_choice() != null or is_enemy_phase_pending():
		return false
	var target := state.player.pos + offset
	if not state.can_player_move(offset):
		if state.player_has_valid_move():
			return false
		match config.rules.boxed_in:
			GameRules.BoxedIn.PASS_TURN:
				_queue.append(StepContext.new())
				_run_queue()
				return true
			GameRules.BoxedIn.LOSE:
				state.lose("Boxed in")
				return true
		return false

	# Slow terrain: one key press commits to the move for several world steps.
	var cost := _step_cost(offset)
	state.reserved_tile = target
	for i in cost:
		var ctx := StepContext.new()
		ctx.is_move = true
		ctx.offset = offset
		ctx.target = target
		ctx.completes_move = i == cost - 1
		_queue.append(ctx)
	_run_queue()
	return true


## True while the game waits (pause_before_enemies) for the enemy phase.
func is_enemy_phase_pending() -> bool:
	return _paused_at >= 0


## Runs the enemy phase the game paused before, and any steps of the same key
## press after it. Returns false if nothing was pending.
func resume_enemy_phase() -> bool:
	if not is_enemy_phase_pending():
		return false
	var from := _paused_at
	_paused_at = -1
	if _run_step(_queue[0], from):
		_queue.pop_front()
		_run_queue()
	return true


## Applies option `index` of the open pick-one-of-N choice.
func choose(index: int) -> bool:
	return state.resolve_choice(index)


## What a step in direction `dir` would do right now. See preview_offset().
func preview(dir: int) -> Dictionary:
	return preview_offset(Grid.vec(dir))


## What moving by `offset` (grid space) would do right now:
## { valid: bool, offset: Vector2i, target: Vector2i, ends_turn: bool,
##   hits: [{ ability, tiles }] }
## With the rule switch `abilities_only_at_turn_end`, `hits` is empty on every
## move but the last of a turn.
func preview_offset(offset: Vector2i) -> Dictionary:
	var target := state.player.pos + offset
	var result := {"valid": state.can_player_move(offset), "offset": offset, "target": target, "ends_turn": false, "hits": []}
	if not result.valid:
		return result
	var per_turn := _moves_per_turn()
	var steps_after := state.turn_step + _step_cost(offset)
	# A move that spills over into the next turn (slow terrain) ends that
	# turn only if it fills it too.
	if steps_after <= per_turn:
		result.ends_turn = steps_after == per_turn
	else:
		result.ends_turn = (steps_after - per_turn) % maxi(1, config.rules.player_moves_per_turn) == 0
	if config.rules.abilities_only_at_turn_end and not result.ends_turn:
		return result
	# A move that spills over into a later turn (slow terrain) starts that turn.
	var turn_start := state.turn_start_index if steps_after <= per_turn else state.history.size()
	var hypothetical := state.history.duplicate()
	hypothetical.append(offset)
	# Ammo earlier abilities of this move would use up, so the preview does
	# not promise a knife that is already gone. Knives lying on the target
	# tile are picked up before abilities fire.
	var hand := state.ammo.duplicate()
	for weapon_id in state.ground.get(target, {}):
		hand[weapon_id] = int(hand.get(weapon_id, 0)) + int(state.ground[target][weapon_id])
	for m in state.ability_matches(hypothetical, turn_start):
		if not state.conditions_met(m, target, hand, hypothetical, turn_start):
			continue
		for weapon_id in hand:
			hand[weapon_id] = int(hand[weapon_id]) - m.ability.ammo_use(weapon_id)
		result.hits.append({
			"ability": m.ability,
			"tiles": state.effect_tiles(m.ability, target, m.rotation, null, m.mirrored),
		})
	return result


## How many moves of `ability`'s pattern the player has walked so far (see
## PatternMatcher.progress). For display only.
func ability_progress(ability: AbilityDef) -> int:
	var turn_start := state.turn_start_index
	var turn_step := state.turn_step
	# While the enemy phase is pending, the step is not counted yet.
	if is_enemy_phase_pending():
		if _queue[0].ends_turn:
			turn_start = state.history.size()
			turn_step = 0
		else:
			turn_step += 1
	var turn_length := _moves_per_turn() if config.rules.abilities_only_at_turn_end else 0
	return PatternMatcher.progress(state.history, ability, state.last_trigger.get(ability.id, -1), turn_start, turn_step, turn_length)


## World steps a move by `offset` takes: more than one onto slow terrain.
## Standing still always takes one.
func _step_cost(offset: Vector2i) -> int:
	if offset == Vector2i.ZERO:
		return 1
	return state.move_cost(state.player, state.player.pos + offset)


## Steps the player takes before the world reacts once: in this turn, as
## items can change it from turn to turn.
func _moves_per_turn() -> int:
	return maxi(1, state.turn_moves)


## Runs queued steps until the queue is empty or a step pauses.
func _run_queue() -> void:
	while not _queue.is_empty():
		if state.status != GameState.Status.PLAYING:
			_queue.clear()
			break
		if not _run_step(_queue[0]):
			return
		_queue.pop_front()
	state.reserved_tile = GameState.NO_TILE
	_offer_rewards()


## After a won room, except the last of the run: the reward choice, once.
func _offer_rewards() -> void:
	if state.status != GameState.Status.WON or state.rewards_offered or run.is_last_room():
		return
	state.rewards_offered = true
	if config.rewards == null:
		return
	var choice := config.rewards.make_choice(state, item_types, rarities, weapon_types)
	if choice != null:
		state.offer_choice(choice)


## Runs one world step from phase `from`. Returns false if it paused before
## the enemy phase; resume_enemy_phase() continues it.
func _run_step(ctx: StepContext, from := 0) -> bool:
	var phases := config.rules.phases
	if from == 0:
		state.begin_step()
	state.step_in_progress = true
	for i in range(from, phases.size()):
		if state.status != GameState.Status.PLAYING:
			break
		# Until the enemies start, a kill can still give more moves (Vikings
		# Amulet), so whether this step ends the turn is decided anew.
		if not state.enemy_phase_started:
			ctx.ends_turn = state.turn_step + 1 >= _moves_per_turn()
		var phase := phases[i]
		if phase == null or (phase.turn_end_only and not ctx.ends_turn):
			continue
		if i != from and phase.opens_enemy_phase and _should_pause():
			_paused_at = i
			state.step_in_progress = false
			state.emit_event(&"enemy_phase_pending")
			return false
		if phase.turn_end_only:
			state.enemy_phase_started = true
		phase.run(state, ctx)
	state.step_in_progress = false
	if not state.enemy_phase_started:
		ctx.ends_turn = state.turn_step + 1 >= _moves_per_turn()
	_finish_step(ctx)
	return true


## Pause only when something will visibly act, so empty turns stay instant.
func _should_pause() -> bool:
	if not pause_before_enemies:
		return false
	if not state.projectiles.is_empty():
		return true
	for e in state.enemies:
		if e.is_alive() and e.active:
			return true
	return false


func _finish_step(ctx: StepContext) -> void:
	if ctx.ends_turn:
		state.end_turn()
		state.tick_cooldowns()
		state.turn_count += 1
		state.turn_step = 0
		state.turn_start_index = state.history.size()
		state.start_turn()
	else:
		state.turn_step += 1
	state.emit_event(&"step_finished")


func rarity_by_id(id: StringName) -> Rarity:
	for rarity in rarities:
		if rarity != null and rarity.id == id:
			return rarity
	return null


## The colour of the rarity `id`, grey if there is no such rarity.
func rarity_color(id: StringName) -> Color:
	var rarity := rarity_by_id(id)
	return rarity.color if rarity != null else Color(0.5, 0.5, 0.5)

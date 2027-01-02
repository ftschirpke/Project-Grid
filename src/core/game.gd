class_name Game
extends RefCounted
## Entry point of the rules layer: owns the configuration, the run and the
## GameState of its current room, turns a direction input into world steps, and answers preview
## queries. Usable without a scene tree (see tests/run_tests.gd).

const HIGHEST_ROLLED_SEED := 0x7FFFFFFF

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
## The sandbox replaces this and `rarities` with its edited copies.
var weapon_types: Array[WeaponDef] = []
var room_is_fallback := false
var _room_text := ""
## Stop before the enemy phase of each turn until resume_enemy_phase() is
## called. Presentation only: the outcome is identical either way.
var pause_before_enemies := false
## Steps of the current key press still to run (several on slow terrain).
var _queue: Array[StepContext] = []
## Index of the phase the paused step continues with, or -1.
var _paused_at := -1
## The room as the player entered it, for items that restart the room:
## { text, hp, max_hp, loadout (GameState.save_loadout), items }.
var _room_entry: Dictionary = {}


## A non-empty `room_text` is every room of the run (used by tests and the
## sandbox). Otherwise the rooms come from `config.room_source`, or without
## one from `config.room_file`. `tiles` and `enemies` together override the
## content folders (used by the sandbox, which plays its own edited copies).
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
	_room_text = room_text
	if _room_text == "" and config.room_source == null:
		_room_text = FileAccess.get_file_as_string(config.room_file)
	restart()


## Starts a new run in its first room. `state` is a new object afterwards.
func restart() -> void:
	run = RunState.new(config.rules.rooms_per_run)
	run.seed = config.random_seed if config.random_seed != 0 else _rolled_seed()
	_enter_room(null)


## True once the room is won (or cleared and still explored) and nothing is
## left to pick, unless that was the last room of the run.
func can_enter_next_room() -> bool:
	var done := state.status == GameState.Status.WON or (state.exploring and state.status == GameState.Status.PLAYING)
	return done and state.current_choice() == null and not run.is_last_room()


## True once the room is won, by the exit or by beating every enemy, and the
## reward is picked: the player may go back into the room instead of moving
## on, say after stepping onto the exit by mistake.
func can_keep_exploring() -> bool:
	return state.status == GameState.Status.WON and state.current_choice() == null


## Goes back to playing the won room. Enemies left keep fighting; the exit
## (entered again) or next_room() moves on later, and the reward is not
## offered again. Returns false if not possible.
func keep_exploring() -> bool:
	if not can_keep_exploring():
		return false
	state.exploring = true
	state.exit_reached = false
	state.status = GameState.Status.PLAYING
	state.end_reason = ""
	state.emit_event(&"exploring")
	return true


## The main boss the plan puts into the next room of the run, or null. Its
## symbol stands on this room's exit.
func upcoming_main_boss() -> EnemyDef:
	if run.is_last_room():
		return null
	var boss := RoomContext.planned_boss(config, enemy_types, run.room_number + 1, run.seed)
	return boss if boss != null and boss.is_main_boss() else null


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


func _next_room_text() -> String:
	room_is_fallback = false
	if _room_text != "" or config.room_source == null:
		return _room_text
	var boss := RoomContext.planned_boss(config, enemy_types, run.room_number, run.seed)
	if boss != null and boss.chamber != "" and FileAccess.file_exists(boss.chamber):
		return FileAccess.get_file_as_string(boss.chamber)
	var text := config.room_source.make_room(room_context())
	room_is_fallback = config.room_source.last_used_fallback
	if RoomLoader.parse_rows(text).is_empty():
		push_warning("Game: the room source gave no room, using %s" % [config.room_file])
		room_is_fallback = true
		text = FileAccess.get_file_as_string(config.room_file)
	return text


func room_context() -> RoomContext:
	return RoomContext.make(config, tile_types, enemy_types, run.seed, run.room_number, run.is_last_room())


static func _rolled_seed() -> int:
	var roller := RandomNumberGenerator.new()
	roller.randomize()
	return roller.randi_range(1, HIGHEST_ROLLED_SEED)


func _enter_room(previous: GameState) -> void:
	var text := _next_room_text()
	_build_room(text)
	if previous != null:
		state.carry_over_from(previous)
	_room_entry = {
		"text": text,
		"hp": state.player.hp,
		"max_hp": state.player.max_hp,
		"loadout": state.save_loadout(),
		"items": run.items.duplicate(),
	}
	_open_room()


## Rebuilds the room as the player entered it, inventory included, minus
## `used` (the item that restarts it, so it cannot be used again).
func _restart_room(used: ItemDef) -> void:
	_room_entry.items.erase(used)
	_build_room(_room_entry.text)
	state.player.max_hp = _room_entry.max_hp
	state.player.hp = _room_entry.hp
	state.load_loadout(_room_entry.loadout)
	run.items = _room_entry.items.duplicate()
	_open_room()
	state.emit_event(&"room_restarted")


func _build_room(text: String) -> void:
	_queue.clear()
	_paused_at = -1
	state = RoomLoader.build(config, text, tile_types, enemy_types)
	state.idle_rng.seed = room_context().room_seed()
	state.run = run


func _open_room() -> void:
	state.start_room_items()
	state.update_vision()
	state.update_awareness()
	state.reveal_main_boss()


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
	state.resolve_pushes()
	if state.restart_requested:
		_restart_room(item)
		return true
	if config.rules.item_use_costs_a_move:
		_queue.append(StepContext.new())
		_run_queue()
		return true
	# Outside the step pipeline: settle what the item changed by hand.
	state.remove_dead_enemies()
	if state.is_cleared():
		state.win("All enemies defeated")
	state.update_vision()
	state.update_awareness()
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
	var per_turn := moves_per_turn()
	var steps_after := state.turn_step + _step_cost(offset)
	result.ends_turn = steps_after % per_turn == 0
	if config.rules.abilities_only_at_turn_end and not result.ends_turn:
		return result
	# A move that spills over into a later turn (slow terrain) starts that turn.
	var turn_start := state.turn_start_index if steps_after <= per_turn else state.history.size()
	var hypothetical := state.history.duplicate()
	hypothetical.append(offset)
	for m in state.ability_matches(hypothetical, turn_start):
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
	var turn_length := moves_per_turn() if config.rules.abilities_only_at_turn_end else 0
	return PatternMatcher.progress(state.history, ability, state.last_trigger.get(ability.id, -1), turn_start, turn_step, turn_length)


## World steps a move by `offset` takes: more than one onto slow terrain.
## Standing still always takes one.
func _step_cost(offset: Vector2i) -> int:
	if offset == Vector2i.ZERO:
		return 1
	return state.move_cost(state.player, state.player.pos + offset)


## Steps the player takes before the world reacts once.
func moves_per_turn() -> int:
	return maxi(1, config.rules.player_moves_per_turn)


func turn_moves_used() -> int:
	var step_waiting_for_enemy_phase := 1 if is_enemy_phase_pending() else 0
	return mini(state.turn_step + step_waiting_for_enemy_phase, moves_per_turn())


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
		ctx.ends_turn = state.turn_step + 1 >= moves_per_turn()
		state.begin_step()
	for i in range(from, phases.size()):
		if state.status != GameState.Status.PLAYING:
			break
		var phase := phases[i]
		if phase == null or (phase.turn_end_only and not ctx.ends_turn):
			continue
		if i != from and phase.opens_enemy_phase and _should_pause():
			_paused_at = i
			state.emit_event(&"enemy_phase_pending")
			return false
		phase.run(state, ctx)
	_finish_step(ctx)
	return true


## Pause only when something will visibly act, so empty turns stay instant.
func _should_pause() -> bool:
	if not pause_before_enemies:
		return false
	if not state.projectiles.is_empty():
		return true
	for e in state.enemies:
		if not e.is_alive():
			continue
		var idles_in_view := e.def != null and e.def.idle != null and state.is_visible(e.pos)
		if e.alerted or idles_in_view:
			return true
	return false


func _finish_step(ctx: StepContext) -> void:
	if ctx.ends_turn:
		state.tick_cooldowns()
		state.turn_count += 1
		state.turn_step = 0
		state.turn_start_index = state.history.size()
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

extends "res://tests/rules_test.gd"

# --- pattern system ----------------------------------------------------------

func test_clockwise_circle_fires_lstrike_every_second_move() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	var fired := record_abilities(game)
	moves(game, "URDLURDL")
	for move in [1, 3, 5, 7]:
		eq(fired.get(move), null, "nothing on move %d" % move)
	for move in [2, 4, 6, 8]:
		eq(fired.get(move), ["L-Strike"], "L-strike on move %d, never the loop" % move)


func test_counter_clockwise_circle_fires_loop_every_fourth_move() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	var fired := record_abilities(game)
	moves(game, "ULDRULDR")
	eq(fired.size(), 2, "only two triggers, no L-strike")
	eq(fired.get(4), ["Loop"], "loop on move 4")
	eq(fired.get(8), ["Loop"], "loop on move 8")


func test_different_abilities_overlap_in_list_order() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	var turn := AbilityDef.new()
	turn.id = &"turn"
	turn.display_name = "Turn"
	turn.sequence = pat([D, R])
	game.state.loadout.learn(turn)
	var fired := record_abilities(game)
	moves(game, "ULDR")
	eq(fired.get(4), ["Loop", "Turn"], "one move completes both, resolved in list order")


func test_lstrike_stuns_around_and_damages_in_front() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	var ability := game.state.loadout.find_ability(&"l_strike")
	var end := Vector2i(2, 2) # after U, R from (1,3); facing right
	var damage: Array = game.state.effect_tiles(ability, end, 0, ability.effects[0])
	damage.sort()
	eq(damage, [Vector2i(3, 2), Vector2i(4, 1), Vector2i(4, 2), Vector2i(4, 3)], "damage cone in front")
	var stun := game.state.effect_tiles(ability, end, 0, ability.effects[1])
	eq(stun.size(), 8, "stun on the 8 tiles around the player")
	check(not stun.has(end), "not on the player's own tile")
	check(stun.has(Vector2i(1, 1)) and stun.has(Vector2i(3, 3)), "includes diagonals")
	var fired := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"ability_fired":
			fired.append_array(data.tiles))
	moves(game, "UR")
	eq(fired.size(), 11, "flash covers both areas (they share one tile)")


func test_area_rotates_with_pattern() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	var ability := game.state.loadout.find_ability(&"l_strike")
	# L, U from (1,3) ends on (0,2) facing up: three quarter turns.
	var damage: Array = game.state.effect_tiles(ability, Vector2i(0, 2), 3, ability.effects[0])
	damage.sort()
	eq(damage, [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0)], "cone points up, clipped at the room edge")
	eq(game.preview(L).hits.size(), 0, "first move fires nothing")
	moves(game, "L")
	eq(game.preview(U).hits[0].tiles.size(), 7, "preview shows ring plus cone, clipped")


func test_non_rotatable_ability() -> void:
	var ability := AbilityDef.new()
	ability.id = &"fixed"
	ability.sequence = pat([U, R])
	ability.rotatable = false
	var list: Array[AbilityDef] = [ability]
	var canonical := hist([U, R])
	var rotated := hist([R, D])
	eq(PatternMatcher.find_matches(canonical, list, {}).size(), 1, "canonical matches")
	eq(PatternMatcher.find_matches(rotated, list, {}).size(), 0, "rotation rejected")
	ability.rotatable = true
	var m := PatternMatcher.find_matches(rotated, list, {})
	eq(m.size(), 1, "rotation accepted when rotatable")
	eq(m[0].rotation, 1, "one quarter turn")


func test_preview_matches_what_happens() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	moves(game, "U")
	var p := game.preview(R)
	eq(p.valid, true, "right is valid")
	eq(p.hits.size(), 1, "right would fire one ability")
	eq(p.hits[0].ability.id, &"l_strike", "it is the L-strike")
	eq(game.preview(L).hits.size(), 0, "left (counter-clockwise) fires nothing")
	eq(game.state.history.moves.size(), 1, "preview does not touch the history")


# --- mirroring ---------------------------------------------------------------

func test_mirrorable_pattern_matches_its_mirror_image() -> void:
	var ability := AbilityDef.new()
	ability.id = &"hook"
	ability.sequence = pat([U, R])
	ability.area = [Vector2i(1, 0)] as Array[Vector2i] # one tile further right
	var list: Array[AbilityDef] = [ability]
	var mirror := hist([U, L])
	var mirror_rotated := hist([R, U]) # mirror image, one quarter turn
	eq(PatternMatcher.find_matches(mirror, list, {}).size(), 0, "not mirrored by default")
	ability.mirrorable = true
	var m := PatternMatcher.find_matches(mirror, list, {})
	eq(m.size(), 1, "mirror image matches")
	eq(m[0].mirrored, true, "flagged as mirrored")
	eq(m[0].rotation, 0, "no rotation needed")
	eq(ability.area_tiles(Vector2i(5, 5), 0, null, true), [Vector2i(4, 5)], "area flips to the left")
	var as_written := hist([U, R])
	eq(PatternMatcher.find_matches(as_written, list, {})[0].mirrored, false, "the pattern as written is not mirrored")
	m = PatternMatcher.find_matches(mirror_rotated, list, {})
	eq(m.size(), 1, "mirror image matches rotated")
	eq([m[0].mirrored, m[0].rotation], [true, 1], "mirrored, one quarter turn")
	eq(ability.area_tiles(Vector2i(5, 5), 1, null, true), [Vector2i(5, 4)], "area flips, then rotates")
	ability.rotatable = false
	eq(PatternMatcher.find_matches(mirror_rotated, list, {}).size(), 0, "mirroring alone does not rotate")
	eq(PatternMatcher.find_matches(mirror, list, {}).size(), 1, "but still mirrors")


func test_mirrored_ability_hits_the_mirrored_tiles() -> void:
	var game := make("""
.....
c....
.....
.P...
.....
""", NO_KILL_WIN)
	var hook := AbilityDef.new()
	hook.id = &"hook"
	hook.sequence = pat([U, L])
	hook.mirrorable = true
	hook.area = [Vector2i(0, 1)] as Array[Vector2i]
	var damage := DamageEffect.new()
	damage.amount = 1
	hook.effects = [damage] as Array[AbilityEffect]
	var list: Array[AbilityDef] = [hook]
	arm(game, list)
	# U, R is the mirror image of U, L. Canonical ends on (0,2) and hits (0,1).
	moves(game, "U")
	eq(game.preview(R).hits[0].tiles, [Vector2i(2, 1)], "preview of the mirrored move")
	eq(game.preview(L).hits[0].tiles, [Vector2i(0, 1)], "preview of the move as written")
	moves(game, "L")
	eq(game.state.enemies[0].hp, 1, "the pattern as written hits the chaser")


# --- pattern progress --------------------------------------------------------

func test_progress_counts_the_walked_start_of_a_pattern() -> void:
	var ability := AbilityDef.new()
	ability.id = &"long"
	ability.sequence = pat([U, U, R, R])
	# Turns of two moves; the pattern is longer than a turn.
	var none := hist([])
	eq(PatternMatcher.progress(none, ability, -1, 0, 0, 2), 0, "nothing walked")
	var one := hist([L])
	eq(PatternMatcher.progress(one, ability, -1, 0, 1, 2), 1, "any first move starts a rotatable pattern")
	eq(PatternMatcher.progress(one, ability, -1, 1, 0, 1), 1, "also with one move per turn")
	eq(PatternMatcher.progress(one, ability, -1, 0, 1, 3), 0, "but not if it could not end on a turn end")
	var two := hist([L, L])
	eq(PatternMatcher.progress(two, ability, -1, 2, 0, 2), 2, "two moves, rotated")
	var three := hist([L, L, U])
	eq(PatternMatcher.progress(three, ability, -1, 2, 1, 2), 3, "three moves")
	var broken := hist([L, L, D])
	eq(PatternMatcher.progress(broken, ability, -1, 2, 1, 2), 1, "a wrong move starts over with itself")
	eq(PatternMatcher.progress(two, ability, 0, 2, 0, 2), 0, "moves of the previous trigger do not count")
	var mirror := hist([U, U, L])
	eq(PatternMatcher.progress(mirror, ability, -1, 2, 1, 2), 1, "not mirrored by default: only the last move counts")
	ability.mirrorable = true
	eq(PatternMatcher.progress(mirror, ability, -1, 2, 1, 2), 3, "mirror image counts when mirrorable")
	ability.rotatable = false
	ability.mirrorable = false
	eq(PatternMatcher.progress(two, ability, -1, 2, 0, 2), 0, "no rotation when not rotatable")


func test_progress_of_a_short_pattern_stays_inside_the_turn() -> void:
	var ability := AbilityDef.new()
	ability.id = &"short"
	ability.sequence = pat([U, R])
	var first := hist([U])
	eq(PatternMatcher.progress(first, ability, -1, 0, 1, 2), 1, "first move of the turn")
	var second := hist([D, U])
	eq(PatternMatcher.progress(second, ability, -1, 2, 0, 2), 0, "last move of a turn cannot start it")


func test_game_reports_progress_and_resets_after_the_trigger() -> void:
	var game := make("""
.....
.....
.....
.P...
.....
""", NO_KILL_WIN)
	var hook := AbilityDef.new()
	hook.id = &"hook"
	hook.sequence = pat([U, L])
	var list: Array[AbilityDef] = [hook]
	arm(game, list)
	eq(game.state.history.progress(game.state.loadout.abilities[0]), 0, "nothing yet")
	moves(game, "U")
	eq(game.state.history.progress(game.state.loadout.abilities[0]), 1, "one move walked")
	moves(game, "L")
	eq(game.state.history.progress(game.state.loadout.abilities[0]), 0, "starts over after firing")
	moves(game, "R")
	eq(game.state.history.progress(game.state.loadout.abilities[0]), 1, "rotated start")
	moves(game, "R")
	eq(game.state.history.progress(game.state.loadout.abilities[0]), 1, "the turn boundary does not reset it")

	var rules := NO_KILL_WIN.duplicate()
	rules["abilities_only_at_turn_end"] = true
	var strict := make(OPEN_ROOM, rules)
	arm(strict, list)
	moves(strict, "U")
	eq(strict.state.history.progress(strict.state.loadout.abilities[0]), 1, "turn-end rule: first move of the turn counts")
	moves(strict, "U")
	eq(strict.state.history.progress(strict.state.loadout.abilities[0]), 0, "turn-end rule: the last move of a turn cannot start it")


# --- own content -------------------------------------------------------------

const BOTH_PAUSE_MODES: Array[bool] = [false, true]
const CAGED_ENEMY_ROOM := """
P..~..#c#
.~~...###
...~.....
.#..~....
~....~...
"""


func probe(id: StringName, sequence: Array[Vector2i], effects: Array[AbilityEffect] = []) -> AbilityDef:
	var ability := AbilityDef.new()
	ability.id = id
	ability.display_name = id
	ability.sequence = sequence
	ability.area = [Vector2i(0, 1)] as Array[Vector2i]
	ability.effects = effects
	return ability


## One weapon with `abilities`, one class with the moves `move_ids`, no
## rewards, and a room that is not won by killing everything.
func play(room: String, abilities: Array[AbilityDef], overrides: Dictionary = {}, move_ids: Array[String] = ["step"]) -> Game:
	var weapon := WeaponDef.new()
	weapon.abilities = abilities
	var walker := ClassDef.new()
	for id in move_ids:
		walker.moves.append(load("res://data/moves/%s.tres" % id) as MoveDef)
	var cfg: GameConfig = _base.duplicate()
	cfg.random_seed = 1
	cfg.rewards = null
	cfg.player = _base.player.duplicate()
	cfg.player.weapons = [weapon] as Array[WeaponDef]
	cfg.player.classes = [walker] as Array[ClassDef]
	cfg.rules = _base.rules.duplicate()
	cfg.rules.win_on_all_enemies_dead = false
	for key in overrides:
		cfg.rules.set(key, overrides[key])
	return build_game(cfg, room)


## Ability id -> numbers of the moves it fired on.
func firing_moves(game: Game) -> Dictionary:
	var out := {}
	for ability in game.state.loadout.abilities:
		out[ability.id] = []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"ability_fired":
			out[data.ability.id].append(game.state.history.moves.size()))
	return out


func turns_of(moves_per_turn: int, only_at_turn_end: bool) -> Dictionary:
	return {"player_moves_per_turn": moves_per_turn, "abilities_only_at_turn_end": only_at_turn_end}


# --- turns and patterns ------------------------------------------------------

func check_firing(room: String, walk: String, rules: Dictionary, pair: Array, triple: Array) -> void:
	var game := play(room, [probe(&"pair", pat([U, U])), probe(&"triple", pat([U, U, U]))], rules)
	var fired := firing_moves(game)
	moves(game, walk)
	eq(fired, {&"pair": pair, &"triple": triple}, "%s in %s with %s" % [walk, room.strip_edges(), rules])


func test_straight_walk_fires_on_any_move_without_reusing_moves() -> void:
	for per_turn in [1, 2, 3]:
		check_firing("P........", "RRRRRRRR", turns_of(per_turn, false), [2, 4, 6, 8], [3, 6])
		check_firing("P.......\n........", "DRRRRRRR", turns_of(per_turn, false), [3, 5, 7], [4, 7])


func test_turn_end_switch_waits_for_the_last_move_of_a_turn() -> void:
	check_firing("P........", "RRRRRRRR", turns_of(1, true), [2, 4, 6, 8], [3, 6])
	check_firing("P........", "RRRRRRRR", turns_of(2, true), [2, 4, 6, 8], [4, 8])
	check_firing("P........", "RRRRRRRR", turns_of(3, true), [3, 6], [3, 6])


func test_turn_end_switch_keeps_short_patterns_in_one_turn_and_lets_long_ones_span() -> void:
	var room := "P.......\n........"
	check_firing(room, "DRRRRRRR", turns_of(1, true), [3, 5, 7], [4, 7])
	check_firing(room, "DRRRRRRR", turns_of(2, true), [4, 6, 8], [4, 8])
	check_firing(room, "DRRRRRRR", turns_of(3, true), [3, 6], [6])


func test_slow_terrain_shifts_turn_ends_but_not_patterns() -> void:
	for room: String in ["P.~.....", "P~......"]:
		check_firing(room, "RRRRRRR", turns_of(1, false), [2, 4, 6], [3, 6])
		check_firing(room, "RRRRRRR", turns_of(2, false), [2, 4, 6], [3, 6])
		check_firing(room, "RRRRRRR", turns_of(1, true), [2, 4, 6], [3, 6])
		check_firing(room, "RRRRRRR", turns_of(2, true), [3, 5, 7], [3, 7])


func progress_along(walk: String, pattern: Array, rules: Dictionary) -> Array:
	var game := play("P........", [probe(&"probe", pat(pattern))], rules)
	var out := []
	for step in walk:
		moves(game, step)
		out.append(game.state.history.progress(game.state.loadout.find_ability(&"probe")))
	return out


func test_progress_starts_over_after_firing_and_skips_starts_that_cannot_fire() -> void:
	eq(progress_along("RRRRRRRR", [U, U, U], turns_of(2, false)), [1, 2, 0, 1, 2, 0, 1, 2], "any move can complete it")
	eq(progress_along("RRRRRRRR", [U, U, U], turns_of(2, true)), [0, 1, 2, 0, 0, 1, 2, 0], "only starts that end with a turn count")
	eq(progress_along("RRRRRR", [U, U, U], turns_of(3, true)), [1, 2, 0, 1, 2, 0], "a pattern as long as the turn")
	eq(progress_along("RRRRRR", [U, U], turns_of(3, true)), [0, 1, 0, 0, 1, 0], "a pattern shorter than the turn")


# --- preview equals outcome --------------------------------------------------

func hit_list(ability: AbilityDef, tiles: Array) -> Array:
	var sorted := tiles.duplicate()
	sorted.sort()
	return [ability.id, sorted]


## Walks `count` moves. Before each one every offset is previewed; afterwards
## the previewed result of the move made is compared with what it did.
func walk_and_compare(game: Game, count: int) -> Dictionary:
	var offsets: Array[Vector2i] = []
	for y in range(-2, 3):
		for x in range(-2, 3):
			offsets.append(Vector2i(x, y))
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var out := {"outcomes": [], "mismatches": [], "fired": 0, "wades": 0, "pauses": 0}
	var last := Vector2i.ZERO
	for i in count:
		game.state.alert(game.state.enemies[0])
		var previews := {}
		for offset in offsets:
			var preview := game.preview_offset(offset)
			if preview.valid:
				previews[offset] = preview
			elif game.try_offset(offset):
				out.mismatches.append("move %d: %s is previewed as invalid but passes time" % [i, offset])
		var keeps_direction: bool = previews.has(last) and random.randf() < 0.5
		var offset: Vector2i = last if keeps_direction else previews.keys()[random.randi_range(0, previews.size() - 1)]
		last = offset
		var preview: Dictionary = previews[offset]
		var predicted := [preview.target, preview.ends_turn, preview.hits.map(func(hit: Dictionary) -> Array: return hit_list(hit.ability, hit.tiles))]
		var hits := []
		var listen := func(type: StringName, data: Dictionary) -> void:
			if type == &"ability_fired":
				hits.append(hit_list(data.ability, data.tiles))
		var steps_before := game.state.step_count
		game.state.event.connect(listen)
		game.try_offset(offset)
		while game.is_enemy_phase_pending():
			out.pauses += 1
			var moves_made := game.state.history.moves.size()
			var pending_progress := game.state.loadout.abilities.map(game.state.history.progress)
			game.resume_enemy_phase()
			if game.state.history.moves.size() == moves_made and game.state.loadout.abilities.map(game.state.history.progress) != pending_progress:
				out.mismatches.append("move %d: progress changes with the enemy phase" % i)
		game.state.event.disconnect(listen)
		var outcome := [game.state.player.pos, game.state.history.turn_step == 0, hits]
		if outcome != predicted:
			out.mismatches.append("move %d by %s: previewed %s, got %s" % [i, offset, predicted, outcome])
		out.outcomes.append(outcome)
		out.fired += hits.size()
		out.wades += int(game.state.step_count - steps_before > 1)
	return out


func test_preview_equals_outcome_on_long_walks() -> void:
	var corner := probe(&"corner", pat([U, R]))
	corner.mirrorable = true
	corner.area = [Vector2i(1, 0), Vector2i(2, 1)] as Array[Vector2i]
	var fixed := probe(&"fixed", pat([R]))
	fixed.rotatable = false
	var abilities: Array[AbilityDef] = [probe(&"pair", pat([U, U])), corner, probe(&"triple", pat([U, U, U])), fixed]
	for per_turn in [1, 2, 3]:
		for only_at_turn_end: bool in [false, true]:
			var rules := turns_of(per_turn, only_at_turn_end)
			var walks := []
			for pause in BOTH_PAUSE_MODES:
				var game := play(CAGED_ENEMY_ROOM, abilities, rules, ["step", "stay", "diagonal", "knight"])
				game.pause_before_enemies = pause
				var walk := walk_and_compare(game, 120)
				eq(walk.mismatches, [], "preview equals outcome with %s, pause %s" % [rules, pause])
				check(walk.fired > 5 and walk.wades > 5, "the walk fires abilities and wades with %s" % rules)
				eq(walk.pauses > 0, pause, "the enemy phase is pending only with the pause")
				walks.append(walk.outcomes)
			eq(walks[1], walks[0], "the pause changes no outcome with %s" % rules)


# --- what does not touch the pattern -----------------------------------------

func test_rejected_input_does_not_break_a_pattern() -> void:
	var game := play("P...", [probe(&"pair", pat([U, U]))])
	var fired := firing_moves(game)
	moves(game, "RUDR")
	eq(fired, {&"pair": [2]}, "the walls bumped into in between do not count")


func test_item_use_neither_completes_nor_breaks_a_pattern() -> void:
	for costs_a_move: bool in [false, true]:
		var game := play("P...", [probe(&"pair", pat([U, U]))], {"item_use_costs_a_move": costs_a_move})
		var fired := firing_moves(game)
		var tonic := usable(ItemDef.Kind.CONSUMABLE, ItemEffect.new())
		game.state.gain_item(tonic)
		moves(game, "R")
		eq(game.use_item(tonic), true, "item used")
		eq(fired, {&"pair": []}, "nothing fires on the item")
		moves(game, "R")
		eq(fired, {&"pair": [2]}, "the pattern goes on, item costs a move: %s" % costs_a_move)


func test_patterns_start_over_in_the_next_room_and_run() -> void:
	var game := play("P.E", [probe(&"pair", pat([U, U])), probe(&"triple", pat([U, U, U]))])
	for room in ["first room", "second room", "new run"]:
		var fired := firing_moves(game)
		moves(game, "RR")
		eq(fired, {&"pair": [2], &"triple": []}, "%s: only moves made here count" % room)
		if room == "first room":
			eq(game.next_room(), true, "next room entered")
		else:
			game.restart()

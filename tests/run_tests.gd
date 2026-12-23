extends SceneTree
## Headless rules tests. Run from the project folder with:
##   godot --headless --path . --script res://tests/run_tests.gd
## (run `godot --headless --path . --import` once first if classes are new)

const U := Grid.Dir.UP
const R := Grid.Dir.RIGHT
const D := Grid.Dir.DOWN
const L := Grid.Dir.LEFT

var _base: GameConfig
var _failures := 0
var _checks := 0
var _current := ""


func _init() -> void:
	_base = load("res://data/game.tres")
	for method in get_method_list():
		var method_name: String = method.name
		if method_name.begins_with("test_"):
			_current = method_name
			call(method_name)
	print("\n%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


# --- helpers -----------------------------------------------------------------

func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL  %s: %s" % [_current, what])


func eq(actual: Variant, expected: Variant, what: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [what, expected, actual])


## Game on an inline room, with optional rule overrides.
func make(room: String, overrides: Dictionary = {}) -> Game:
	var cfg: GameConfig = _base.duplicate()
	cfg.rules = _base.rules.duplicate()
	cfg.random_seed = 1
	for key in overrides:
		cfg.rules.set(key, overrides[key])
	return Game.new(cfg, room)


## One move per turn and the original L-strike and loop: the engine tests
## below were written for that setup and still cover the shared mechanics.
func classic(room: String, overrides: Dictionary = {}) -> Game:
	var o := overrides.duplicate()
	o["player_moves_per_turn"] = 1
	var game := make(room, o)
	var list: Array[AbilityDef] = []
	for path in ["res://data/abilities/l_strike.tres", "res://data/abilities/loop.tres"]:
		list.append((load(path) as AbilityDef).instantiate())
	game.state.abilities = list
	return game


## Directions as an ability pattern (offsets as in the data files, y up).
func pat(dirs: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir: int in dirs:
		out.append(Grid.design_to_grid(Grid.vec(dir)))
	return out


## Directions as a move history (grid offsets, y down).
func hist(dirs: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir: int in dirs:
		out.append(Grid.vec(dir))
	return out


func moves(game: Game, sequence: String) -> void:
	for c in sequence:
		game.try_move("URDL".find(c))


## Records ability names per history length, e.g. {2: ["L-Strike"]}.
func record_abilities(game: Game) -> Dictionary:
	var fired := {}
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"ability_fired":
			var key := game.state.history.size()
			if not fired.has(key):
				fired[key] = []
			fired[key].append(data.ability.display_name))
	return fired


const OPEN_ROOM := """
.....
.....
.....
.P...
.....
"""
const NO_KILL_WIN := {"win_on_all_enemies_dead": false}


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
	game.state.abilities.append(turn)
	var fired := record_abilities(game)
	moves(game, "ULDR")
	eq(fired.get(4), ["Loop", "Turn"], "one move completes both, resolved in list order")


func test_lstrike_stuns_around_and_damages_in_front() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	var ability := game.state.find_ability(&"l_strike")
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
	var ability := game.state.find_ability(&"l_strike")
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
	eq(game.state.history.size(), 1, "preview does not touch the history")


# --- two-move turns and spear attacks ---------------------------------------

const ROW_ROOM := """
........
........
........
"""


func test_enemies_act_once_per_two_moves() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	var chaser := game.state.enemies[0]
	chaser.active = true
	moves(game, "R")
	eq(chaser.pos, Vector2i(7, 2), "first move: the world waits")
	eq(game.state.turn_step, 1, "one move into the turn")
	moves(game, "D")
	check(chaser.pos != Vector2i(7, 2), "second move: enemies act")
	eq(game.state.turn_count, 1, "one turn completed")
	eq(game.state.turn_step, 0, "next turn starts")


func test_spear_throw_hits_three_tiles_ahead() -> void:
	var game := make("P...sss", NO_KILL_WIN)
	for e in game.state.enemies:
		e.stun = 99
	var fired := record_abilities(game)
	moves(game, "RR") # ends on (2,0) facing right
	eq(fired.get(2), ["Spear Throw"], "two moves in one direction")
	var hp: Array = game.state.enemies.map(func(e: Unit) -> int: return e.hp)
	eq(hp, [1, 1, 2], "tiles 1 to 3 ahead take 1 damage, the 4th is untouched")


func test_spear_thrust_back_and_forth() -> void:
	var game := make("..P.c..")
	game.state.enemies[0].stun = 99
	var fired := record_abilities(game)
	moves(game, "LR") # back on (2,0), the second move faces right
	eq(fired.get(2), ["Spear Thrust"], "step and step back")
	eq(game.state.enemies.size(), 0, "2 damage two tiles ahead kills a chaser")
	eq(game.state.status, GameState.Status.WON, "all enemies dead wins")

	var reverse := make("c.P....", NO_KILL_WIN)
	reverse.state.enemies[0].stun = 99
	moves(reverse, "RL")
	eq(reverse.state.enemies.size(), 0, "right then left strikes to the left")


func test_spear_attacks_rotate() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	var throw := game.state.find_ability(&"spear_throw")
	var tiles: Array = game.state.effect_tiles(throw, Vector2i(4, 1), 1)
	tiles.sort()
	eq(tiles, [Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1)], "throw facing right")
	var thrust := game.state.find_ability(&"spear_thrust")
	tiles = game.state.effect_tiles(thrust, Vector2i(4, 1), 2)
	tiles.sort()
	eq(tiles, [Vector2i(4, 2)], "thrust facing down, clipped at the room edge")


func test_patterns_cross_the_turn_boundary() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	game.state.player.pos = Vector2i(0, 1)
	var fired := record_abilities(game)
	moves(game, "UR")
	eq(fired.size(), 0, "a corner fires nothing")
	eq(game.preview(R).ends_turn, false, "the next move is the first of a turn")
	eq(game.preview(R).hits[0].ability.id, &"spear_throw", "and the preview shows the throw")
	eq(game.ability_progress(game.state.find_ability(&"spear_throw")), 1, "one move of the throw is walked")
	moves(game, "R") # R, R straddles the two turns
	eq(fired.get(3), ["Spear Throw"], "started in one turn, finished in the next")
	eq(game.state.turn_step, 1, "mid-turn: the enemies have not acted")
	eq(game.preview(R).hits.size(), 0, "a third step cannot reuse the throw's moves")
	eq(game.preview(L).hits[0].ability.id, &"spear_thrust", "but another ability can share its last move")


func test_turn_end_switch_keeps_patterns_inside_the_turn() -> void:
	var rules := NO_KILL_WIN.duplicate()
	rules["abilities_only_at_turn_end"] = true
	var game := make(ROW_ROOM, rules)
	game.state.player.pos = Vector2i(0, 1)
	eq(game.preview(R).hits.size(), 0, "the first move of a turn previews nothing")
	var fired := record_abilities(game)
	moves(game, "URRD") # R, R straddles the two turns
	eq(fired.size(), 0, "no spear throw across turns")
	moves(game, "LR") # U-turn inside one turn
	eq(fired.get(6), ["Spear Thrust"], "inside a turn it fires")


func test_turning_a_corner_fires_nothing() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	var fired := record_abilities(game)
	moves(game, "DRUR") # two corners
	eq(fired.size(), 0, "a corner is pure movement")


func test_preview_in_two_move_turns() -> void:
	var game := make(ROW_ROOM, NO_KILL_WIN)
	game.state.player.pos = Vector2i(3, 1)
	var first := game.preview(R)
	eq(first.ends_turn, false, "first move does not end the turn")
	eq(first.hits.size(), 0, "so it fires nothing")
	moves(game, "R")
	eq(game.preview(R).hits[0].ability.id, &"spear_throw", "same direction: throw")
	eq(game.preview(L).hits[0].ability.id, &"spear_thrust", "back again: thrust")
	eq(game.preview(U).hits.size(), 0, "corner: nothing")
	eq(game.preview(U).ends_turn, true, "but it ends the turn")


func test_chaser_steps_then_strikes_ahead() -> void:
	var game := make("P.c\n...", NO_KILL_WIN)
	var chaser := game.state.enemies[0]
	chaser.active = true
	moves(game, "DU") # thrust points up and misses; player back on (0,0)
	eq(chaser.pos, Vector2i(1, 0), "chaser stepped once")
	eq(game.state.player.hp, 2, "and struck the tile ahead: 1 damage")
	moves(game, "DU")
	eq(chaser.pos, Vector2i(1, 0), "adjacent: attacks without stepping")
	eq(game.state.player.hp, 1, "1 damage")


func test_chaser_strike_only_in_walking_direction() -> void:
	var game := make("P..\n...\n..c", NO_KILL_WIN)
	var chaser := game.state.enemies[0]
	chaser.active = true
	game.state.player.pos = Vector2i(1, 0)
	moves(game, "LR") # chaser walks one step, the player is not straight ahead
	eq(Grid.manhattan(chaser.pos, Vector2i(1, 0)), 2, "chaser moved one tile closer")
	eq(game.state.player.hp, 3, "no strike around a corner")


func test_hazard_only_counts_at_turn_end() -> void:
	var through := make("P^..", NO_KILL_WIN)
	moves(through, "RR")
	eq(through.state.player.hp, 3, "passing over a hazard mid-turn is safe")
	var stay := make("P.^.", NO_KILL_WIN)
	moves(stay, "RR")
	eq(stay.state.player.hp, 2, "ending the turn on it hurts")


func test_walking_into_a_projectile_hits() -> void:
	var game := make("P....", NO_KILL_WIN)
	game.state.spawn_projectile(Vector2i(1, 0), R, 1, 1)
	moves(game, "R")
	eq(game.state.player.hp, 2, "hit on entering its tile, mid-turn")
	eq(game.state.projectiles.size(), 0, "projectile destroyed")


# --- separate enemy phase (view toggle) --------------------------------------

func test_enemy_phase_pauses_and_resumes() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	var chaser := game.state.enemies[0]
	chaser.active = true
	moves(game, "R")
	eq(game.is_enemy_phase_pending(), false, "no pause after the first move")
	moves(game, "D")
	eq(game.is_enemy_phase_pending(), true, "paused after the second move")
	eq(game.state.player.pos, Vector2i(1, 1), "the player's moves are done")
	eq(chaser.pos, Vector2i(7, 2), "enemies have not acted yet")
	eq(game.try_move(R), false, "no input while the enemy phase is pending")
	eq(game.resume_enemy_phase(), true, "resumed")
	check(chaser.pos != Vector2i(7, 2), "enemies acted")
	eq(game.is_enemy_phase_pending(), false, "nothing pending afterwards")
	eq(game.state.turn_count, 1, "turn completed")
	eq(game.resume_enemy_phase(), false, "nothing to resume")


func test_enemy_phase_skipped_when_nothing_acts() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	moves(game, "RD")
	eq(game.is_enemy_phase_pending(), false, "idle enemies: no pause")


func test_enemy_phase_pause_does_not_change_the_outcome() -> void:
	var room := "P....\n.....\n..c.s\n....."
	var results := []
	for pause in [false, true]:
		var game := make(room, NO_KILL_WIN)
		game.pause_before_enemies = pause
		for e in game.state.enemies:
			e.active = true
		for c in "RRDULRDD":
			game.try_move("URDL".find(c))
			while game.is_enemy_phase_pending():
				game.resume_enemy_phase()
		var enemies: Array = game.state.enemies.map(func(e: Unit) -> Array: return [e.pos, e.hp])
		results.append([game.state.player.pos, game.state.player.hp, enemies, game.state.projectiles.size(), game.state.turn_count])
	eq(results[1], results[0], "same board with and without the pause")


func test_enemy_phase_pause_inside_slow_terrain() -> void:
	var game := make("P~..\n....\n...c", NO_KILL_WIN)
	game.pause_before_enemies = true
	game.state.enemies[0].active = true
	moves(game, "D") # first move of the turn
	moves(game, "U") # second move ends the turn
	eq(game.is_enemy_phase_pending(), true, "paused")
	game.resume_enemy_phase()
	moves(game, "R") # wading takes both steps of the next turn; the second ends it
	eq(game.is_enemy_phase_pending(), true, "paused on the wading move's second step")
	eq(game.state.player.pos, Vector2i(1, 0), "player arrived in the slow tile")
	game.resume_enemy_phase()
	eq(game.state.reserved_tile, GameState.NO_TILE, "reservation released afterwards")


func test_restart_clears_pending_enemy_phase() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	game.state.enemies[0].active = true
	moves(game, "RD")
	game.restart()
	eq(game.is_enemy_phase_pending(), false, "restart drops the pause")
	eq(game.try_move(R), true, "input works again")


# --- movement and time -------------------------------------------------------

func test_invalid_move_costs_nothing() -> void:
	var game := classic("P.\n..", NO_KILL_WIN)
	eq(game.try_move(U), false, "off-grid move rejected")
	eq(game.try_move(L), false, "off-grid move rejected")
	eq(game.state.step_count, 0, "no step passed")
	eq(game.state.history.size(), 0, "history untouched")
	var walled := classic("P#\n..", NO_KILL_WIN)
	eq(walled.try_move(R), false, "wall rejected")
	eq(walled.state.step_count, 0, "no step passed")


func test_move_into_enemy_is_invalid_by_default() -> void:
	var game := classic("Pc\n..")
	game.state.enemies[0].stun = 99
	eq(game.try_move(R), false, "enemy tile rejected")
	eq(game.state.step_count, 0, "no step passed")


func test_boxed_in_passes_turn_and_chaser_attacks() -> void:
	var game := classic("P..c")
	moves(game, "R") # chaser steps next to the player and strikes ahead
	eq(game.state.enemies[0].pos, Vector2i(2, 0), "chaser approached")
	eq(game.state.player.hp, 2, "struck right after its step")
	moves(game, "L") # chaser follows and strikes again; player is now boxed in
	eq(game.state.player.hp, 1, "moving away one tile is not enough")
	eq(game.try_move(R), true, "boxed in: key press passes the turn")
	eq(game.state.history.size(), 2, "passed turn is not in the history")
	eq(game.state.status, GameState.Status.LOST, "adjacent chaser attacks, lost at zero health")


func test_boxed_in_lose_variant() -> void:
	var game := classic("P..c", {"boxed_in": GameRules.BoxedIn.LOSE})
	moves(game, "RLR")
	eq(game.state.status, GameState.Status.LOST, "boxed in counts as a loss")


# --- combat ------------------------------------------------------------------

func test_loop_kills_chaser_and_wins() -> void:
	var game := classic("....\n....\n.Pc.\n....")
	game.state.enemies[0].stun = 99
	moves(game, "ULDR") # ends where it started, facing right at the chaser
	eq(game.state.enemies.size(), 0, "chaser removed")
	eq(game.state.status, GameState.Status.WON, "all enemies dead wins")


func test_lstrike_damages_and_stuns() -> void:
	var game := classic("...s.\n..s..\nP....\n.....")
	var beside := game.state.enemies[0] if game.state.enemies[0].pos == Vector2i(2, 1) else game.state.enemies[1]
	var far := game.state.enemies[0] if beside == game.state.enemies[1] else game.state.enemies[1]
	beside.stun = 1 # keep it from firing on the first step
	far.active = false
	moves(game, "UR") # ends on (1,1) facing right
	eq(beside.hp, 1, "directly in front: 1 damage")
	eq(beside.stun, 0, "and stunned (consumed by the skipped action)")
	eq(far.hp, 1, "tip of the cone: 1 damage")
	eq(game.state.projectiles.size(), 0, "stunned shooter did not fire")


func test_stunned_enemy_skips_one_action() -> void:
	var game := classic("P...\n....\n....\n...c")
	var chaser := game.state.enemies[0]
	chaser.active = true
	chaser.stun = 1
	moves(game, "R")
	eq(chaser.pos, Vector2i(3, 3), "skipped its action")
	moves(game, "L")
	check(chaser.pos != Vector2i(3, 3), "acts again afterwards")


func test_shooter_fires_stepping_projectile() -> void:
	var game := classic(".P.....s", NO_KILL_WIN)
	game.state.enemies[0].active = true
	moves(game, "L")
	eq(game.state.projectiles.size(), 1, "fired when lined up")
	eq(game.state.projectiles[0].pos, Vector2i(6, 0), "projectile advanced one tile")
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "fire interval respected")
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "fire interval respected")
	eq(game.state.player.hp, 3, "not hit yet")
	moves(game, "R") # player (3,0), first projectile enters the tile
	eq(game.state.player.hp, 2, "projectile hit")
	eq(game.state.projectiles.size(), 1, "old projectile gone, new one fired after 3 steps")


func test_projectile_swap_hits_and_sidestep_dodges() -> void:
	var swap := classic(".P....", NO_KILL_WIN)
	swap.state.spawn_projectile(Vector2i(2, 0), L, 1, 1)
	moves(swap, "R")
	eq(swap.state.player.hp, 2, "swapping tiles is a hit")
	eq(swap.state.projectiles.size(), 0, "projectile destroyed")

	var dodge := classic(".P....\n......", NO_KILL_WIN)
	dodge.state.spawn_projectile(Vector2i(2, 0), L, 1, 1)
	moves(dodge, "D")
	eq(dodge.state.player.hp, 3, "stepping aside dodges")
	eq(dodge.state.projectiles[0].pos, Vector2i(1, 0), "projectile flew on")


func test_projectile_destroyed_by_wall() -> void:
	var game := classic("P..\n#..", NO_KILL_WIN)
	game.state.spawn_projectile(Vector2i(2, 1), L, 1, 1)
	moves(game, "R")
	eq(game.state.projectiles.size(), 1, "still flying")
	moves(game, "R")
	eq(game.state.projectiles.size(), 0, "destroyed by the wall")


func test_boss_telegraphs_then_slams() -> void:
	var game := classic(".......\nP.....B\n.......")
	var boss := game.state.enemies[0]
	boss.active = true
	var telegraphed := false
	var cleared_after := false
	for i in 8:
		moves(game, "U" if i % 2 == 0 else "D")
		if not boss.telegraph.is_empty():
			telegraphed = true
		elif telegraphed:
			cleared_after = true
	check(telegraphed, "boss marked tiles")
	check(cleared_after, "telegraph resolved on a later step")


# --- win and lose ------------------------------------------------------------

func test_exit_wins() -> void:
	var game := classic("PE.....c")
	moves(game, "R")
	eq(game.state.status, GameState.Status.WON, "exit wins")


func test_player_advantage_on_simultaneous_resolution() -> void:
	var game := classic("cPE")
	game.state.player.hp = 1
	moves(game, "R")
	eq(game.state.status, GameState.Status.WON, "win is checked before enemies act")
	eq(game.state.player.hp, 1, "the adjacent chaser never attacked")


# --- terrain and pickups -----------------------------------------------------

func test_slow_terrain_takes_two_steps_one_history_entry() -> void:
	var game := classic("P~..", NO_KILL_WIN)
	moves(game, "R")
	eq(game.state.player.pos, Vector2i(1, 0), "advanced one tile")
	eq(game.state.step_count, 2, "world stepped twice")
	eq(game.state.history.size(), 1, "one history entry")
	moves(game, "R")
	eq(game.state.step_count, 3, "leaving slow terrain is a normal step")


func test_hazard_damages_at_end_of_step() -> void:
	var game := classic("P^.", NO_KILL_WIN)
	moves(game, "R")
	eq(game.state.player.hp, 2, "1 damage")
	moves(game, "R")
	eq(game.state.player.hp, 2, "no damage after leaving")
	var off := classic("P^.", {"win_on_all_enemies_dead": false, "terrain_affects_player": false})
	moves(off, "R")
	eq(off.state.player.hp, 3, "switch turns terrain off for the player")


func test_upgrade_pickup() -> void:
	var game := make("PU..", NO_KILL_WIN)
	moves(game, "R")
	var choice := game.state.current_choice()
	check(choice != null, "choice opened")
	eq(choice.options.size(), 2, "one upgrade per spear attack")
	eq(game.state.step_count, 1, "picking up costs no extra step")
	eq(game.try_move(R), false, "world is paused while the choice is open")
	game.choose(0)
	eq(game.state.current_choice(), null, "choice closed")
	eq(game.state.find_ability(&"spear_throw").effects[0].amount, 2, "+1 damage applied")
	var source: AbilityDef = load("res://data/abilities/spear_throw.tres")
	eq(source.effects[0].amount, 1, "data file untouched")
	eq(game.state.tile_at(Vector2i(1, 0)).id, &"floor", "pickup consumed")
	eq(game.try_move(R), true, "game continues")


func test_new_ability_pickup() -> void:
	var game := make("PA......", NO_KILL_WIN)
	var fired := record_abilities(game)
	moves(game, "R")
	eq(game.state.current_choice().options.size(), 2, "recoil is no longer offered")
	game.choose(0)
	eq(game.state.abilities.size(), 3, "ability added")
	eq(game.state.abilities[2].id, &"lance", "lance gained")
	moves(game, "R")
	eq(fired.get(2), ["Spear Throw"], "two moves: only the spear throw")
	moves(game, "RR")
	eq(fired.get(3), ["Lance"], "the lance completes mid-turn, across the turn boundary")
	eq(fired.get(4), ["Spear Throw"], "the next throw, no lance self-overlap")
	moves(game, "RR")
	eq(fired.get(5), null, "nothing on move 5: both would overlap themselves")
	eq(fired.get(6), ["Spear Throw", "Lance"], "both again on move 6")


# --- priority, the Fan of Knives weapon and its knives ---------------------

const KNIVES := &"fan_of_knives"
const ALL_KNIFE_MOVES: Array[String] = ["knife_stab", "knife_throw", "back_off", "twist_and_pull"]
const FAN_PATH := "res://data/weapons/fan_of_knives.tres"


## Game whose player carries only a Fan of Knives holding the named abilities
## (data/abilities file names), with its 5 knives, and every enemy stunned so
## it stays put.
func knife_game(room: String, ids: Array[String], overrides: Dictionary = {}) -> Game:
	var o := NO_KILL_WIN.duplicate()
	o.merge(overrides, true)
	var game := make(room, o)
	var fan := (load(FAN_PATH) as WeaponDef).duplicate() as WeaponDef
	var list: Array[AbilityDef] = []
	for id in ids:
		list.append(load("res://data/abilities/%s.tres" % id) as AbilityDef)
	fan.abilities = list
	for carried in game.state.weapons.duplicate():
		game.state.unequip(carried)
	game.state.equip(fan)
	for e in game.state.enemies:
		e.stun = 99
	return game


func ability_ids(weapon: WeaponDef) -> Array:
	return weapon.abilities.map(func(a: AbilityDef) -> String: return String(a.id))


func test_every_move_has_a_unique_priority() -> void:
	var by_id := {}
	for res in ContentLoader.load_dir(_base.abilities_dir):
		by_id[(res as AbilityDef).id] = (res as AbilityDef).priority
	var numbers: Array = by_id.values()
	numbers.sort()
	eq(numbers, range(1, by_id.size() + 1), "priorities are 1 to the number of moves")
	for id in ALL_KNIFE_MOVES:
		check(by_id[StringName(id)] > 7, "%s comes after every older move" % id)
	for id in ["arcane_bolt", "nova", "piercing_shot", "volley"]:
		check(by_id[StringName(id)] > 11, "%s comes after the knife moves" % id)


func test_fan_of_knives_is_a_common_weapon_with_five_knives() -> void:
	var fan := load(FAN_PATH) as WeaponDef
	eq(ability_ids(fan), ALL_KNIFE_MOVES as Array, "the four knife moves")
	eq([fan.display_name, fan.rarity, fan.ammo, fan.ammo_name], ["Fan of Knives", &"common", 5, "Knives"], "common, 5 knives")
	eq(ability_ids(load("res://data/weapons/spear.tres")), ["spear_throw", "spear_thrust"], "the spear keeps the spear moves")
	for weapon in _base.player.weapons:
		check(weapon.ammo == 0, "the starting weapon has no ammo")
		for ability in weapon.abilities:
			check(not ALL_KNIFE_MOVES.has(String(ability.id)), "no knife move at the start")


func test_priority_beats_list_order() -> void:
	var game := knife_game("#......P.c", ["back_off", "spear_throw"] as Array[String])
	var fired := record_abilities(game)
	moves(game, "LRLL")
	eq(fired.get(4), ["Spear Throw", "Back Off!"], "priority 1 first, although listed second")


func test_knife_pool_comes_with_the_fan_of_knives() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	check(game.state.ammo_max.is_empty(), "no knives with the spear")
	game.state.equip(load(FAN_PATH))
	eq([game.state.ammo_in_hand(KNIVES), game.state.ammo_max.get(KNIVES)], [5, 5], "five knives come with the fan")
	eq(game.state.ammo_name(KNIVES), "Knives", "called knives")
	check(game.state.find_ability(&"knife_stab") != null, "with its moves")
	check(game.state.find_ability(&"spear_throw") == null, "the spear was dropped (one weapon slot)")


func test_knives_leave_with_the_fan_and_come_back_as_dropped() -> void:
	var game := knife_game("P.B....", ["knife_stab"] as Array[String])
	var boss := game.state.enemies[0]
	moves(game, "R")
	game.state.throw_ammo_to(Vector2i(5, 0), KNIVES)
	eq([game.state.ammo_in_hand(KNIVES), boss.stuck_count(KNIVES), game.state.ground_count(Vector2i(5, 0), KNIVES)], [3, 1, 1], "3 in hand, 1 stuck, 1 on the ground")
	var fan: WeaponDef = game.state.weapons[0]
	var spear: WeaponDef = load("res://data/weapons/spear.tres")
	game.state.equip(spear)
	check(not game.state.weapons.has(fan), "taking the spear drops the fan (one weapon slot)")
	check(game.state.ammo.is_empty() and game.state.ammo_max.is_empty(), "no knives without the fan")
	eq(boss.stuck_count(KNIVES), 0, "the knife in the boss is gone")
	check(game.state.ground.is_empty(), "and the one on the ground")
	game.state.equip(fan)
	eq([game.state.ammo_in_hand(KNIVES), game.state.ammo_max.get(KNIVES)], [3, 5], "back with the 3 knives it was dropped with, not refilled")
	game.state.equip(spear)
	game.state.equip(fan)
	eq(game.state.ammo_in_hand(KNIVES), 3, "dropping and taking it again never refills")


func knife_weapon(id: StringName, ability_names: Array[String]) -> WeaponDef:
	var weapon := WeaponDef.new()
	weapon.id = id
	weapon.display_name = String(id)
	for name in ability_names:
		weapon.abilities.append(load("res://data/abilities/%s.tres" % name) as AbilityDef)
	return weapon


func test_any_knife_move_brings_the_knives() -> void:
	eq((load("res://data/abilities/knife_throw.tres") as AbilityDef).ammo_pools(), [KNIVES], "knife throw uses the knives")
	eq((load("res://data/abilities/twist_and_pull.tres") as AbilityDef).ammo_pools(), [KNIVES], "twist and pull too (it pulls them)")
	eq((load("res://data/abilities/spear_throw.tres") as AbilityDef).ammo_pools(), [], "spear throw does not")
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	game.state.equip(knife_weapon(&"custom", ["spear_throw", "knife_throw"] as Array[String]))
	eq([game.state.ammo_in_hand(KNIVES), game.state.ammo_max.get(KNIVES)], [5, 5], "a custom weapon with a knife move: the fan's five knives")
	eq(game.state.ammo_name(KNIVES), "Knives", "called knives, as on the fan")
	game.state.equip(knife_weapon(&"plain", ["spear_throw"] as Array[String]))
	check(game.state.ammo_max.is_empty(), "a weapon without knife moves: no knives")
	var learned := make(OPEN_ROOM, NO_KILL_WIN)
	learned.state.learn(load("res://data/abilities/knife_stab.tres"))
	eq(learned.state.ammo_in_hand(KNIVES), 5, "a knife move learned onto the spear brings them")
	var next := make("PE.....c", {"rooms_per_run": 3})
	next.config.rewards = null
	next.state.equip(knife_weapon(&"custom", ["knife_throw"] as Array[String]))
	next.state.ammo[KNIVES] = 1
	moves(next, "R")
	next.next_room()
	eq(next.state.ammo_in_hand(KNIVES), 5, "refilled in the next room like the fan's")


func test_swapping_knife_weapons_keeps_the_knives() -> void:
	var game := knife_game("P.B....", ["knife_stab"] as Array[String])
	var boss := game.state.enemies[0]
	moves(game, "R")
	game.state.throw_ammo_to(Vector2i(5, 0), KNIVES)
	game.state.equip(knife_weapon(&"custom", ["knife_throw"] as Array[String]))
	check(not game.state.weapons.any(func(w: WeaponDef) -> bool: return w.id == KNIVES), "the fan was dropped")
	eq([game.state.ammo_in_hand(KNIVES), boss.stuck_count(KNIVES), game.state.ground_count(Vector2i(5, 0), KNIVES)], [3, 1, 1], "the knives stay: in hand, stuck and on the ground")
	game.state.equip(load("res://data/weapons/spear.tres"))
	check(game.state.ammo_max.is_empty() and boss.stuck.is_empty() and game.state.ground.is_empty(), "no knife move left: the knives go")
	game.state.equip(knife_weapon(&"custom", ["knife_stab"] as Array[String]))
	eq(game.state.ammo_in_hand(KNIVES), 3, "back with the 3 that were in hand, not refilled")


func test_sandbox_weapons_define_the_knives() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	var fan := (load(FAN_PATH) as WeaponDef).duplicate() as WeaponDef
	fan.ammo = 3
	game.weapon_types = [fan] as Array[WeaponDef]
	game.state.equip(knife_weapon(&"custom", ["knife_throw"] as Array[String]))
	eq(game.state.ammo_max.get(KNIVES), 3, "the pool size comes from the weapons the game was given")
	game.weapon_types = [] as Array[WeaponDef]
	game.state.unequip(game.state.weapons[0])
	game.state.equip(knife_weapon(&"custom", ["knife_throw"] as Array[String]))
	check(game.state.ammo_max.is_empty(), "with no fan of knives anywhere there is no pool to take knives from")


func test_knives_refill_in_every_room() -> void:
	var game := make("PE.....c", {"rooms_per_run": 4})
	game.config.rewards = null
	var fan: WeaponDef = load(FAN_PATH)
	game.state.equip(fan)
	game.state.ammo[KNIVES] = 1
	game.state.throw_ammo_to(Vector2i(4, 0), KNIVES)
	game.state.stick_ammo(game.state.enemies[0], KNIVES)
	moves(game, "R")
	game.next_room()
	eq([game.state.ammo_in_hand(KNIVES), game.state.ammo_max.get(KNIVES)], [5, 5], "all five back in hand in the next room")
	check(game.state.ground.is_empty(), "none on the ground")
	game.state.ammo[KNIVES] = 2
	game.state.equip(load("res://data/weapons/spear.tres"))
	moves(game, "R")
	game.next_room()
	check(game.state.ammo_max.is_empty(), "no knives while the fan is not carried")
	game.state.equip(fan)
	eq(game.state.ammo_in_hand(KNIVES), 5, "taken again in a later room: full, as every room starts")


func test_hourglass_brings_the_knives_back() -> void:
	var game := make("PE..\n....\n...c", {"rooms_per_run": 3, "win_on_all_enemies_dead": false})
	game.config.rewards = null
	game.state.equip(load(FAN_PATH))
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	game.state.gain_item(glass)
	moves(game, "R")
	game.next_room()
	game.state.stick_ammo(game.state.enemies[0], KNIVES)
	game.state.throw_ammo_to(Vector2i(1, 1), KNIVES)
	eq(game.state.ammo_in_hand(KNIVES), 3, "two knives used")
	eq(game.use_item(glass), true, "hourglass used")
	eq([game.state.ammo_in_hand(KNIVES), game.state.ammo_max.get(KNIVES)], [5, 5], "all five back, as on entering the room")
	check(game.state.ground.is_empty(), "none on the ground")
	check(game.state.enemies.all(func(e: Unit) -> bool: return e.stuck.is_empty()), "none stuck in an enemy")


func test_knife_stab_counts_and_sticks_knives() -> void:
	var game := knife_game("P.B....", ["knife_stab"] as Array[String])
	var boss := game.state.enemies[0]
	var fired := record_abilities(game)
	moves(game, "R")
	eq(fired.get(1), ["Knife Stab"], "one step, enemy right in front")
	eq([boss.hp, boss.stuck_count(KNIVES), game.state.ammo_in_hand(KNIVES)], [5, 1, 4], "1 damage, a knife stuck")
	moves(game, "LR")
	eq([boss.hp, boss.stuck_count(KNIVES), game.state.ammo_in_hand(KNIVES)], [3, 2, 3], "1 + 1 per knife already in it")
	moves(game, "LR")
	eq(game.state.enemies.size(), 0, "1 + 2 kills it")
	eq(game.state.ground_count(Vector2i(2, 0), KNIVES), 3, "all its knives drop where it died, the killing one too")
	moves(game, "R")
	eq(game.state.ammo_in_hand(KNIVES), 5, "stepping on them picks them up")
	check(game.state.ground.is_empty(), "nothing left on the ground")


func test_knife_stab_needs_an_enemy_and_a_knife() -> void:
	var game := knife_game(OPEN_ROOM, ["knife_stab"] as Array[String])
	var fired := record_abilities(game)
	moves(game, "R")
	eq(fired.size(), 0, "no enemy in front, no stab")
	var empty := knife_game("P.c", ["knife_stab"] as Array[String])
	empty.state.ammo[KNIVES] = 0
	fired = record_abilities(empty)
	moves(empty, "R")
	eq(fired.size(), 0, "no knife in hand, no stab")


func test_knife_picked_up_is_usable_on_the_same_step() -> void:
	var game := knife_game("P.c", ["knife_stab"] as Array[String])
	game.state.ammo[KNIVES] = 0
	game.state.drop_ammo(Vector2i(1, 0), KNIVES, 1)
	var fired := record_abilities(game)
	moves(game, "R")
	eq(fired.get(1), ["Knife Stab"], "the knife picked up on this step is thrown right away")
	eq(game.state.enemies[0].stuck_count(KNIVES), 1, "and sticks")


func test_knife_throw_hits_a_far_enemy() -> void:
	# Visibility counts as the player saw the board when making the move.
	var game := knife_game("P.....B...", ["knife_throw"] as Array[String])
	var boss := game.state.enemies[0]
	var tiles := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"ability_fired":
			tiles.assign(data.tiles))
	moves(game, "R")
	eq([boss.hp, boss.stuck_count(KNIVES), game.state.ammo_in_hand(KNIVES)], [5, 1, 4], "hit and stuck")
	eq(tiles, [Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0), Vector2i(6, 0)], "the flight path, ending on the enemy")


func test_knife_throw_needs_room_and_a_visible_target() -> void:
	var cases := {
		"P..c": "enemy 2 fields ahead: no room to throw",
		"P...#..c": "enemy behind a wall",
		"P........c": "enemy hidden in fog (8 fields, vision 6)",
	}
	for room: String in cases:
		var game := knife_game(room, ["knife_throw"] as Array[String])
		var fired := record_abilities(game)
		moves(game, "R")
		eq(fired.size(), 0, cases[room])
	var far := knife_game("P...........c", ["knife_throw"] as Array[String], {"fog_enabled": false})
	var fired := record_abilities(far)
	moves(far, "R")
	eq(fired.size(), 0, "11 fields away: out of range")
	var ten := knife_game("P..........c", ["knife_throw"] as Array[String], {"fog_enabled": false})
	moves(ten, "R")
	eq(ten.state.enemies[0].stuck_count(KNIVES), 1, "10 fields away: hit")


func test_knife_throw_drops_at_max_range() -> void:
	var game := knife_game("P...............", ["knife_throw"] as Array[String], {"fog_enabled": false})
	var effect := game.state.abilities[0].effects[0]
	var path := game.state.effect_tiles(game.state.abilities[0], Vector2i(1, 0), 1, effect)
	eq(path.size(), 10, "flies 10 fields")
	effect.apply(game.state, game.state.player, path)
	eq(game.state.ground_count(Vector2i(11, 0), KNIVES), 1, "drops on the 10th field when nothing stops it")


func test_back_off_throws_back_the_way_you_came() -> void:
	var game := knife_game("..c.....P..c", ["back_off"] as Array[String])
	var behind := game.state.enemies[1]
	var fired := record_abilities(game)
	moves(game, "LRLL")
	eq(fired.get(4), ["Back Off!"], "a move, then two steps back in one turn")
	eq([behind.stuck_count(KNIVES), game.state.enemies[0].stuck_count(KNIVES)], [1, 0], "thrown the way you came, into the enemy there")
	eq(game.state.ammo_in_hand(KNIVES), 4, "one knife used")
	var wall := knife_game("#c....P", ["back_off"] as Array[String])
	wall.state.player.pos = Vector2i(3, 0)
	moves(wall, "RLRR")
	eq([wall.state.enemies[0].stuck_count(KNIVES), wall.state.ammo_in_hand(KNIVES)], [1, 4], "hits the first enemy behind the player")


func test_back_off_needs_a_lead_in_and_one_turn() -> void:
	var cases := {
		"LL": "no move before the two steps",
		"LLLL": "walking straight on: the move before goes the same way",
		"RLL": "the two steps are split over two turns",
	}
	for sequence: String in cases:
		var game := knife_game("#....P.c..", ["back_off"] as Array[String], {"fog_enabled": false})
		var fired := record_abilities(game)
		moves(game, sequence)
		eq(fired.size(), 0, cases[sequence])
	var control := knife_game("#....P.c..", ["back_off"] as Array[String], {"fog_enabled": false})
	var thrown := record_abilities(control)
	moves(control, "LRLL")
	eq(thrown.get(4), ["Back Off!"], "the same room with a lead-in fires")
	var side := knife_game(".........\n........c\n........P", ["back_off"] as Array[String])
	var fired := record_abilities(side)
	moves(side, "LULL")
	eq(fired.get(4), ["Back Off!"], "a sideways move first works too")


func test_back_off_lead_in_can_be_any_kind_of_move() -> void:
	var leads := {
		"stay": Vector2i.ZERO,
		"diagonal": Vector2i(-1, -1),
		"knight": Vector2i(-2, -1),
	}
	for move: String in leads:
		var game := knife_game("...........\n...........\n..........c\n.........Pc", ["back_off"] as Array[String])
		game.state.moves.append(load("res://data/moves/%s.tres" % move) as MoveDef)
		var fired := record_abilities(game)
		moves(game, "L")
		eq(game.try_offset(leads[move]), true, "the %s move is made" % move)
		moves(game, "LL")
		eq(fired.get(4), ["Back Off!"], "a %s move before the two steps counts as a lead-in" % move)


func test_back_off_needs_an_enemy_to_throw_at() -> void:
	var cases := {
		"........P...": "no enemy back the way you came",
		"........P.#c": "the enemy is behind a wall",
		"........P.....c": "the enemy is hidden in fog (8 fields back, 7 from where the last step started, vision 6)",
	}
	for room: String in cases:
		var game := knife_game(room, ["back_off"] as Array[String])
		var fired := record_abilities(game)
		moves(game, "LRLL")
		eq(fired.size(), 0, cases[room])
		eq(game.state.ammo_in_hand(KNIVES), 5, "no knife thrown: %s" % cases[room])
	var far := knife_game("........P........c", ["back_off"] as Array[String], {"fog_enabled": false})
	var fired := record_abilities(far)
	moves(far, "LRLL")
	eq(fired.size(), 0, "11 fields back: out of range")
	var ten := knife_game("........P.......c", ["back_off"] as Array[String], {"fog_enabled": false})
	moves(ten, "LRLL")
	eq(ten.state.enemies[0].stuck_count(KNIVES), 1, "10 fields back: hit")


func test_back_off_needs_the_fields_passed_free() -> void:
	var game := knife_game("c..P....", ["back_off"] as Array[String])
	moves(game, "RLR")
	# An enemy moves onto the field just left behind.
	var chaser := Unit.new()
	chaser.def = load("res://data/enemies/chaser.tres")
	chaser.hp = 2
	chaser.stun = 99
	chaser.pos = Vector2i(3, 0)
	game.state.enemies.append(chaser)
	var fired := record_abilities(game)
	moves(game, "R")
	eq(fired.size(), 0, "an enemy in the fields passed blocks the throw")


func test_twist_and_pull_regains_the_knives() -> void:
	var game := knife_game("P.B....", ["knife_stab", "twist_and_pull"] as Array[String])
	var boss := game.state.enemies[0]
	var fired := record_abilities(game)
	moves(game, "R")
	moves(game, "L")
	eq(fired.get(2), ["Twist & Pull"], "step up and back down")
	eq([boss.hp, boss.stuck_count(KNIVES), game.state.ammo_in_hand(KNIVES)], [2, 0, 5], "3 damage per knife, all back in hand")

	var kill := knife_game("P.c....", ["knife_stab", "twist_and_pull"] as Array[String])
	moves(kill, "RL")
	eq(kill.state.enemies.size(), 0, "the pull kills the chaser")
	check(kill.state.ground.is_empty(), "the pulled knives do not drop as well")
	eq(kill.state.ammo_in_hand(KNIVES), 5, "all five in hand")


func test_twist_and_pull_without_knives_in_hand() -> void:
	var game := knife_game("P.c....", ["knife_stab", "twist_and_pull"] as Array[String])
	moves(game, "R")
	game.state.ammo[KNIVES] = 0
	var fired := record_abilities(game)
	moves(game, "L")
	eq(fired.get(2), ["Twist & Pull"], "fires with an empty hand")
	eq(game.state.ammo_in_hand(KNIVES), 1, "and gets the knife back")


func test_last_knife_goes_to_the_higher_priority_move() -> void:
	var game := knife_game("c..P..", ["back_off", "knife_stab"] as Array[String])
	moves(game, "LRL")
	game.state.ammo[KNIVES] = 1
	var p := game.preview(L)
	eq(p.hits.map(func(h: Dictionary) -> String: return h.ability.display_name), ["Knife Stab"], "the preview shows only the stab")
	var fired := record_abilities(game)
	moves(game, "L")
	eq(fired.get(4), ["Knife Stab"], "the stab takes the last knife, Back Off! does not fire")


# --- vision ------------------------------------------------------------------

func test_walls_block_sight_and_activation() -> void:
	var game := classic("P#c\n...")
	eq(game.state.is_visible(Vector2i(2, 0)), false, "tile behind wall hidden")
	eq(game.state.enemies[0].active, false, "unseen enemy stays idle")
	moves(game, "D")
	moves(game, "R")
	eq(game.state.is_visible(Vector2i(2, 0)), true, "visible around the corner")
	eq(game.state.enemies[0].active, true, "activates once seen in range")


func test_enemy_out_of_range_stays_idle() -> void:
	var game := classic("P.......c\n.........")
	moves(game, "D")
	eq(game.state.enemies[0].active, false, "idle beyond activation range")
	eq(game.state.enemies[0].pos, Vector2i(8, 0), "did not move")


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
	game.state.abilities = list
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
	game.state.abilities = list
	eq(game.ability_progress(hook), 0, "nothing yet")
	moves(game, "U")
	eq(game.ability_progress(hook), 1, "one move walked")
	moves(game, "L")
	eq(game.ability_progress(hook), 0, "starts over after firing")
	moves(game, "R")
	eq(game.ability_progress(hook), 1, "rotated start")
	moves(game, "R")
	eq(game.ability_progress(hook), 1, "the turn boundary does not reset it")

	var rules := NO_KILL_WIN.duplicate()
	rules["abilities_only_at_turn_end"] = true
	var strict := make(OPEN_ROOM, rules)
	strict.state.abilities = list
	moves(strict, "U")
	eq(strict.ability_progress(hook), 1, "turn-end rule: first move of the turn counts")
	moves(strict, "U")
	eq(strict.ability_progress(hook), 0, "turn-end rule: the last move of a turn cannot start it")


# --- move types --------------------------------------------------------------

## Adds move types from data/moves to the player of a running game.
func give(game: Game, ids: Array) -> void:
	for id: String in ids:
		game.state.moves.append(load("res://data/moves/%s.tres" % id) as MoveDef)


func fires_on(offsets: Array[Vector2i], move: Vector2i) -> Array:
	var game := make("""
.......
.......
.......
...P...
.......
.......
.......
""", NO_KILL_WIN)
	give(game, ["stay", "diagonal", "knight"])
	var ability := AbilityDef.new()
	ability.id = &"probe"
	ability.display_name = "Probe"
	ability.sequence = offsets
	var list: Array[AbilityDef] = [ability]
	game.state.abilities = list
	var fired := record_abilities(game)
	var moved := game.try_offset(move)
	return [moved, fired.size()]


func test_orienting_offsets_equals_turning_directions() -> void:
	for dir in 4:
		for rotation in 4:
			for mirrored: bool in [false, true]:
				var turned := Grid.rotate_dir(Grid.mirror_dir(dir) if mirrored else dir, rotation)
				var offset := Grid.orient(Grid.design_to_grid(Grid.vec(dir)), rotation, mirrored)
				eq(offset, Grid.vec(turned), "dir %d, %d turns, mirrored %s" % [dir, rotation, mirrored])


func test_default_player_only_steps() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	eq(game.state.move_offsets().size(), 4, "four steps")
	eq(game.try_offset(Vector2i(1, -1)), false, "no diagonal without the move")
	eq(game.try_offset(Vector2i.ZERO), false, "no standing still without the move")
	eq(game.try_offset(Vector2i(1, -2)), false, "no knight jump without the move")
	eq(game.state.history.size(), 0, "nothing happened")
	eq(game.try_move(U), true, "but a step works")


func test_standing_still_is_a_move() -> void:
	var game := make("P^.", NO_KILL_WIN)
	give(game, ["stay"])
	moves(game, "R") # onto the hazard, mid-turn
	var start := game.state.player.pos
	eq(game.try_offset(Vector2i.ZERO), true, "standing still passes time")
	eq(game.state.player.pos, start, "the player stays")
	eq(game.state.history, [Vector2i(1, 0), Vector2i.ZERO] as Array[Vector2i], "and it is in the history")
	eq(game.state.trail.size(), 3, "one trail entry per move")
	eq(game.state.turn_count, 1, "it was the second move of the turn")
	eq(game.state.player.hp, 2, "ending the turn on the hazard hurts as usual")


func test_standing_still_costs_one_step_on_slow_terrain() -> void:
	var game := make("P~.", NO_KILL_WIN)
	give(game, ["stay"])
	moves(game, "R") # two steps: a whole turn
	eq(game.state.turn_count, 1, "wading in took the turn")
	game.try_offset(Vector2i.ZERO)
	eq(game.state.turn_step, 1, "standing still on it takes one step")


func test_diagonal_step() -> void:
	var game := make(".#.\n#P.\n...", NO_KILL_WIN)
	give(game, ["diagonal"])
	eq(game.try_offset(Vector2i(-1, -1)), true, "a diagonal step, also between two walls")
	eq(game.state.player.pos, Vector2i(0, 0), "moved up-left")
	eq(game.try_offset(Vector2i(-1, -1)), false, "not off the board")
	eq(game.try_offset(Vector2i(1, 1)), true, "and back")


func test_knight_jumps_and_a_dash_does_not() -> void:
	var room := "P#.\n.#.\n..."
	var game := make(room, NO_KILL_WIN)
	give(game, ["knight"])
	eq(game.try_offset(Vector2i(2, 1)), true, "the knight jumps over the wall")
	eq(game.state.player.pos, Vector2i(2, 1), "landed")
	eq(game.try_offset(Vector2i(-1, -2)), false, "not off the board")
	eq(game.try_offset(Vector2i(-1, -1)), false, "and a knight has no diagonal step")

	var dash := MoveDef.new()
	dash.offsets = [Vector2i(2, 0), Vector2i(0, -2)] as Array[Vector2i]
	var blocked := make(room, NO_KILL_WIN)
	blocked.state.moves.append(dash)
	eq(blocked.try_offset(Vector2i(2, 0)), false, "a dash does not pass a wall")
	dash.jumps = true
	eq(blocked.try_offset(Vector2i(2, 0)), true, "with the jump switch it does")
	dash.jumps = false
	eq(blocked.try_offset(Vector2i(0, 2)), true, "and without it, it still crosses free tiles")

	var over := make("Pc.", NO_KILL_WIN)
	over.state.enemies[0].stun = 99
	over.state.moves.append(dash)
	eq(over.state.can_player_move(Vector2i(2, 0)), false, "a dash does not pass an enemy")


func test_one_allowing_move_is_enough() -> void:
	var game := make("P#.", NO_KILL_WIN)
	var dash := MoveDef.new()
	dash.offsets = [Vector2i(2, 0)] as Array[Vector2i]
	var leap := MoveDef.new()
	leap.offsets = [Vector2i(2, 0)] as Array[Vector2i]
	leap.jumps = true
	game.state.moves.append(dash)
	eq(game.state.can_player_move(Vector2i(2, 0)), false, "the dash alone is blocked")
	game.state.moves.append(leap)
	eq(game.state.can_player_move(Vector2i(2, 0)), true, "a jumping move with the same target allows it")


func test_patterns_can_contain_any_move() -> void:
	var knight: Array[Vector2i] = [Vector2i(1, 2)] # one right, two up
	eq(fires_on(knight, Vector2i(1, -2)), [true, 1], "a knight jump as written")
	eq(fires_on(knight, Vector2i(2, 1)), [true, 1], "rotated a quarter turn")
	eq(fires_on(knight, Vector2i(-1, -2)), [true, 0], "its mirror image is another move")
	var diagonal: Array[Vector2i] = [Vector2i(1, 1)]
	eq(fires_on(diagonal, Vector2i(-1, 1)), [true, 1], "a diagonal in any rotation")
	eq(fires_on(diagonal, Vector2i(1, 0)), [true, 0], "a step is not a diagonal")
	var stay: Array[Vector2i] = [Vector2i.ZERO]
	eq(fires_on(stay, Vector2i.ZERO), [true, 1], "standing still can be a pattern")


func test_mirrored_knight_pattern_and_preview() -> void:
	var game := make("""
.......
...c...
.......
...P...
.......
""", NO_KILL_WIN)
	game.state.enemies[0].stun = 99
	give(game, ["stay", "knight"])
	var leap := AbilityDef.new()
	leap.id = &"leap"
	leap.sequence = [Vector2i.ZERO, Vector2i(1, 2)] as Array[Vector2i] # gather, then jump
	leap.mirrorable = true
	leap.area = [Vector2i(-1, 0)] as Array[Vector2i] # the tile to the left of the landing
	var damage := DamageEffect.new()
	leap.effects = [damage] as Array[AbilityEffect]
	var list: Array[AbilityDef] = [leap]
	game.state.abilities = list
	eq(game.preview_offset(Vector2i(1, -2)).hits.size(), 0, "no hit without standing still first")
	game.try_offset(Vector2i.ZERO)
	eq(game.ability_progress(leap), 1, "standing still is the first move of the pattern")
	eq(game.preview_offset(Vector2i(1, -2)).hits[0].tiles, [Vector2i(3, 1)], "as written: hits to the left of the landing")
	eq(game.preview_offset(Vector2i(-1, -2)).hits[0].tiles, [Vector2i(3, 1)], "mirrored: hits to the right of the landing")
	eq(game.preview_offset(Vector2i(1, -1)).valid, false, "a move the player lacks is not valid")
	game.try_offset(Vector2i(-1, -2))
	eq(game.state.enemies[0].hp, 1, "the mirrored jump hit the chaser")


func test_player_without_moves_is_boxed_in() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	game.state.moves.clear()
	eq(game.state.player_has_valid_move(), false, "no move at all")
	eq(game.try_move(U), true, "the boxed-in rule passes the turn")
	eq(game.state.history.size(), 0, "without a move")
	eq(game.state.player.pos, Vector2i(1, 3), "the player has not moved")


func test_walking_a_knight_jump_into_a_projectile_hits() -> void:
	var game := make("P..\n...\n...", NO_KILL_WIN)
	give(game, ["knight"])
	game.state.spawn_projectile(Vector2i(1, 2), R, 1, 1)
	game.state.spawn_projectile(Vector2i(1, 1), R, 1, 1)
	game.try_offset(Vector2i(1, 2))
	eq(game.state.player.hp, 2, "only the projectile on the landing tile hits")
	eq(game.state.projectiles.size(), 1, "the one jumped over flies on")


func test_move_names() -> void:
	eq(Grid.offset_name(Vector2i(0, 1)), "Up", "step")
	eq(Grid.offset_name(Vector2i(-1, 0)), "Left", "step left")
	eq(Grid.offset_name(Vector2i.ZERO), "Stay", "standing still")
	eq(Grid.offset_name(Vector2i(1, -1)), "Down-Right", "diagonal")
	eq(Grid.offset_name(Vector2i(-1, 2)), "1 left, 2 up", "knight jump")


func test_pattern_walkable_with_moves() -> void:
	var steps := MoveDef.step().offsets
	var diagonals: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(-1, 1)]
	var up_only: Array[Vector2i] = [Vector2i(0, 1)]
	var right_only: Array[Vector2i] = [Vector2i(1, 0)]
	var ability := AbilityDef.new()
	ability.sequence = pat([U, U])
	eq(ability.is_walkable_with(steps), true, "steps walk a straight pattern")
	eq(ability.is_walkable_with(diagonals), false, "diagonals do not")
	eq(ability.is_walkable_with(right_only), true, "a rotation is enough")
	ability.rotatable = false
	eq(ability.is_walkable_with(right_only), false, "unless the ability cannot rotate")
	ability.sequence = [Vector2i(0, 1), Vector2i(1, 1)] as Array[Vector2i]
	var up_and_left_diagonal: Array[Vector2i] = [Vector2i(0, 1), Vector2i(-1, 1)]
	eq(ability.is_walkable_with(up_and_left_diagonal), false, "the mirror image does not count")
	ability.mirrorable = true
	eq(ability.is_walkable_with(up_and_left_diagonal), true, "unless the ability can mirror")
	eq(ability.is_walkable_with(up_only), false, "every move of the pattern is needed")


# --- sandbox -----------------------------------------------------------------

func test_invulnerable_player_takes_no_damage() -> void:
	var room := """
.c.
.P.
...
"""
	var game := make(room, {"player_moves_per_turn": 1})
	moves(game, "D")
	eq(game.state.player.hp, 2, "normally the chaser's strike lands")
	game = make(room, {"player_moves_per_turn": 1, "player_invulnerable": true})
	moves(game, "D")
	eq(game.state.player.hp, 3, "no damage when invulnerable")


func test_default_design_plays_like_the_shipped_game() -> void:
	var design := Design.from_defaults(_base)
	check(design.is_usable(), "usable")
	eq([design.width(), design.height()], [16, 16], "room size")
	eq(design.abilities.size(), 15, "all abilities listed")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.enemies.size(), 6, "six enemies")
	eq(game.state.player.pos, Vector2i(5, 15), "player start")
	eq(game.state.tile_at(Vector2i(13, 0)).id, &"exit", "exit tile")
	eq(game.state.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust"], "starting abilities")
	eq(game.config.rules.fog_enabled, true, "fog on")


func test_design_is_independent_of_the_data_files() -> void:
	var design := Design.from_defaults(_base)
	var chaser := design.enemy_by_symbol("c")
	chaser.max_health = 9
	(chaser.behavior as ChaseBehavior).damage = 5
	design.tile_by_symbol("^").on_end_step[0].set("amount", 4)
	design.player.max_health = 7
	var throw := design.player.weapons[0].abilities[0]
	check(design.abilities.has(throw), "a weapon's abilities are entries of the ability list")
	throw.sequence.append(Vector2i(0, 1))
	throw.effects[0].set("amount", 6)
	eq((load("res://data/enemies/chaser.tres") as EnemyDef).max_health, 2, "enemy data untouched")
	eq(((load("res://data/enemies/chaser.tres") as EnemyDef).behavior as ChaseBehavior).damage, 1, "behaviour data untouched")
	eq((load("res://data/tiles/hazard.tres") as TileDef).on_end_step[0].get("amount"), 1, "tile data untouched")
	eq(_base.player.max_health, 3, "player data untouched")
	var data_throw := load("res://data/abilities/spear_throw.tres") as AbilityDef
	eq(data_throw.sequence.size(), 2, "ability pattern untouched")
	eq(data_throw.effects[0].get("amount"), 1, "ability effect untouched")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.player.max_hp, 7, "the game plays the edited player")
	eq(game.state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"chaser")[0].max_hp, 9, "and the edited chaser")
	eq(game.state.abilities[0].sequence.size(), 3, "and the edited ability")


func test_design_room_editing() -> void:
	var design := Design.from_defaults(_base)
	design.set_room_text("...\n.P.\n...")
	eq(design.set_cell(Vector2i(0, 0), "#"), true, "paint a wall")
	eq(design.set_cell(Vector2i(0, 0), "#"), false, "painting the same again changes nothing")
	eq(design.set_cell(Vector2i(2, 2), "c"), true, "place a chaser")
	eq(design.set_cell(Vector2i(1, 1), "#"), false, "the player start cannot be painted over")
	eq(design.set_cell(Vector2i(2, 0), "P"), true, "move the player start")
	eq(Array(design.rows), ["#.P", "...", "..c"], "one player start, old one is floor")
	design.resize(5, 4)
	eq(Array(design.rows), ["#.P..", ".....", "..c..", "....."], "grows with floor")
	design.resize(1, 1)
	eq([design.width(), design.height()], [Design.MIN_SIZE, Design.MIN_SIZE], "size is clamped")
	design.resize(5, 5)
	design.set_cell(Vector2i(4, 4), "P")
	design.resize(3, 3)
	eq(design.player_pos(), Vector2i(2, 2), "a cut-off player start moves inside")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq([game.state.width, game.state.height], [3, 3], "the game plays the edited room")
	eq(game.state.player.pos, Vector2i(2, 2), "from the edited start")


func test_design_ability_list() -> void:
	var design := Design.from_defaults(_base)
	var lance: AbilityDef
	for a in design.abilities:
		if a.id == &"lance":
			lance = a
	eq(design.player_has_ability(lance), false, "an ability in no carried weapon is not the player's")
	var spear := design.weapon_by_id(&"spear")
	var sword := design.weapon_by_id(&"sword")
	var fresh := AbilityDef.new()
	fresh.id = design.free_ability_id()
	eq(fresh.id, &"custom_1", "first free id")
	design.add_ability(fresh)
	eq(design.free_ability_id(), &"custom_2", "next free id")
	eq(design.weapons_with(fresh).size(), 0, "a new ability is in no weapon unless asked")
	var joined := AbilityDef.new()
	joined.id = design.free_ability_id()
	design.add_ability(joined, [spear, sword] as Array[WeaponDef])
	eq(design.weapons_with(joined), [spear, sword] as Array[WeaponDef], "or in the weapons named")
	eq([design.player_has_ability(joined), design.player_has_ability(fresh)], [true, false], "the player has it through the carried spear")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust", joined.id], "and plays it")
	design.remove_ability(joined)
	check(not design.abilities.has(joined) and not spear.abilities.has(joined) and not sword.abilities.has(joined), "removed everywhere")


func test_design_testing_aids() -> void:
	var design := Design.from_defaults(_base)
	design.fog_off = true
	design.invulnerable = true
	var config := design.make_config(_base)
	eq([config.rules.fog_enabled, config.rules.player_invulnerable], [false, true], "switches set")
	eq([_base.rules.fog_enabled, _base.rules.player_invulnerable], [true, false], "shipped rules untouched")


func test_design_survives_saving_and_loading() -> void:
	var path := "res://local/_test_design.tres"
	var design := Design.from_defaults(_base)
	design.set_cell(Vector2i(0, 15), "#")
	design.enemy_by_symbol("B").max_health = 11
	design.abilities[0].mirrorable = true
	design.invulnerable = true
	var added := AbilityDef.new()
	added.id = design.free_ability_id()
	added.sequence = pat([U, L, U])
	added.area = [Vector2i(0, 1)] as Array[Vector2i]
	var stun := StunEffect.new()
	stun.turns = 3
	stun.area = [Vector2i(1, 1)] as Array[Vector2i]
	added.effects = [stun] as Array[AbilityEffect]
	design.add_ability(added, design.player.weapons)
	eq(design.save(path), OK, "saved")
	var loaded := Design.load_saved(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "loaded")
	if loaded == null:
		return
	eq(Array(loaded.rows), Array(design.rows), "room")
	eq(loaded.enemy_by_symbol("B").max_health, 11, "enemy tuning")
	eq(loaded.abilities[0].mirrorable, true, "ability flag")
	eq(loaded.invulnerable, true, "testing aid")
	eq(loaded.abilities.size(), 16, "added ability kept")
	var again := loaded.abilities[15]
	eq([again.id, again.sequence], [&"custom_1", pat([U, L, U])], "its id and pattern")
	eq([(again.effects[0] as StunEffect).turns, again.effects[0].area], [3, [Vector2i(1, 1)]], "its effect with its own area")
	eq(loaded.player.weapons[0].abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust", &"custom_1"], "the carried weapon has the added ability")
	check(loaded.player.weapons[0].abilities[2] == again, "as the same entry of the ability list")
	eq(loaded.player.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"spear"], "the carried weapon")
	check(loaded.weapons.has(loaded.player.weapons[0]), "which is still an entry of the weapon list")
	check(loaded.abilities.has(loaded.player.weapons[0].abilities[0]), "with abilities that are entries of the ability list")
	eq(Design.load_saved("res://local/_missing.tres"), null, "no file, no design")


## A design as saved before move types existed: the pattern as directions,
## no moves, no version.
const OLD_DESIGN := """[gd_resource type="Resource" script_class="Design" load_steps=8 format=3]

[ext_resource type="Script" path="res://src/core/design.gd" id="1"]
[ext_resource type="Script" path="res://src/core/abilities/ability_def.gd" id="2"]
[ext_resource type="Script" path="res://src/core/player_config.gd" id="3"]
[ext_resource type="Script" path="res://src/core/tiles/tile_def.gd" id="4"]
[ext_resource type="Script" path="res://src/core/enemies/enemy_def.gd" id="5"]

[sub_resource type="Resource" id="hook"]
script = ExtResource("2")
id = &"hook"
display_name = "Hook"
pattern = Array[int]([0, 1, 2, 3])
rotatable = false
area = Array[Vector2i]([Vector2i(0, 1)])

[sub_resource type="Resource" id="player"]
script = ExtResource("3")
max_health = 7
starting_abilities = Array[ExtResource("2")]([SubResource("hook")])

[sub_resource type="Resource" id="floor"]
script = ExtResource("4")
id = &"floor"
symbol = "."

[resource]
script = ExtResource("1")
rows = PackedStringArray("P..", "...", "...")
abilities = Array[ExtResource("2")]([SubResource("hook")])
player = SubResource("player")
enemies = Array[ExtResource("5")]([])
tiles = Array[ExtResource("4")]([SubResource("floor")])
fog_off = true
"""


func test_design_from_before_move_types_is_upgraded() -> void:
	var path := "res://local/_test_old_design.tres"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://local"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(OLD_DESIGN)
	file.close()
	var loaded := Design.load_saved(path, _base)
	check(loaded != null, "an old design still loads")
	if loaded == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	eq(loaded.abilities[0].sequence, pat([U, R, D, L]), "its pattern of directions became offsets")
	eq([loaded.player.max_health, loaded.fog_off], [7, true], "its edits are kept")
	eq(loaded.moves.size(), 4, "it gets the default move types")
	eq(loaded.player.move_list().map(func(m: MoveDef) -> StringName: return m.id), [&"step"], "and a player who steps")
	check(loaded.moves.has(loaded.player.move_list()[0]), "the player's move is an entry of the list")
	eq(loaded.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"fighter", &"mage", &"ranger"], "it gets the default classes")
	eq(loaded.player.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"fighter"], "a player who only steps is a fighter")
	check(loaded.class_by_id(&"mage").moves.all(func(m: MoveDef) -> bool: return loaded.moves.has(m)), "class moves are entries of the list")
	eq(loaded.player.moves.size(), 0, "the player owns no moves directly any more")
	eq(loaded.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"bow", &"fan_of_knives", &"halberd", &"runeblade", &"spear", &"staff", &"sword", &"weapon_1"], "it gets the default weapons and one of its own")
	eq([loaded.rarities.size(), loaded.player.weapons[0].rarity], [3, &"common"], "and the rarities, its own weapon being common")
	eq(loaded.player.weapons.map(func(w: WeaponDef) -> String: return w.display_name), [Design.UPGRADED_WEAPON_NAME], "its loose abilities became a weapon the player carries")
	eq(loaded.player.weapons[0].abilities, loaded.abilities.slice(0, 1), "holding exactly those abilities")
	eq(loaded.player.starting_abilities.size(), 0, "the player has no abilities without a weapon any more")
	check(loaded.weapon_by_id(&"staff").abilities.all(func(a: AbilityDef) -> bool: return loaded.abilities.has(a)), "weapon abilities are entries of the list")
	eq(loaded.version, Design.VERSION, "marked as current")
	var game := Game.new(loaded.make_config(_base), loaded.room_text(), loaded.tiles, loaded.enemies)
	eq(game.try_move(R), true, "and it plays")
	eq(game.state.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"hook"], "with the abilities it had")

	loaded.set_class(loaded.player.classes[0], false)
	eq(loaded.save(path), OK, "saved in the new format")
	var again := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(again != null, "loads again")
	if again == null:
		return
	eq(again.abilities[0].sequence, pat([U, R, D, L]), "pattern kept")
	eq(again.player.classes.size(), 0, "no class stays no class")
	eq([again.moves.size(), again.classes.size()], [4, 3], "the lists are kept")


## A design as saved before classes existed: the player owns moves directly.
const MOVES_ONLY_DESIGN := """[gd_resource type="Resource" script_class="Design" load_steps=9 format=3]

[ext_resource type="Script" path="res://src/core/design.gd" id="1"]
[ext_resource type="Script" path="res://src/core/abilities/ability_def.gd" id="2"]
[ext_resource type="Script" path="res://src/core/player_config.gd" id="3"]
[ext_resource type="Script" path="res://src/core/tiles/tile_def.gd" id="4"]
[ext_resource type="Script" path="res://src/core/enemies/enemy_def.gd" id="5"]
[ext_resource type="Script" path="res://src/core/moves/move_def.gd" id="6"]

[sub_resource type="Resource" id="step"]
script = ExtResource("6")
id = &"step"
display_name = "My Step"
offsets = Array[Vector2i]([Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)])

[sub_resource type="Resource" id="leap"]
script = ExtResource("6")
id = &"leap"
display_name = "Leap"
offsets = Array[Vector2i]([Vector2i(0, 2)])
jumps = true

[sub_resource type="Resource" id="player"]
script = ExtResource("3")
moves = Array[ExtResource("6")]([SubResource("step"), SubResource("leap")])

[sub_resource type="Resource" id="floor"]
script = ExtResource("4")
id = &"floor"
symbol = "."

[resource]
script = ExtResource("1")
rows = PackedStringArray("...", "...", "P..")
abilities = Array[ExtResource("2")]([])
moves = Array[ExtResource("6")]([SubResource("step"), SubResource("leap")])
player = SubResource("player")
version = 2
enemies = Array[ExtResource("5")]([])
tiles = Array[ExtResource("4")]([SubResource("floor")])
"""


func test_design_from_before_classes_is_upgraded() -> void:
	var path := "res://local/_test_moves_only_design.tres"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://local"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(MOVES_ONLY_DESIGN)
	file.close()
	var loaded := Design.load_saved(path, _base)
	check(loaded != null, "a design without classes still loads")
	if loaded == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	eq(loaded.player.classes.size(), 1, "the player's moves became one class")
	var custom := loaded.player.classes[0]
	eq(custom.display_name, Design.UPGRADED_CLASS_NAME, "named as an upgraded class")
	eq(custom.moves.map(func(m: MoveDef) -> StringName: return m.id), [&"step", &"leap"], "holding exactly the old moves")
	check(loaded.classes.has(custom), "it is an entry of the class list")
	eq(loaded.class_by_id(&"fighter").moves[0].display_name, "My Step", "default classes use the design's own edited moves")
	eq(loaded.moves.map(func(m: MoveDef) -> StringName: return m.id), [&"step", &"leap", &"stay", &"diagonal"], "moves the default classes need are added")
	var game := Game.new(loaded.make_config(_base), loaded.room_text(), loaded.tiles, loaded.enemies)
	eq(game.try_offset(Vector2i(0, -2)), true, "and the old leap still plays")
	eq(loaded.save(path), OK, "saved in the new format")
	var again := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(again != null, "loads again")
	if again == null:
		return
	eq(again.player.classes[0].moves.size(), 2, "the class survives saving")
	check(again.moves.has(again.player.classes[0].moves[1]), "its moves are still entries of the list")


func test_design_moves() -> void:
	var design := Design.from_defaults(_base)
	eq(design.moves.size(), 4, "the four shipped move types")
	eq(design.player.move_list().size(), 1, "the player steps")
	check(design.moves.has(design.player.move_list()[0]), "with the design's own copy")
	check(design.player.move_list()[0] != _base.player.move_list()[0], "not the data file's")
	var dash := MoveDef.new()
	dash.id = design.free_move_id()
	dash.offsets = [Vector2i(0, 2)] as Array[Vector2i]
	design.add_move(dash)
	eq([dash.id, design.moves.size(), design.has_move(dash)], [&"move_1", 5, false], "a new move belongs to no class")
	var fighter := design.class_by_id(&"fighter")
	design.set_class_move(fighter, dash, true)
	eq(design.has_move(dash), true, "the player has it through their class")
	var game := Game.new(design.make_config(_base), "...\n...\nP..", design.tiles, design.enemies)
	eq(game.try_offset(Vector2i(0, -2)), true, "and it is played")
	design.remove_move(dash)
	eq([design.moves.size(), fighter.moves.size()], [4, 1], "removed from the list and from the class")


func test_design_classes() -> void:
	var design := Design.from_defaults(_base)
	eq(design.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"fighter", &"mage", &"ranger"], "the shipped classes")
	var fighter := design.class_by_id(&"fighter")
	var mage := design.class_by_id(&"mage")
	var ranger := design.class_by_id(&"ranger")
	eq(design.player.classes, [fighter] as Array[ClassDef], "the player is a fighter, the design's own copy")
	check(fighter != _base.player.classes[0], "not the data file's")
	check(mage.moves[0] == fighter.moves[0] and design.moves.has(mage.moves[0]), "classes share the design's moves")
	eq(design.player_can_move_by(Vector2i(1, 1)), false, "a fighter cannot step diagonally")
	eq(design.set_class(ranger, true), true, "a second class")
	eq(design.player_can_move_by(Vector2i(1, 1)), true, "a fighter and ranger can")
	eq(design.player.move_list().size(), 2, "the shared step counts once")
	eq(design.set_class(mage, true), false, "a third class is over the limit")
	eq(design.has_class(mage), false, "and is not taken")
	design.set_class(fighter, false)
	design.set_class(mage, true)
	eq(design.player.classes, [mage, ranger] as Array[ClassDef], "the player's classes keep list order")
	var knight := design.move_by_id(&"knight")
	design.set_class_move(mage, knight, true)
	eq(mage.moves.map(func(m: MoveDef) -> StringName: return m.id), [&"knight", &"stay", &"step"], "a class's moves keep move-list order")
	var game := Game.new(design.make_config(_base), "...\n...\nP..", design.tiles, design.enemies)
	eq(game.state.classes.map(func(c: ClassDef) -> StringName: return c.id), [&"mage", &"ranger"], "the game plays the classes")
	eq(game.state.moves.size(), 4, "with all their moves")
	eq(game.try_offset(Vector2i(1, -2)), true, "the knight jump is played")
	var fresh := ClassDef.new()
	fresh.id = design.free_class_id()
	eq(fresh.id, &"class_1", "first free id")
	design.add_class(fresh)
	design.set_class(ranger, false)
	design.set_class(fresh, true)
	design.remove_class(fresh)
	check(not design.classes.has(fresh) and not design.has_class(fresh), "removed everywhere")


func test_design_weapons() -> void:
	var design := Design.from_defaults(_base)
	eq(design.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"bow", &"fan_of_knives", &"halberd", &"runeblade", &"spear", &"staff", &"sword"], "the shipped weapons")
	var spear := design.weapon_by_id(&"spear")
	var sword := design.weapon_by_id(&"sword")
	var bow := design.weapon_by_id(&"bow")
	eq(design.player.weapons, [spear] as Array[WeaponDef], "the player carries the spear, the design's own copy")
	check(spear != _base.player.weapons[0], "not the data file's")
	check(design.player_has_ability(spear.abilities[0]), "its abilities are the player's, through the weapon")
	design.set_weapon(sword, true)
	eq(design.player.weapons, [sword] as Array[WeaponDef], "with room for one, taking another swaps")
	design.player.max_weapons = 2
	design.set_weapon(bow, true)
	eq(design.player.weapons, [bow, sword] as Array[WeaponDef], "with room for two both are carried, in list order")
	var lance: AbilityDef = Design._by_id(design.abilities, &"lance")
	design.set_weapon_ability(sword, lance, true)
	eq(sword.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"l_strike", &"lance", &"loop"], "a weapon's abilities keep ability-list order")
	var game := Game.new(design.make_config(_base), design.room_text(), design.tiles, design.enemies)
	eq(game.state.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"piercing_shot", &"volley", &"l_strike", &"lance", &"loop"], "the game plays the abilities of the carried weapons")
	design.remove_ability(lance)
	eq(sword.abilities.size(), 2, "a deleted ability leaves its weapons")
	var fresh := WeaponDef.new()
	fresh.id = design.free_weapon_id()
	eq(fresh.id, &"weapon_1", "first free id")
	design.add_weapon(fresh)
	design.set_weapon(fresh, true)
	design.remove_weapon(fresh)
	check(not design.weapons.has(fresh) and not design.has_weapon(fresh), "removed everywhere")


func test_equipping_weapons() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	var spear := game.state.weapons[0]
	eq(spear.id, &"spear", "the shipped player carries the spear")
	var sword := load("res://data/weapons/sword.tres") as WeaponDef
	var staff := load("res://data/weapons/staff.tres") as WeaponDef
	var extra := AbilityDef.new()
	extra.id = &"extra"
	game.state.learn(extra)
	eq(game.state.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"spear_throw", &"spear_thrust", &"extra"], "the spear learns an ability")
	moves(game, "UU")
	check(game.state.last_trigger.has(&"spear_throw"), "the spear throw fired")
	game.state.equip(sword)
	eq(game.state.weapons, [sword] as Array[WeaponDef], "the sword replaces the spear")
	eq(game.state.abilities.map(func(a: AbilityDef) -> StringName: return a.id), [&"l_strike", &"loop"], "and so do its abilities; what the spear learned leaves with it")
	game.state.unequip(sword)
	eq([game.state.abilities.size(), game.state.can_learn(extra)], [0, false], "without a weapon there are no abilities and none can be learned")
	game.state.equip(sword)
	check(not game.state.last_trigger.has(&"spear_throw"), "the dropped weapon's triggers are forgotten")
	check(game.state.abilities[0] != sword.abilities[0], "the abilities are runtime copies")
	game.state.max_weapons = 2
	game.state.equip(spear)
	game.state.equip(sword)
	eq(game.state.weapons, [sword, spear] as Array[WeaponDef], "two fit; carrying one twice changes nothing")
	eq(game.state.abilities.size(), 4, "abilities of both")
	game.state.equip(staff)
	eq(game.state.weapons, [spear, staff] as Array[WeaponDef], "a third drops the one carried longest")


func test_moves_limit_the_weapon_pool() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	var staff := load("res://data/weapons/staff.tres") as WeaponDef
	var bow := load("res://data/weapons/bow.tres") as WeaponDef
	var sword := load("res://data/weapons/sword.tres") as WeaponDef
	var offer := EquipWeaponOption.new()
	var offered := func(weapon: WeaponDef) -> bool:
		offer.weapon = weapon
		return offer.is_available(game.state)
	eq([offered.call(sword), offered.call(staff), offered.call(bow)], [true, false, false], "a fighter is offered the sword only")
	eq(offered.call(game.state.weapons[0]), false, "never the weapon already carried")
	game.state.moves = (load("res://data/classes/mage.tres") as ClassDef).moves.duplicate()
	eq([offered.call(sword), offered.call(staff), offered.call(bow)], [true, true, false], "a mage also the staff")
	game.state.moves = (load("res://data/classes/ranger.tres") as ClassDef).moves.duplicate()
	eq([offered.call(sword), offered.call(staff), offered.call(bow)], [true, false, true], "a ranger also the bow")
	game.state.rules.moves_limit_pools = false
	eq(offered.call(staff), true, "everything when the rule is off")
	offer.weapon = staff
	offer.apply(game.state)
	eq(game.state.weapons, [staff] as Array[WeaponDef], "taking the offer equips it")
	eq(offer.get_description(game.state), "Arcane Bolt, Nova", "described by its abilities")


func shipped_weapons() -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	out.assign(ContentLoader.load_dir(_base.weapons_dir, WeaponDef))
	return out


func shipped_rarities() -> Array[Rarity]:
	var out: Array[Rarity] = []
	for res in ContentLoader.load_dir(_base.rarities_dir, Rarity):
		out.append(res.duplicate())
	return out


func rarity(id: StringName, roll_weight: float) -> Rarity:
	var out := Rarity.new()
	out.id = id
	out.roll_weight = roll_weight
	return out


func weapon_ids(weapons: Array) -> Array:
	var out := weapons.map(func(w: WeaponDef) -> String: return w.id)
	out.sort()
	return out


func test_shipped_rarities() -> void:
	var rarities := shipped_rarities()
	eq(rarities.map(func(r: Rarity) -> StringName: return r.id), [&"common", &"rare", &"legendary"], "three rarities, most common first")
	check(rarities[0].roll_weight > rarities[1].roll_weight and rarities[1].roll_weight > rarities[2].roll_weight, "rarer rolls less often")
	var known := rarities.map(func(r: Rarity) -> StringName: return r.id)
	check(shipped_weapons().all(func(w: WeaponDef) -> bool: return known.has(w.rarity)), "every shipped weapon has one of them")
	eq(WeaponDef.new().rarity, &"common", "a weapon is common unless it says otherwise")


func test_weapon_roll_picks_rarity_then_weapon() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	var weapons := shipped_weapons()
	var by_id := func(id: StringName) -> WeaponDef: return Design._by_id(weapons, id)
	eq(weapon_ids(WeaponPool.obtainable(weapons, game.state)), ["fan_of_knives", "halberd", "runeblade", "sword"],
			"a fighter with the spear can get the weapons they can walk and do not carry")
	var only := func(id: StringName) -> Array[Rarity]:
		return [rarity(&"common", float(id == &"common")), rarity(&"rare", float(id == &"rare")), rarity(&"legendary", float(id == &"legendary"))] as Array[Rarity]
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"common")).id, &"sword", "common rolled: the common weapon")
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"rare")).id, &"halberd", "rare rolled: the rare one, not the staff a fighter cannot walk")
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"legendary")).id, &"runeblade", "legendary rolled: the legendary one")

	game.state.equip(by_id.call(&"halberd"))
	eq(WeaponPool.roll_for(game.state, weapons, [rarity(&"common", 1.0), rarity(&"rare", 1000000.0)] as Array[Rarity]).rarity, &"common",
			"a rarity with nothing left to get is not rolled, however heavy")
	eq(WeaponPool.roll_for(game.state, weapons, [rarity(&"rare", 1.0)] as Array[Rarity]), null, "nothing to get: no weapon")
	eq(WeaponPool.roll_for(game.state, weapons, [] as Array[Rarity]), null, "no rarities: no weapon")
	eq(WeaponPool.roll([] as Array[WeaponDef], shipped_rarities(), game.state.rng), null, "no weapons: no weapon")

	var stray := WeaponDef.new()
	stray.rarity = &"mythic"
	eq(WeaponPool.roll([stray] as Array[WeaponDef], shipped_rarities(), game.state.rng), null, "a weapon of an unknown rarity is never rolled")

	game.state.moves = (load("res://data/classes/mage.tres") as ClassDef).moves.duplicate()
	eq(WeaponPool.roll_for(game.state, weapons, only.call(&"rare")).id, &"staff", "a mage carrying the halberd rolls the staff as rare")


func test_weapon_roll_chances() -> void:
	var sword := WeaponDef.new()
	var axe := WeaponDef.new()
	var staff := WeaponDef.new()
	staff.rarity = &"rare"
	var weapons: Array[WeaponDef] = [sword, axe, staff]
	var rarities: Array[Rarity] = [rarity(&"common", 3.0), rarity(&"rare", 1.0), rarity(&"legendary", 4.0)]
	var chances := WeaponPool.chances(weapons, rarities)
	eq([chances[sword], chances[axe], chances[staff]], [0.375, 0.375, 0.25],
			"rarity by weight among rarities with a weapon, then evenly within it")
	eq(WeaponPool.chances([] as Array[WeaponDef], rarities), {}, "nothing to roll, no chances")

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	var rolled_rare := 0
	const ROLLS := 4000
	for i in ROLLS:
		if WeaponPool.roll(weapons, rarities, rng) == staff:
			rolled_rare += 1
	check(absf(float(rolled_rare) / ROLLS - 0.25) < 0.03, "rolls follow the chances (rare in %d of %d)" % [rolled_rare, ROLLS])


func test_design_rarities() -> void:
	var design := Design.from_defaults(_base)
	eq(design.rarities.map(func(r: Rarity) -> StringName: return r.id), [&"common", &"rare", &"legendary"], "the shipped rarities")
	check(design.rarities[0] != ContentLoader.load_dir(_base.rarities_dir, Rarity)[0], "as the design's own copies")
	eq(weapon_ids(design.rollable_weapons()), ["fan_of_knives", "halberd", "runeblade", "sword"], "what the design's player can roll")
	var chances := design.weapon_roll_chances()
	eq([roundi(chances[design.weapon_by_id(&"sword")] * 100.0), roundi(chances[design.weapon_by_id(&"fan_of_knives")] * 100.0)], [35, 35], "the two common weapons share the common weight")
	design.rarity_by_id(&"common").roll_weight = 0.0
	design.rarity_by_id(&"legendary").roll_weight = 0.0
	var rng := RandomNumberGenerator.new()
	eq(design.roll_weapon(rng).id, &"halberd", "the design rolls with its own weights")
	design.weapon_by_id(&"halberd").rarity = &"common"
	eq(design.roll_weapon(rng), null, "and its own rarities per weapon")


func test_design_from_before_rarities_is_upgraded() -> void:
	var path := "user://_test_design_v5.tres"
	var old := Design.from_defaults(_base)
	old.version = 5
	old.rarities.clear()
	old.remove_weapon(old.weapon_by_id(&"halberd"))
	old.remove_weapon(old.weapon_by_id(&"runeblade"))
	old.weapon_by_id(&"staff").rarity = &"common"
	old.weapon_by_id(&"sword").display_name = "My Sword"
	eq(old.save(path), OK, "saved as it was before rarities")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq([loaded.version, loaded.rarities.size()], [Design.VERSION, 3], "current, with the default rarities")
	eq(weapon_ids(loaded.weapons), ["bow", "fan_of_knives", "halberd", "runeblade", "spear", "staff", "sword"], "the new default weapons are added")
	eq([loaded.weapon_by_id(&"staff").rarity, loaded.weapon_by_id(&"sword").display_name], [&"rare", "My Sword"], "known weapons get their rarity and keep their edits")
	check(loaded.weapon_by_id(&"halberd").abilities.all(func(a: AbilityDef) -> bool: return loaded.abilities.has(a)), "new weapons use the design's own abilities")
	eq(weapon_ids(loaded.rollable_weapons()), ["fan_of_knives", "halberd", "runeblade", "sword"], "and it rolls")


func test_shipped_weapons_play() -> void:
	var mage := make(OPEN_ROOM, NO_KILL_WIN)
	mage.state.moves = (load("res://data/classes/mage.tres") as ClassDef).moves.duplicate()
	mage.state.equip(load("res://data/weapons/staff.tres"))
	var fired := record_abilities(mage)
	mage.try_move(U)
	mage.try_offset(Vector2i.ZERO)
	eq(fired.get(2), ["Arcane Bolt"], "step and stand: arcane bolt")
	mage.try_offset(Vector2i.ZERO)
	eq(fired.get(3), ["Nova"], "stand twice: nova, sharing the bolt's stand")

	var ranger := make(OPEN_ROOM, NO_KILL_WIN)
	ranger.state.moves = (load("res://data/classes/ranger.tres") as ClassDef).moves.duplicate()
	ranger.state.equip(load("res://data/weapons/bow.tres"))
	fired = record_abilities(ranger)
	ranger.try_offset(Vector2i(1, -1))
	ranger.try_offset(Vector2i(1, -1))
	eq(fired.get(2), ["Piercing Shot"], "two diagonal steps the same way: piercing shot")
	ranger.try_offset(Vector2i(-1, 1))
	ranger.try_offset(Vector2i(-1, -1))
	eq(fired.get(4), ["Volley"], "a zigzag: volley")


func test_moves_limit_the_ability_pool() -> void:
	var diagonal_only := """
.....
.....
..PA.
.....
"""
	var lance := load("res://data/abilities/lance.tres") as AbilityDef
	var game := make(diagonal_only, NO_KILL_WIN)
	eq(game.state.is_in_pool(lance), true, "a stepping player can walk the lance")
	var diagonal := load("res://data/moves/diagonal.tres") as MoveDef
	game.state.moves = [diagonal] as Array[MoveDef]
	eq(game.state.is_in_pool(lance), false, "a player who only moves diagonally cannot")
	game.state.moves.append(MoveDef.step())
	moves(game, "R")
	eq(game.state.current_choice().options.size(), 2, "with steps the pickup offers both abilities")

	game = make(diagonal_only, NO_KILL_WIN)
	game.state.moves = [diagonal] as Array[MoveDef]
	var slanted := AbilityDef.new()
	slanted.id = &"slanted"
	slanted.sequence = [Vector2i(1, 1), Vector2i(1, 1)] as Array[Vector2i]
	var offer := GainAbilityOption.new()
	offer.ability = slanted
	eq(offer.is_available(game.state), true, "a diagonal pattern is offered to them")
	offer.ability = lance
	eq(offer.is_available(game.state), false, "the lance is not")
	game.state.rules.moves_limit_pools = false
	eq(offer.is_available(game.state), true, "unless the rule is switched off")


# --- runs --------------------------------------------------------------------

## Walks onto the exit of a "PE..." room and takes the first reward offered.
func clear_room(game: Game) -> void:
	moves(game, "R")
	while game.state.current_choice() != null:
		game.choose(0)


func test_run_moves_on_to_the_next_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	eq(game.run.room_number, 1, "a run starts in room 1")
	eq(game.state.run, game.run, "the room knows its run")
	eq(game.next_room(), false, "no next room while the room is played")
	clear_room(game)
	eq(game.can_enter_next_room(), true, "a cleared room opens the next")
	eq(game.is_run_complete(), false, "not the last room yet")
	var cleared := game.state
	eq(game.next_room(), true, "next room")
	check(game.state != cleared, "with a new state")
	eq([game.run.room_number, game.state.status, game.state.player.pos], [2, GameState.Status.PLAYING, Vector2i(0, 0)], "room 2 from its start")
	eq(game.state.run, game.run, "the same run")


func test_run_carries_health_and_abilities_over() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 0})
	game.state.player.max_hp = 5
	game.state.player.hp = 2
	var upgraded := game.state.abilities[0]
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq([game.state.player.hp, game.state.player.max_hp], [2, 5], "health is kept, not healed")
	eq(game.state.abilities[0], upgraded, "the same ability instances")
	eq(game.state.abilities.size(), 2, "all abilities")
	check(not game.state.moves.is_empty(), "moves are kept")


func test_run_carries_weapons_and_classes_over() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	game.config.rewards = null
	var sword: WeaponDef = load("res://data/weapons/sword.tres")
	var ranger: ClassDef = load("res://data/classes/ranger.tres")
	game.state.equip(sword)
	game.state.classes.append(ranger)
	game.state.moves.append_array(ranger.moves)
	game.state.abilities[0].effects[0].amount += 1
	var upgraded := game.state.abilities[0]
	moves(game, "R")
	game.next_room()
	eq(game.state.weapons, [sword] as Array[WeaponDef], "the weapon picked up, not the starting one")
	check(game.state.classes.has(ranger) and game.state.moves.has(ranger.moves[0]), "the class and its moves")
	eq(game.state.abilities[0], upgraded, "the upgraded ability")
	check(game.state.weapon_abilities[sword].all(func(a: AbilityDef) -> bool: return game.state.abilities.has(a)), "the abilities still belong to the weapon")
	game.state.unequip(sword)
	eq(game.state.abilities.size(), 0, "so dropping it takes them along")


func test_run_waits_for_open_choices() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.config.rewards = null
	moves(game, "R")
	game.state.offer_choice(Choice.new("Test", [ChoiceOption.new()] as Array[ChoiceOption]))
	eq(game.next_room(), false, "a choice still open blocks the next room")
	game.choose(0)
	eq(game.next_room(), true, "free once it is picked")


func test_run_completes_after_its_last_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 2})
	clear_room(game)
	game.next_room()
	moves(game, "R")
	eq(game.is_run_complete(), true, "the last room completes the run")
	eq(game.next_room(), false, "there is no room after it")


func test_endless_run_never_completes() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 0})
	for i in 5:
		clear_room(game)
		eq(game.next_room(), true, "room %d leads on" % (i + 1))
	eq(game.run.room_number, 6, "room counter")


func test_restart_begins_a_new_run() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.player.hp = 1
	clear_room(game)
	game.next_room()
	game.restart()
	eq([game.run.room_number, game.state.player.hp], [1, game.state.player.max_hp], "room 1 at full health")


func test_lost_room_does_not_lead_on() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.lose("test")
	eq(game.can_enter_next_room(), false, "a lost room ends the run")


# --- items -------------------------------------------------------------------

func item(effect: ItemEffect, id := &"test_item") -> ItemDef:
	var def := ItemDef.new()
	def.id = id
	def.display_name = "Test Item"
	def.effects = [effect] as Array[ItemEffect]
	return def


func max_health(amount: int) -> MaxHealthEffect:
	var effect := MaxHealthEffect.new()
	effect.amount = amount
	return effect


func shield(amount: int) -> ShieldEffect:
	var effect := ShieldEffect.new()
	effect.amount = amount
	return effect


func test_item_goes_into_the_inventory() -> void:
	var game := classic("P..")
	var heart := item(max_health(2))
	var gained := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"item_gained":
			gained.append(data.item))
	game.state.gain_item(heart)
	eq(game.run.items, [heart] as Array[ItemDef], "in the run's inventory")
	eq(gained, [heart], "announced")


func test_max_health_item_adds_filled_points() -> void:
	var game := classic("P..")
	var before := game.state.player.max_hp
	game.state.player.hp = 1
	game.state.gain_item(item(max_health(2)))
	eq([game.state.player.max_hp, game.state.player.hp], [before + 2, 3], "two more, both filled")


func test_max_health_item_lasts_the_run() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	var before := game.state.player.max_hp
	game.state.gain_item(item(max_health(1)))
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.player.max_hp, before + 1, "still there in the next room, and not applied twice")
	eq(game.run.items.size(), 1, "the inventory carries over")


func test_shield_blocks_damage_first() -> void:
	var game := classic("P..")
	game.state.gain_item(item(shield(2)))
	eq(game.state.player.shield, 2, "shield right away")
	var hp := game.state.player.hp
	game.state.damage_unit(game.state.player, 1)
	eq([game.state.player.shield, game.state.player.hp], [1, hp], "first point blocked")
	game.state.damage_unit(game.state.player, 3)
	eq([game.state.player.shield, game.state.player.hp], [0, hp - 2], "the rest goes through")


func test_shield_is_never_recovered_and_carries_over() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.gain_item(item(shield(2)))
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.player.shield, 1, "one used up")
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.player.shield, 1, "what is left carries over, nothing comes back")


func test_room_shield_adds_up_from_room_to_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 4})
	var per_room := shield(1)
	per_room.every_room = true
	game.state.gain_item(item(per_room))
	eq(game.state.player.shield, 0, "nothing on gaining it")
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.player.shield, 1, "one at the start of the next room")
	moves(game, "R")
	game.next_room()
	eq(game.state.player.shield, 2, "and one more in the room after")


func test_restart_empties_the_inventory() -> void:
	var game := classic("P..")
	game.state.gain_item(item(shield(1)))
	game.restart()
	eq([game.run.items.size(), game.state.player.shield], [0, 0], "a new run starts without items")


func test_gain_item_option() -> void:
	var game := classic("P..")
	var heart := item(max_health(1))
	var option := GainItemOption.new()
	option.item = heart
	game.state.offer_choice(Choice.new("Pick", [option] as Array[ChoiceOption]))
	game.choose(0)
	eq(game.run.items, [heart] as Array[ItemDef], "picked into the inventory")


func test_shipped_items_load() -> void:
	var game := Game.new(_base)
	var ids := game.item_types.map(func(i: ItemDef) -> StringName: return i.id)
	eq(ids, [&"bag_of_dice", &"bomb", &"breakfast", &"buckler", &"close_combat_manual", &"fighting_spirit", &"four_leaf_clover", &"giants_heart", &"glasses", &"healing_potion", &"heart_charm", &"hourglass", &"jar_of_snails", &"momentum", &"plated_armor", &"shiny_sneakers", &"shockwave_amulet", &"spinach", &"teleport_scroll", &"thunder_horn", &"vikings_amulet", &"walking_stick", &"wide_cloak"], "all items in data/items")
	for def: ItemDef in game.item_types:
		check(def.describe() != "", "%s has a description" % def.id)


# --- active items and consumables ---------------------------------------------

func usable(kind: ItemDef.Kind, effect: ItemEffect, id := &"usable", cooldown := 0) -> ItemDef:
	var def := item(effect, id)
	def.kind = kind
	def.cooldown = cooldown
	return def


func area_damage(amount: int, radius: int) -> AreaDamageEffect:
	var effect := AreaDamageEffect.new()
	effect.amount = amount
	effect.radius = radius
	return effect


func heal(amount: int) -> HealEffect:
	var effect := HealEffect.new()
	effect.amount = amount
	return effect


func test_active_item_cools_down_in_turns() -> void:
	var game := make("P......\n.......\n......c", NO_KILL_WIN)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	eq(game.use_item(amulet), true, "used")
	eq(game.state.cooldown_left(amulet), 2, "cooling down")
	eq(game.use_item(amulet), false, "not again right away")
	moves(game, "RL") # one turn
	eq(game.state.cooldown_left(amulet), 1, "one turn less")
	moves(game, "R") # half a turn does not count
	eq(game.state.cooldown_left(amulet), 1, "only whole turns count")
	moves(game, "L")
	eq(game.can_use_item(amulet), true, "ready after two turns")
	eq(game.run.items.has(amulet), true, "an active item stays")


func test_using_an_item_is_free() -> void:
	var game := make("P......\n.......\n......c", NO_KILL_WIN)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	moves(game, "R")
	var before := [game.state.turn_count, game.state.turn_step, game.state.history.size(), game.state.step_count]
	game.use_item(amulet)
	eq([game.state.turn_count, game.state.turn_step, game.state.history.size(), game.state.step_count], before, "no step, no move, same turn")


func test_item_use_can_cost_a_move() -> void:
	var o := NO_KILL_WIN.duplicate()
	o["item_use_costs_a_move"] = true
	var game := make("P......\n.......\n......c", o)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	game.use_item(amulet)
	eq([game.state.turn_step, game.state.step_count, game.state.history.size()], [1, 1, 0], "a step of the turn, but no move in the history")


func test_cooldowns_are_ready_in_a_new_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.config.rewards = null
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 9)
	game.state.gain_item(amulet)
	game.use_item(amulet)
	moves(game, "R")
	game.next_room()
	eq(game.can_use_item(amulet), true, "ready at room start")


func test_consumable_is_used_up() -> void:
	var game := classic("P..")
	var potion := usable(ItemDef.Kind.CONSUMABLE, heal(2), &"potion")
	game.state.gain_item(potion)
	eq(game.can_use_item(potion), false, "healing at full health is pointless")
	game.state.player.hp = 1
	eq(game.use_item(potion), true, "used")
	eq(game.state.player.hp, 3, "healed")
	eq(game.run.items.has(potion), false, "gone")


func test_area_damage_hits_around_the_player() -> void:
	var game := classic("....c\n.cP..\n.....", NO_KILL_WIN)
	var bomb := usable(ItemDef.Kind.CONSUMABLE, area_damage(1, 1))
	game.state.gain_item(bomb)
	var near := game.state.enemy_at(Vector2i(1, 1))
	var far := game.state.enemy_at(Vector2i(4, 0))
	game.use_item(bomb)
	eq([near.hp, far.hp], [near.max_hp - 1, far.max_hp], "only the one next to you")


func test_area_damage_can_win_the_room() -> void:
	var game := classic("PE.....\n.c.....", {"rooms_per_run": 3})
	var bomb := usable(ItemDef.Kind.CONSUMABLE, area_damage(9, 1))
	game.state.gain_item(bomb)
	game.use_item(bomb)
	eq(game.state.status, GameState.Status.WON, "the last enemy died")
	check(game.state.current_choice() != null, "rewards are offered")


func test_area_stun() -> void:
	var game := classic("P.c\n...\n...", NO_KILL_WIN)
	var horn := AreaStunEffect.new()
	horn.turns = 2
	horn.radius = 2
	var def := usable(ItemDef.Kind.ACTIVE, horn, &"horn", 5)
	game.state.gain_item(def)
	game.use_item(def)
	eq(game.state.enemies[0].stun, 2, "stunned")


func test_teleport_lands_on_a_free_tile() -> void:
	var game := classic("P#\n^E\n..", NO_KILL_WIN)
	var scroll := usable(ItemDef.Kind.CONSUMABLE, TeleportEffect.new())
	game.state.gain_item(scroll)
	moves(game, "D")
	moves(game, "U")
	var history := game.state.history.duplicate()
	game.use_item(scroll)
	check(game.state.player.pos in [Vector2i(0, 2), Vector2i(1, 2)], "on plain floor, not wall, hazard or exit (got %s)" % game.state.player.pos)
	eq(game.state.history, history, "the move history is untouched")


func test_hourglass_restarts_the_room_as_entered() -> void:
	var game := make("PE..\n....\n...c", {"rooms_per_run": 3, "win_on_all_enemies_dead": false})
	game.config.rewards = null
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	var potion := usable(ItemDef.Kind.CONSUMABLE, heal(1), &"potion")
	game.state.gain_item(glass)
	game.state.gain_item(potion)
	game.state.player.hp = 2
	moves(game, "R")
	game.next_room() # the items are there when room 2 starts
	var start_hp := game.state.player.hp
	var damage: int = game.state.abilities[0].effects[0].amount
	# Change the room: move, lose health, use the potion, upgrade an ability.
	moves(game, "DD")
	game.state.player.hp = 1
	game.use_item(potion)
	game.state.abilities[0].effects[0].amount += 5
	var old := game.state
	eq(game.use_item(glass), true, "used")
	check(game.state != old, "a new room state")
	eq([game.state.player.pos, game.state.player.hp, game.state.history.size()], [Vector2i(0, 0), start_hp, 0], "back to the start")
	eq(game.state.abilities[0].effects[0].amount, damage, "the upgrade is undone")
	var weapon: WeaponDef = game.state.weapons[0]
	check(game.state.weapon_abilities[weapon].all(func(a: AbilityDef) -> bool: return game.state.abilities.has(a)), "the abilities still belong to the weapon")
	eq(game.run.items.has(potion), true, "the potion is back")
	eq(game.run.items.has(glass), false, "the hourglass is gone")
	game.state.player.hp = 1
	game.use_item(potion)
	game.state.abilities[0].effects[0].amount += 5
	eq(game.use_item(glass), false, "and cannot be used again")


func test_full_slots_ask_what_to_replace() -> void:
	var game := classic("P..", NO_KILL_WIN)
	var first := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"first", 3)
	var second := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"second", 3)
	game.state.gain_item(first)
	game.use_item(first)
	game.state.gain_item(second)
	var choice := game.state.current_choice()
	check(choice != null, "a choice opens")
	if choice == null:
		return
	eq(choice.options.size(), 2, "give up the old one, or leave the new one")
	eq(game.run.items, [first] as Array[ItemDef], "nothing changes before the pick")
	game.choose(0)
	eq(game.run.items, [second] as Array[ItemDef], "replaced")
	eq(game.can_use_item(second), true, "the new one is ready")


func test_full_slots_leave_the_new_item() -> void:
	var game := classic("P..", {"consumable_slots": 1})
	var a := usable(ItemDef.Kind.CONSUMABLE, area_damage(1, 1), &"a")
	var b := usable(ItemDef.Kind.CONSUMABLE, area_damage(1, 1), &"b")
	game.state.gain_item(a)
	game.state.gain_item(b)
	game.choose(1)
	eq(game.run.items, [a] as Array[ItemDef], "kept the old one")


func test_passive_items_have_no_slot_limit() -> void:
	var game := classic("P..")
	for i in 5:
		game.state.gain_item(item(max_health(1)))
	eq([game.run.items.size(), game.state.current_choice()], [5, null], "no question asked")


func test_no_item_use_during_a_choice_or_the_enemy_phase() -> void:
	var game := make("P......\n.......\n..c....", NO_KILL_WIN)
	var amulet := usable(ItemDef.Kind.ACTIVE, area_damage(1, 1), &"amulet", 2)
	game.state.gain_item(amulet)
	game.state.offer_choice(Choice.new("Test", [ChoiceOption.new()] as Array[ChoiceOption]))
	eq(game.can_use_item(amulet), false, "not while a choice is open")
	game.choose(0)
	game.pause_before_enemies = true
	moves(game, "RR")
	check(game.is_enemy_phase_pending(), "enemy phase pending")
	eq(game.can_use_item(amulet), false, "not during the enemy phase")


func test_passive_items_cannot_be_used() -> void:
	var game := classic("P..")
	var heart := item(max_health(1))
	game.state.gain_item(heart)
	eq(game.use_item(heart), false, "nothing to use")


# --- end of room rewards -----------------------------------------------------

func rarity_item(id: StringName, rarity: StringName) -> ItemDef:
	var def := item(max_health(1), id)
	def.rarity = rarity
	return def


func tiers(weights: Dictionary) -> Array[Rarity]:
	var out: Array[Rarity] = []
	for id: StringName in weights:
		var rarity := Rarity.new()
		rarity.id = id
		rarity.roll_weight = weights[id]
		out.append(rarity)
	return out


func test_draw_item_rolls_rarity_then_pool() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var common := rarity_item(&"c", &"common")
	var rare := rarity_item(&"r", &"rare")
	var pool: Array[ItemDef] = [common, rare]
	var only_rare := tiers({&"common": 0.0, &"rare": 1.0})
	eq(RewardTable.draw_item(pool, only_rare, rng), rare, "rare rolled, rare drawn")
	eq(RewardTable.draw_item(pool, tiers({&"common": 1.0, &"rare": 0.0}), rng), common, "common rolled, common drawn")
	eq(RewardTable.draw_item(pool, tiers({&"common": 1.0, &"legendary": 50.0}), rng), common, "a rarity with no item is left out")
	eq(RewardTable.draw_item(pool, tiers({&"common": 1.0, &"rare": 1.0}), rng, [rare] as Array[ItemDef]), common, "taken items are skipped")
	eq(RewardTable.draw_item(pool, only_rare, rng, pool), null, "nothing left")


func test_rarity_pool_factors() -> void:
	var common := rarity_item(&"c", &"common")
	var rare := rarity_item(&"r", &"rare")
	var rarities := tiers({&"common": 3.0, &"rare": 1.0})
	eq(RarityPool.chances([common, rare], rarities), {common: 0.75, rare: 0.25}, "by roll weight")
	eq(RarityPool.chances([common, rare], rarities, {&"rare": 3.0}), {common: 0.5, rare: 0.5}, "rare weighs three times as much")


func test_cleared_room_offers_rewards() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	game.state.player.hp = 1
	moves(game, "R")
	var choice := game.state.current_choice()
	check(choice != null, "a reward choice opens")
	if choice == null:
		return
	var kinds := choice.options.map(func(o: ChoiceOption) -> String: return o.get_script().get_global_name())
	eq(kinds, ["GainItemOption", "GainItemOption", "EquipWeaponOption", "UpgradeAbilityOption", "HealOption"], "two items, a weapon, an upgrade and healing")
	check(choice.options[0].item != choice.options[1].item, "two different items")
	eq(game.can_enter_next_room(), false, "the choice comes before the next room")
	game.choose(4)
	eq(game.state.player.hp, 3, "healed by 2")
	eq(game.state.current_choice(), null, "offered only once")
	eq(game.can_enter_next_room(), true, "then on")


func test_reward_weapon_fits_the_class() -> void:
	# The Fighter only steps: no Staff (needs standing still), no Bow
	# (needs diagonals), and not the Spear already carried.
	var seen := {}
	for seed in 40:
		var game := make("PE.....c", {"rooms_per_run": 3})
		game.state.rng.seed = seed
		moves(game, "R")
		for o in game.state.current_choice().options:
			if o is EquipWeaponOption:
				seen[o.weapon.id] = true
	check(not seen.has(&"staff") and not seen.has(&"bow") and not seen.has(&"spear"), "only weapons a Fighter can use (got %s)" % [seen.keys()])
	check(seen.has(&"sword") and seen.has(&"fan_of_knives"), "the common ones come up")


func test_picking_a_reward_weapon_swaps_the_weapon() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	moves(game, "R")
	var choice := game.state.current_choice()
	var index := choice.options.find(choice.options.filter(func(o: ChoiceOption) -> bool: return o is EquipWeaponOption)[0])
	var weapon: WeaponDef = choice.options[index].weapon
	game.choose(index)
	eq(game.state.weapons, [weapon] as Array[WeaponDef], "carries the new weapon")
	game.next_room()
	eq(game.state.weapons, [weapon] as Array[WeaponDef], "and keeps it in the next room")


func test_healing_is_not_offered_at_full_health() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	moves(game, "R")
	var choice := game.state.current_choice()
	check(choice != null and not choice.options.any(func(o: ChoiceOption) -> bool: return o is HealOption), "no healing")


func test_last_room_offers_no_reward() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 1})
	moves(game, "R")
	eq([game.is_run_complete(), game.state.current_choice()], [true, null], "the run is over, nothing to pick")


func test_lost_room_offers_no_reward() -> void:
	var game := classic("P..", {"rooms_per_run": 3})
	game.state.lose("test")
	game.try_move(R)
	eq(game.state.current_choice(), null, "no reward")


func test_flawless_means_no_health_lost() -> void:
	var game := classic("P..")
	eq(game.state.is_flawless(), true, "a fresh room")
	game.state.gain_item(item(shield(1)))
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.is_flawless(), true, "a blocked hit keeps it")
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.is_flawless(), false, "lost health ends it")


func test_flawless_rolls_on_better_odds() -> void:
	var game := classic("P..")
	var table := RewardTable.new()
	table.flawless_weight_factors = {&"rare": 2.0}
	eq(table.factors_for(game.state), {&"rare": 2.0}, "flawless")
	game.state.damage_unit(game.state.player, 1)
	eq(table.factors_for(game.state), {}, "not flawless")


func test_reward_upgrade_fits_owned_abilities() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	moves(game, "R")
	var choice := game.state.current_choice()
	var upgrade: UpgradeAbilityOption = null
	if choice != null:
		for o in choice.options:
			if o is UpgradeAbilityOption:
				upgrade = o
	check(upgrade != null, "one upgrade on offer")
	if upgrade == null:
		return
	check(upgrade.ability_id in [&"spear_throw", &"spear_thrust"], "for a spear attack, not Lance or Zigzag")
	var damage: Variant = game.state.find_ability(upgrade.ability_id).effects[0].amount
	game.choose(choice.options.find(upgrade))
	eq(game.state.find_ability(upgrade.ability_id).effects[0].amount, damage + 1, "one more damage")


func test_pick_available_draws_without_repeats() -> void:
	var game := classic("P..")
	var a := ChoiceOption.new()
	var b := ChoiceOption.new()
	var heal := HealOption.new() # unavailable at full health
	var picked := RewardTable.pick_available([a, b, heal] as Array[ChoiceOption], 5, game.state)
	eq(picked.size(), 2, "only the available ones")
	check(picked.has(a) and picked.has(b), "each once")


func test_shipped_rewards() -> void:
	var rewards: RewardTable = _base.rewards
	check(rewards != null, "the game has a reward table")
	if rewards == null:
		return
	var game := Game.new(_base)
	for item_def: ItemDef in game.item_types:
		check(game.rarity_by_id(item_def.rarity) != null, "%s has a known rarity" % item_def.id)
	for id: StringName in rewards.flawless_weight_factors:
		check(game.rarity_by_id(id) != null, "flawless factor for a known rarity: %s" % id)
	check(rewards.extra_options.any(func(o: ChoiceOption) -> bool: return o is HealOption), "healing on offer")


# --- the first item pool (2026-12-13) ------------------------------------------

func shipped_item(id: String) -> ItemDef:
	return load("res://data/items/%s.tres" % id)


func test_first_pool_items_are_shipped_with_their_rarity() -> void:
	var expected := {
		"glasses": &"common", "walking_stick": &"common", "breakfast": &"common",
		"plated_armor": &"common", "jar_of_snails": &"common",
		"four_leaf_clover": &"rare", "shiny_sneakers": &"rare", "wide_cloak": &"rare",
		"vikings_amulet": &"legendary",
	}
	for id: String in expected:
		var def := shipped_item(id)
		check(def != null, "%s loads" % id)
		if def != null:
			eq([def.rarity, def.kind], [expected[id], ItemDef.Kind.PASSIVE], "%s: rarity, passive" % id)


func test_glasses_widen_vision_in_every_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.gain_item(shipped_item("glasses"))
	eq(game.state.vision_radius, 12.0, "six more")
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.vision_radius, 12.0, "in the next room too, not stacked")


func test_glasses_do_not_see_through_walls() -> void:
	var game := classic("P.#.......c", NO_KILL_WIN)
	game.state.gain_item(shipped_item("glasses"))
	eq(game.state.is_visible(Vector2i(10, 0)), false, "the wall still blocks sight")


func test_walking_stick_heals_every_n_moves() -> void:
	var game := classic(OPEN_ROOM, NO_KILL_WIN)
	var stick := item(WalkHealEffect.new(), &"stick")
	stick.effects[0].steps = 3
	game.state.gain_item(stick)
	game.state.player.hp = 1
	game.state.moves.append(load("res://data/moves/stay.tres"))
	moves(game, "RL")
	game.try_offset(Vector2i.ZERO)
	eq([game.state.player.hp, game.run.counter(&"stick")], [1, 2], "standing still does not count")
	moves(game, "R")
	eq([game.state.player.hp, game.run.counter(&"stick")], [2, 0], "the third move heals one")
	game.state.player.hp = game.state.player.max_hp
	moves(game, "LRL")
	eq([game.state.player.hp, game.run.counter(&"stick")], [game.state.player.max_hp, 0], "at full health the heal is lost")


func test_walking_stick_count_runs_on_into_the_next_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.gain_item(shipped_item("walking_stick"))
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.run.counter(&"walking_stick"), 1, "the step into the exit counted and carried over")


func test_breakfast_adds_a_filled_health_point() -> void:
	var game := classic("P..")
	var before := game.state.player.max_hp
	game.state.player.hp = 1
	game.state.gain_item(shipped_item("breakfast"))
	eq([game.state.player.max_hp, game.state.player.hp], [before + 1, 2], "one more, filled")


func test_plated_armor_is_four_shield_that_lasts() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.gain_item(shipped_item("plated_armor"))
	eq(game.state.player.shield, 4, "four shield")
	var hp := game.state.player.hp
	game.state.damage_unit(game.state.player, 1)
	eq([game.state.player.shield, game.state.player.hp, game.state.is_flawless()], [3, hp, true], "blocked, still flawless")
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.player.shield, 3, "three left in the next room")


func test_hourglass_puts_the_shield_back() -> void:
	var game := make("PE..\n....\n...c", {"rooms_per_run": 3, "win_on_all_enemies_dead": false})
	game.config.rewards = null
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	game.state.gain_item(glass)
	game.state.gain_item(shipped_item("plated_armor"))
	game.state.gain_item(shipped_item("walking_stick"))
	moves(game, "R")
	game.next_room()
	var counted := game.run.counter(&"walking_stick")
	game.state.damage_unit(game.state.player, 2)
	moves(game, "DD")
	game.use_item(glass)
	eq(game.state.player.shield, 4, "shield as on entering the room")
	eq(game.run.counter(&"walking_stick"), counted, "the walking stick's count too")


func test_jar_of_snails_leaves_a_trail_for_three_enemy_phases() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	game.state.gain_item(shipped_item("jar_of_snails"))
	moves(game, "R") # leaves (1, 3) in turn 1
	check(game.state.slime_trail.has(Vector2i(1, 3)), "the tile stepped off is trail")
	check(not game.state.slime_trail.has(Vector2i(2, 3)), "the tile stood on is not")
	var fresh := make(OPEN_ROOM, NO_KILL_WIN)
	fresh.state.gain_item(shipped_item("jar_of_snails"))
	moves(fresh, "RU")
	check(fresh.state.slime_trail.has(Vector2i(1, 3)), "still there after the enemy phase of its own turn")
	moves(fresh, "RU")
	check(fresh.state.slime_trail.has(Vector2i(1, 3)), "and after the next one")
	moves(fresh, "RU")
	check(not fresh.state.slime_trail.has(Vector2i(1, 3)), "gone after the third (turn N, N+1, N+2)")


func test_jar_of_snails_stuns_an_enemy_walking_along_the_trail() -> void:
	var game := make(".....\n.....\n.....\nP...c", NO_KILL_WIN)
	game.state.gain_item(shipped_item("jar_of_snails"))
	var chaser := game.state.enemies[0]
	game.state.slime_trail[Vector2i(4, 3)] = 9
	game.state.slime_trail[Vector2i(3, 3)] = 9
	game.state.try_move_enemy(chaser, Vector2i(3, 3))
	eq(chaser.stun, 1, "trail to trail: stunned for one turn")
	game.state.try_move_enemy(chaser, Vector2i(2, 3))
	chaser.stun = 0
	game.state.try_move_enemy(chaser, Vector2i(2, 2))
	eq(chaser.stun, 0, "off the trail: nothing")
	game.state.slime_trail[Vector2i(2, 2)] = 9
	game.state.slime_trail[Vector2i(2, 1)] = 9
	game.state.try_move_enemy(chaser, Vector2i(2, 1))
	eq(chaser.stun, 1, "the tiles are not used up")


func test_shiny_sneakers_give_an_extra_step() -> void:
	var game := make(OPEN_ROOM + "\n....c", NO_KILL_WIN)
	var sneakers := item(ExtraMoveChanceEffect.new(), &"sneakers")
	sneakers.effects[0].chance = 1.0
	game.state.gain_item(sneakers)
	var notes := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"item_note":
			notes.append(data.text))
	moves(game, "RL")
	eq([game.state.turn_count, game.state.turn_moves], [1, 3], "the next turn starts with three moves")
	eq(notes.size(), 1, "and says so in the log")
	moves(game, "RL")
	eq([game.state.turn_count, game.state.turn_step], [1, 2], "two moves in, the turn goes on")
	moves(game, "R")
	eq(game.state.turn_count, 2, "the third move ends it")


func test_shiny_sneakers_roll_in_the_first_turn_of_a_room() -> void:
	var game := make("PE.....c", {"rooms_per_run": 3})
	var sneakers := item(ExtraMoveChanceEffect.new(), &"sneakers")
	sneakers.effects[0].chance = 1.0
	game.state.gain_item(sneakers)
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.turn_moves, 3, "rolled before the first move")


func test_shiny_sneakers_chance() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	game.state.gain_item(shipped_item("shiny_sneakers"))
	var extra := 0
	for i in 400:
		game.state.start_turn()
		extra += game.state.turn_moves - 2
	check(extra > 20 and extra < 60, "about one turn in ten (got %d of 400)" % extra)


func test_wide_cloak_shortens_activation_range() -> void:
	var game := make("P....\n.....\n.....\n.....\n....c", NO_KILL_WIN)
	game.state.gain_item(shipped_item("wide_cloak"))
	eq(game.state.enemies[0].active, false, "idle at a distance of 5.7")
	moves(game, "DR") # distance 4.2: inside 5, outside 3
	eq(game.state.enemies[0].active, false, "not noticed at 4.2 with the cloak")
	moves(game, "DR") # distance 2.8
	eq(game.state.enemies[0].active, true, "noticed within 3")


func test_vikings_amulet_refreshes_moves_on_a_kill() -> void:
	var room := ".c.\n...\n.c.\n...\n...\n.P.\n...\nc.."
	var game := make(room, NO_KILL_WIN)
	game.state.gain_item(shipped_item("vikings_amulet"))
	var far := game.state.enemies[2]
	far.active = true
	var far_pos := far.pos
	for e in game.state.enemies.slice(0, 2):
		e.hp = 1
	moves(game, "UU") # the spear throw on the turn's last move kills both
	eq(game.state.enemies.size(), 1, "two killed by one throw")
	eq([game.state.turn_count, game.state.turn_step, game.state.turn_moves], [0, 2, 5], "refreshed to two more, plus one for the second kill")
	eq(far.pos, far_pos, "the enemies have not acted")
	moves(game, "RLR")
	eq(game.state.turn_count, 1, "five moves, then the turn ends")
	eq(game.state.turn_moves, 2, "the next turn is normal again")


func test_vikings_amulet_refills_to_what_the_turn_started_with() -> void:
	var game := make(OPEN_ROOM + "\n..c..", NO_KILL_WIN)
	game.state.gain_item(shipped_item("vikings_amulet"))
	var bomb := usable(ItemDef.Kind.CONSUMABLE, area_damage(9, 9), &"bomb")
	game.state.gain_item(bomb)
	game.state.turn_moves = 3 # as if the sneakers had fired
	game.state.turn_max_moves = 3
	moves(game, "R")
	game.use_item(bomb) # a free item kill, between two moves
	eq([game.state.turn_step, game.state.turn_moves], [1, 4], "three moves left again")


func test_rarity_boost_goes_one_tier_up() -> void:
	var c := rarity_item(&"c", &"common")
	var r := rarity_item(&"r", &"rare")
	var l := rarity_item(&"l", &"legendary")
	var all := tiers({&"common": 1.0, &"rare": 1.0, &"legendary": 1.0})
	var common_rolled := RarityPool._rollable_tiers([c, r, l], all, {})[0]
	eq(RarityPool.boosted(RarityPool._rollable_tiers([c, r, l], all, {}), common_rolled, 1).rarity.id, &"rare", "common becomes rare")
	var no_rare := RarityPool._rollable_tiers([c, l], all, {})
	eq(RarityPool.boosted(no_rare, no_rare[0], 1).rarity.id, &"legendary", "no rare left: legendary")
	var commons := RarityPool._rollable_tiers([c], all, {})
	eq(RarityPool.boosted(commons, commons[0], 1).rarity.id, &"common", "nothing higher left: common after all")
	var top := RarityPool._rollable_tiers([c, r, l], all, {})
	eq(RarityPool.boosted(top, top[2], 1).rarity.id, &"legendary", "legendary stays legendary")


func test_four_leaf_clover_boosts_the_whole_next_offer_once() -> void:
	for seed in 12:
		var game := make("PE.....c", {"rooms_per_run": 4})
		game.state.rng.seed = seed
		game.state.gain_item(shipped_item("four_leaf_clover"))
		var fresh: ItemDef = game.run.items[0]
		eq(fresh.effects[0].status_text(game.state, fresh), "1", "the counter starts at 1")
		moves(game, "R")
		var choice := game.state.current_choice()
		check(choice != null, "an offer")
		if choice == null:
			return
		for o in choice.options:
			if o is GainItemOption:
				check(o.item.rarity != &"common", "seed %d: no common item (%s)" % [seed, o.item.id])
			if o is EquipWeaponOption:
				check(o.weapon.rarity != &"common", "seed %d: no common weapon (%s)" % [seed, o.weapon.id])
		var clover: ItemDef = game.run.items.filter(func(i: ItemDef) -> bool: return i.id == &"four_leaf_clover")[0]
		eq([clover.effects[0].status_text(game.state, clover), game.state.reward_tier_boost()], ["0", 0], "seed %d: the clover stays, its counter at 0" % seed)


func test_permanent_items_are_unique_consumables_not() -> void:
	var game := classic("P..")
	var heart := rarity_item(&"heart", &"common")
	var potion := rarity_item(&"potion", &"common")
	potion.kind = ItemDef.Kind.CONSUMABLE
	game.state.gain_item(heart)
	game.state.gain_item(potion)
	var table := RewardTable.new()
	table.weapon_count = 0
	table.upgrade_count = 0
	var choice := table.make_choice(game.state, [heart, potion] as Array[ItemDef], tiers({&"common": 1.0}))
	var offered := choice.options.map(func(o: ChoiceOption) -> ItemDef: return o.item)
	eq(offered, [potion], "the heart is owned, the potion can come again")


# --- fighter items and melee (2026-12-23) -------------------------------------

func gain(game: Game, id: String) -> ItemDef:
	var def := shipped_item(id)
	game.state.gain_item(def)
	return def


## An item with one effect whose chance is certain, or impossible.
func parry_item(chance: float) -> ItemDef:
	var effect := ParryEffect.new()
	effect.chance = chance
	return item(effect, &"parry")


func test_fighter_items_are_shipped_for_the_fighter() -> void:
	var expected := {
		"spinach": &"common", "momentum": &"common", "close_combat_manual": &"rare",
		"bag_of_dice": &"rare", "fighting_spirit": &"legendary",
	}
	for id: String in expected:
		var def := shipped_item(id)
		check(def != null, "%s loads" % id)
		if def != null:
			eq([def.rarity, def.kind, def.classes], [expected[id], ItemDef.Kind.PASSIVE, [&"fighter"] as Array[StringName]], "%s: rarity, passive, fighter" % id)
	check(shipped_item("glasses").classes.is_empty(), "the first pool stays open to everyone")


func test_class_items_are_only_offered_to_the_class() -> void:
	var game := classic("P..")
	var fighter: ClassDef = load("res://data/classes/fighter.tres")
	var mage: ClassDef = load("res://data/classes/mage.tres")
	var spinach := shipped_item("spinach")
	var breakfast := shipped_item("breakfast")
	var table := RewardTable.new()
	table.weapon_count = 0
	table.upgrade_count = 0
	for setup: Array in [[[fighter], 2], [[mage], 1], [[mage, fighter], 2], [[], 1]]:
		game.state.classes.assign(setup[0])
		var choice := table.make_choice(game.state, [spinach, breakfast] as Array[ItemDef], tiers({&"common": 1.0}))
		var offered := choice.options.map(func(o: ChoiceOption) -> ItemDef: return o.item)
		eq([offered.size(), offered.has(breakfast)], [setup[1], true], "classes %s: the shared item always, spinach only for fighters" % [setup[0].map(func(c: ClassDef) -> String: return c.display_name)])


func test_class_item_keeps_working_without_the_class() -> void:
	var game := make("P..c", NO_KILL_WIN)
	gain(game, "spinach")
	game.state.classes.clear()
	var hit := Hit.new(game.state.enemies[0], 1, game.state.player)
	hit.melee = true
	game.state.deal(hit)
	eq(game.state.enemies[0].hp, 0, "one damage and one from the spinach")


func test_melee_ticks() -> void:
	var ranged := []
	for res in ContentLoader.load_dir("res://data/abilities", AbilityDef):
		if not res.melee:
			ranged.append(res.id)
	eq(ranged, [&"arcane_bolt", &"back_off", &"knife_throw", &"nova", &"piercing_shot", &"volley"], "everything else is melee")


func test_spinach_adds_to_every_melee_hit() -> void:
	var game := make(".B.\n.B.\n...\n...\n...\n.P.", NO_KILL_WIN)
	gain(game, "spinach")
	moves(game, "UU")
	eq(game.state.enemies.map(func(e: Unit) -> int: return e.hp), [6 - 2, 6 - 2], "spear throw: one more on each enemy hit")
	game.state.gain_item(usable(ItemDef.Kind.CONSUMABLE, area_damage(1, 9), &"bomb"))
	game.use_item(game.run.items[-1])
	eq(game.state.enemies.map(func(e: Unit) -> int: return e.hp), [3, 3], "a bomb is no melee hit")


func test_spinach_ignores_ranged_abilities() -> void:
	var game := knife_game("P....B..", ["knife_throw"] as Array[String])
	gain(game, "spinach")
	moves(game, "R")
	eq(game.state.enemies[0].hp, 5, "knife throw: just its own damage")
	game = knife_game("P.B....", ["knife_stab"] as Array[String])
	gain(game, "spinach")
	moves(game, "R")
	eq(game.state.enemies[0].hp, 4, "knife stab: one more")


func test_momentum_counts_moves_in_one_direction() -> void:
	var game := make(".......\n.......\n.......\n.......\n.......\n.......\nP......", NO_KILL_WIN)
	var effect: MomentumEffect = shipped_item("momentum").effects[0]
	game.state.moves.append_array([load("res://data/moves/stay.tres"), load("res://data/moves/diagonal.tres"), load("res://data/moves/knight.tres")])
	# After each move of one long turn; a new turn starts from nothing.
	var run_turn := func(offsets: Array) -> Array:
		var out := []
		game.state.turn_moves = offsets.size() + 1
		for offset: Vector2i in offsets:
			check(game.try_offset(offset), "%s is possible" % offset)
			out.append(effect.bonus(game.state))
		game.state.turn_moves = 1
		game.try_offset(Vector2i.ZERO)
		return out
	eq(run_turn.call([Vector2i(1, 0), Vector2i(1, 0), Vector2i(1, 0)]), [0, 1, 2], "one more for every move after the first")
	eq(run_turn.call([Vector2i(-1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, -1)]), [0, 1, 0, 0], "a turn of direction ends it for the whole turn")
	eq(run_turn.call([Vector2i(1, -1), Vector2i(1, -1)]), [0, 1], "diagonal steps build it too")
	eq(run_turn.call([Vector2i(1, 0), Vector2i(1, -1)]), [0, 0], "a diagonal step is another direction")
	eq(run_turn.call([Vector2i.ZERO, Vector2i.ZERO]), [0, 0], "standing still never does")
	eq(run_turn.call([Vector2i(-1, 2), Vector2i(-1, 2)]), [0, 0], "nor do knight jumps")


func test_momentum_strengthens_melee_attacks() -> void:
	var game := make(".B.\n...\n...\n...\n.P.", NO_KILL_WIN)
	gain(game, "momentum")
	moves(game, "UU")
	eq(game.state.enemies[0].hp, 4, "spear throw on the second step up: 1 + 1")
	game = make(".B.\n...\n.P.\n...", NO_KILL_WIN)
	gain(game, "momentum")
	moves(game, "DU")
	eq(game.state.enemies[0].hp, 4, "spear thrust, there and back: its own 2 only")


func test_multiplications_come_before_additions() -> void:
	var game := make(".B.\n...\n...\n...\n.P.", NO_KILL_WIN)
	for id in ["spinach", "momentum", "fighting_spirit"]:
		gain(game, id)
	game.state.player.hp = 1
	var damage := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == &"damaged":
			damage.append([data.amount, ", ".join(data.notes)]))
	moves(game, "UU")
	eq(damage, [[4, "Spinach +1, Momentum +1, Fighting Spirit x2"]], "1 x 2 + 1 + 1, and the log says why")


func test_parry_turns_the_attack_around() -> void:
	var game := make("...\n.P.\n..B", NO_KILL_WIN)
	var boss := game.state.enemies[0]
	game.state.gain_item(parry_item(1.0))
	game.state.player.shield = 1
	var hp := game.state.player.hp
	UnitActions.Attack.new([game.state.player.pos] as Array[Vector2i], 2).execute(boss, game.state)
	eq([game.state.player.hp, game.state.player.shield, boss.hp], [hp, 1, 4], "nothing for the player, all of it for the attacker, diagonals included")
	gain(game, "spinach")
	UnitActions.Attack.new([game.state.player.pos] as Array[Vector2i], 2).execute(boss, game.state)
	eq(boss.hp, 1, "it is melee damage: 2 and 1 from the spinach")


func test_parry_can_fail_and_needs_a_neighbour() -> void:
	var game := make("P..B", NO_KILL_WIN)
	var hp := game.state.player.hp
	game.state.gain_item(parry_item(0.0))
	game.state.enemies[0].pos = Vector2i(1, 0)
	UnitActions.Attack.new([game.state.player.pos] as Array[Vector2i], 1).execute(game.state.enemies[0], game.state)
	eq([game.state.player.hp, game.state.enemies[0].hp], [hp - 1, 6], "no luck: an ordinary hit")
	game.run.items.clear()
	game.state.gain_item(parry_item(1.0))
	game.state.enemies[0].pos = Vector2i(2, 0)
	UnitActions.Attack.new([game.state.player.pos] as Array[Vector2i], 1).execute(game.state.enemies[0], game.state)
	eq([game.state.player.hp, game.state.enemies[0].hp], [hp - 2, 6], "two tiles away cannot be parried")


func test_projectiles_and_hazards_cannot_be_parried() -> void:
	var game := make("Ps..", NO_KILL_WIN)
	var hp := game.state.player.hp
	game.state.gain_item(parry_item(1.0))
	var shooter := game.state.enemies[0]
	game.state.hit_player_with(game.state.spawn_projectile(shooter.pos, L, 1, 1, shooter))
	eq([game.state.player.hp, shooter.hp], [hp - 1, 2], "a projectile, even from right beside")
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.player.hp, hp - 2, "terrain")
	# The same through the projectile phase of a real turn.
	game = make("P.s.\n....", NO_KILL_WIN)
	game.state.gain_item(parry_item(1.0))
	hp = game.state.player.hp
	game.state.spawn_projectile(Vector2i(1, 0), L, 1, 1, game.state.enemies[0])
	game.state.enemies[0].stun = 5
	moves(game, "DU")
	eq(game.state.player.hp, hp - 1, "in the projectile phase")


func test_parry_chance_is_one_half() -> void:
	var game := make("Pc.", NO_KILL_WIN)
	gain(game, "close_combat_manual")
	var chaser := game.state.enemies[0]
	var parried := 0
	for i in 400:
		game.state.player.hp = 3
		chaser.hp = 9
		game.state.damage_unit(game.state.player, 1, chaser)
		parried += 1 if chaser.hp < 9 else 0
	check(parried > 160 and parried < 240, "about half (got %d of 400)" % parried)


func test_parried_chaser_dies_in_its_own_turn() -> void:
	var game := make("P..c\n....", {"win_on_all_enemies_dead": true})
	game.state.gain_item(parry_item(1.0))
	game.state.enemies[0].hp = 1
	game.state.enemies[0].active = true
	game.state.enemies[0].pos = Vector2i(2, 0)
	moves(game, "DU") # the chaser steps next to the player and strikes
	eq([game.state.enemies.size(), game.state.status], [0, GameState.Status.WON], "killed by its own strike, and the room is won")


func test_bag_of_dice_strikes_the_first_enemy_to_leave() -> void:
	var game := make(".....\n.....\n..P..\n.....\n.....\nB.B.B", NO_KILL_WIN)
	gain(game, "bag_of_dice")
	var a := game.state.enemies[0]
	var b := game.state.enemies[1]
	a.pos = Vector2i(1, 1)
	b.pos = Vector2i(3, 3)
	game.state.try_move_enemy(a, Vector2i(1, 2))
	eq(a.hp, 6, "still beside the player")
	game.state.try_move_enemy(a, Vector2i(0, 2))
	eq(a.hp, 4, "leaving costs 2")
	game.state.try_move_enemy(b, Vector2i(4, 3))
	eq(b.hp, 6, "only the first one each turn")
	game.state.start_turn()
	b.pos = Vector2i(3, 3)
	gain(game, "spinach")
	game.state.try_move_enemy(b, Vector2i(3, 4))
	eq(b.hp, 3, "again next turn, from a diagonal tile, and as melee damage (2 + 1)")
	game.state.try_move_enemy(b, Vector2i(3, 5))
	eq(b.hp, 3, "farther away already: nothing")


func test_bag_of_dice_kill_stops_the_enemy() -> void:
	var game := make(".....\n..P..\n.....\n.....\n..c..", NO_KILL_WIN)
	gain(game, "bag_of_dice")
	var chaser := game.state.enemies[0]
	chaser.pos = Vector2i(3, 2)
	eq(game.state.try_move_enemy(chaser, Vector2i(4, 2)), false, "killed on the way: it does not act on")
	eq(chaser.is_alive(), false, "2 damage kills a chaser")


func test_fighting_spirit_stops_at_one_health() -> void:
	var game := make("P..", NO_KILL_WIN)
	gain(game, "fighting_spirit")
	var player := game.state.player
	game.state.damage_unit(player, 9)
	eq(player.hp, 1, "from 3 to 1, not to 0")
	for i in 3:
		game.state.damage_unit(player, 9)
	eq(player.hp, 1, "nothing more this turn")
	game.state.start_turn()
	game.state.damage_unit(player, 1)
	eq(player.hp, 1, "next turn, at 1: the first hit is ignored")
	game.state.damage_unit(player, 1)
	eq(player.hp, 0, "the second one kills")


func test_fighting_spirit_comes_before_the_shield() -> void:
	var game := make("P..", NO_KILL_WIN)
	gain(game, "fighting_spirit")
	var player := game.state.player
	player.hp = 1
	player.shield = 2
	game.state.damage_unit(player, 1)
	eq([player.hp, player.shield], [1, 2], "the ignored hit costs no shield")
	game.state.damage_unit(player, 1)
	eq([player.hp, player.shield], [1, 1], "the next one does")
	game.state.start_turn()
	player.hp = 2
	player.shield = 1
	game.state.damage_unit(player, 2)
	eq([player.hp, player.shield], [2, 0], "only 1 of 2 gets through, and the shield takes it")


func test_parried_hit_does_not_use_up_fighting_spirit() -> void:
	var game := make("PB.", NO_KILL_WIN)
	gain(game, "fighting_spirit")
	var parry := parry_item(1.0)
	game.state.gain_item(parry)
	var player := game.state.player
	player.hp = 1
	game.state.damage_unit(player, 1, game.state.enemies[0])
	eq([player.hp, game.state.enemies[0].hp], [1, 4], "parried, at 1 health for double")
	parry.effects[0].chance = 0.0
	game.state.damage_unit(player, 1, game.state.enemies[0])
	eq(player.hp, 1, "and the next hit is still ignored")


func test_fighting_spirit_doubles_all_damage_at_one_health() -> void:
	var game := make("P.B", NO_KILL_WIN)
	gain(game, "fighting_spirit")
	var bomb := usable(ItemDef.Kind.ACTIVE, area_damage(1, 9), &"bomb")
	game.state.gain_item(bomb)
	game.use_item(bomb)
	eq(game.state.enemies[0].hp, 5, "above 1 health: as usual")
	game.state.player.hp = 1
	game.use_item(bomb)
	eq(game.state.enemies[0].hp, 3, "at 1 health: double, items too")


func test_vikings_amulet_carries_enemy_phase_kills_into_the_next_turn() -> void:
	var game := make("P.c.\n....\nc...\n...B", NO_KILL_WIN)
	gain(game, "vikings_amulet")
	game.state.gain_item(parry_item(1.0))
	for enemy in game.state.enemies:
		enemy.active = true
		if enemy.def.id == &"chaser":
			enemy.hp = 1
		else:
			enemy.stun = 9
	moves(game, "RL") # both chasers step up, strike and are parried
	eq(game.state.enemies.size(), 1, "both killed in the enemy phase")
	eq([game.state.turn_count, game.state.turn_moves], [1, 5], "next turn: 2, a full refresh of 2, and 1 for the second kill")
	moves(game, "RLRL")
	eq(game.state.turn_count, 1, "four moves in, still the same turn")
	moves(game, "R")
	eq([game.state.turn_count, game.state.turn_moves], [2, 2], "then back to normal")


func test_design_from_before_melee_is_upgraded() -> void:
	var path := "user://_test_design_v6.tres"
	var old := Design.from_defaults(_base)
	old.version = 6
	for ability in old.abilities:
		ability.melee = true # as an old file loads: no mark at all
	eq(old.save(path), OK, "saved")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	var ranged := loaded.abilities.filter(func(a: AbilityDef) -> bool: return not a.melee)
	eq(ranged.size(), 6, "the known ranged attacks are marked again")


# --- shipped content ---------------------------------------------------------

func test_shipped_room_loads() -> void:
	var game := Game.new(_base)
	eq(game.state.width, 16, "width")
	eq(game.state.height, 16, "height")
	eq(game.state.enemies.size(), 6, "six enemies")
	eq(game.state.player.pos, Vector2i(5, 15), "player start")
	eq(game.state.tile_at(Vector2i(13, 0)).id, &"exit", "exit tile")
	eq(game.state.abilities.size(), 2, "two starting abilities")
	eq(game.state.abilities[0].id, &"spear_throw", "spear throw")
	eq(game.state.abilities[1].id, &"spear_thrust", "spear thrust")
	eq(game.config.rules.player_moves_per_turn, 2, "two moves per turn")
	var hp := {}
	for e in game.state.enemies:
		hp[e.def.id] = e.max_hp
	eq(hp, {&"chaser": 2, &"shooter": 2, &"boss": 6}, "enemy health")
	eq(game.state.is_seen(Vector2i(14, 0)), true, "exit visible from the start")
	eq(game.state.is_visible(Vector2i(14, 0)), false, "but not in current vision")
	eq(game.try_move(U), true, "can move")

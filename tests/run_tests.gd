extends SceneTree
## Headless rules tests. Run from the project folder with:
##   godot --headless --path . --script res://tests/run_tests.gd
## (run `godot --headless --path . --import` once first if classes are new)

const U := Grid.Dir.UP
const R := Grid.Dir.RIGHT
const D := Grid.Dir.DOWN
const L := Grid.Dir.LEFT

var _shipped: GameConfig
var _base: GameConfig
var _tiles: Array[TileDef] = []
var _enemies: Array[EnemyDef] = []
var _failures := 0
var _checks := 0
var _current := ""


func _init() -> void:
	_shipped = load("res://data/game.tres")
	_base = _shipped.duplicate()
	_base.room_source = null
	_tiles.assign(ContentLoader.load_dir(_shipped.tiles_dir, TileDef))
	_enemies.assign(ContentLoader.load_dir(_shipped.enemies_dir, EnemyDef))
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
	game.state.alert(chaser)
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
	game.state.alert(chaser)
	moves(game, "DU") # thrust points up and misses; player back on (0,0)
	eq(chaser.pos, Vector2i(1, 0), "chaser stepped once")
	eq(game.state.player.hp, 2, "and struck the tile ahead: 1 damage")
	moves(game, "DU")
	eq(chaser.pos, Vector2i(1, 0), "adjacent: attacks without stepping")
	eq(game.state.player.hp, 1, "1 damage")


func test_chaser_strike_only_in_walking_direction() -> void:
	var game := make("P..\n...\n..c", NO_KILL_WIN)
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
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
	game.state.alert(chaser)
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
	eq(game.is_enemy_phase_pending(), false, "unaware enemies out of view: no pause")


func test_enemy_phase_pause_does_not_change_the_outcome() -> void:
	var room := "P....\n.....\n..c.s\n....."
	var results := []
	for pause in [false, true]:
		var game := make(room, NO_KILL_WIN)
		game.pause_before_enemies = pause
		for e in game.state.enemies:
			game.state.alert(e)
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
	game.state.alert(game.state.enemies[0])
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
	game.state.alert(game.state.enemies[0])
	moves(game, "RD")
	game.restart()
	eq(game.is_enemy_phase_pending(), false, "restart drops the pause")
	eq(game.try_move(R), true, "input works again")


func test_turn_moves_used_counts_up_and_starts_over() -> void:
	var game := make("P.......\n........\n.......c", NO_KILL_WIN)
	eq(game.moves_per_turn(), 2, "two moves per turn")
	eq(game.turn_moves_used(), 0, "none used at the start")
	moves(game, "L")
	eq(game.turn_moves_used(), 0, "a rejected move uses none")
	moves(game, "R")
	eq(game.turn_moves_used(), 1, "one used after the first move")
	moves(game, "D")
	eq(game.turn_moves_used(), 0, "the next turn starts with none used")


func test_turn_moves_used_while_enemy_phase_pending() -> void:
	var game := make("P~......\n........\n.......c", NO_KILL_WIN)
	game.pause_before_enemies = true
	game.state.alert(game.state.enemies[0])
	moves(game, "DU")
	eq(game.turn_moves_used(), 2, "all used while the enemies are still to act")
	game.resume_enemy_phase()
	eq(game.turn_moves_used(), 0, "none used once they have acted")
	moves(game, "R")
	eq(game.turn_moves_used(), 2, "wading into slow terrain uses both")


func test_turn_moves_used_with_one_move_per_turn() -> void:
	var game := make("P.......\n........\n.......c", {"win_on_all_enemies_dead": false, "player_moves_per_turn": 1})
	game.pause_before_enemies = true
	game.state.alert(game.state.enemies[0])
	eq(game.moves_per_turn(), 1, "one move per turn")
	moves(game, "R")
	eq(game.turn_moves_used(), 1, "used while the enemies are still to act")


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
	far.alerted = false
	moves(game, "UR") # ends on (1,1) facing right
	eq(beside.hp, 1, "directly in front: 1 damage")
	eq(beside.stun, 0, "and stunned (consumed by the skipped action)")
	eq(far.hp, 1, "tip of the cone: 1 damage")
	eq(game.state.projectiles.size(), 0, "stunned shooter did not fire")


func test_stunned_enemy_skips_one_action() -> void:
	var game := classic("P...\n....\n....\n...c")
	var chaser := game.state.enemies[0]
	game.state.alert(chaser)
	chaser.stun = 1
	moves(game, "R")
	eq(chaser.pos, Vector2i(3, 3), "skipped its action")
	moves(game, "L")
	check(chaser.pos != Vector2i(3, 3), "acts again afterwards")


func test_shooter_fires_stepping_projectile() -> void:
	var game := classic(".P.....s", {"win_on_all_enemies_dead": false, "enemy_sight_capped_by_vision": false})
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
	var game := quiet(".......\nP..B...\n.......")
	game.state.player.hp = 99
	var boss := game.state.enemies[0]
	var telegraphed := false
	var cleared_after := false
	for i in 8:
		stand_still(game)
		if not boss.telegraph.is_empty():
			telegraphed = true
		elif telegraphed:
			cleared_after = true
	check(telegraphed, "boss marked tiles")
	check(cleared_after, "telegraph resolved on a later step")



func test_telegraph_tells_the_damage_and_who_attacks() -> void:
	var game := quiet(".......\nP..B...\n.......")
	game.state.player.hp = 99
	var boss := game.state.enemies[0]
	for i in 8:
		stand_still(game)
		if not boss.telegraph.is_empty():
			break
	check(not boss.telegraph.is_empty(), "the boss telegraphs")
	if boss.telegraph.is_empty():
		return
	var marked := boss.telegraph[0]
	eq(boss.telegraph_damage, 2, "the telegraph carries the slam damage")
	eq(game.state.attackers_of(marked), [boss] as Array[Unit], "the boss attacks the marked tile")
	eq(game.state.threat_at(marked), 2, "two damage land there")
	eq(game.state.threat_at(Vector2i(0, 0)), 0, "nothing on unmarked tiles")
	var player := game.state.player
	player.pos = marked
	player.hp = 3
	eq(game.state.threatened_health(), 2, "standing there costs two health")
	player.shield = 1
	eq(game.state.threatened_health(), 1, "the shield takes one")
	player.shield = 0
	player.hp = 1
	eq(game.state.threatened_health(), 1, "never more than the health left")
	UnitActions.Attack.new(boss.telegraph.duplicate(), 2).execute(boss, game.state)
	eq([boss.telegraph.size(), boss.telegraph_damage], [0, 0], "the attack clears the telegraph and its damage")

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


# --- vision ------------------------------------------------------------------

func test_walls_block_sight_and_alerting() -> void:
	var game := classic("P#c\n...")
	eq(game.state.is_visible(Vector2i(2, 0)), false, "tile behind wall hidden")
	eq(game.state.enemies[0].alerted, false, "unseen enemy stays unaware")
	moves(game, "D")
	moves(game, "R")
	eq(game.state.is_visible(Vector2i(2, 0)), true, "visible around the corner")
	eq(game.state.enemies[0].alerted, true, "alerted once it sees the player")


func test_enemy_out_of_sight_stays_unaware() -> void:
	var game := classic("P.......s\n.........")
	moves(game, "D")
	eq(game.state.enemies[0].alerted, false, "unaware beyond its sight range")
	eq(game.state.enemies[0].pos, Vector2i(8, 0), "an enemy without an idle pattern stands still")


# --- awareness and idle patterns -----------------------------------------------

const HIDEOUT_ROOM := """
P#.......
##.......
.........
.........
"""
const POCKET_ROOM := """
.#####
.#####
P....c
"""
const OPEN_FIELD := """
......
P.....
......
.....k
"""
const EXIT_ROOM := """
....E....
.........
.........
....c....
.........
.........
.........
P........
"""
const GUARDED_ROOM := """
P#.....EE
##.......
.........
.....B...
.........
"""
const ENEMY_WITH_ACTIVATION_RANGE := """[gd_resource type="Resource" script_class="EnemyDef" load_steps=2 format=3]

[ext_resource type="Script" path="res://src/core/enemies/enemy_def.gd" id="1"]

[resource]
script = ExtResource("1")
id = &"old"
activation_range = 7.0
"""


## One move per turn, no abilities, and a player who can stand still: only
## the enemies act. The player of HIDEOUT_ROOM is walled in where no enemy
## sees them.
func quiet(room: String, overrides: Dictionary = {}) -> Game:
	var o := overrides.duplicate()
	o["win_on_all_enemies_dead"] = false
	var game := classic(room, o)
	var none: Array[AbilityDef] = []
	game.state.abilities = none
	give(game, ["stay"])
	return game


func stand_still(game: Game, turns := 1) -> void:
	for i in turns:
		game.try_offset(Vector2i.ZERO)


func with_enemy(room: String, symbol: String, pos: Vector2i) -> String:
	var rows := RoomLoader.parse_rows(room)
	rows[pos.y] = rows[pos.y].substr(0, pos.x) + symbol + rows[pos.y].substr(pos.x + 1)
	return "\n".join(rows)


## Gives the enemy its own copy of its type, so a test can change it.
func own_def(unit: Unit) -> EnemyDef:
	unit.def = unit.def.duplicate() as EnemyDef
	return unit.def


func record_events(game: Game, wanted: StringName) -> Array:
	var seen := []
	game.state.event.connect(func(type: StringName, data: Dictionary) -> void:
		if type == wanted:
			seen.append(data))
	return seen


func test_each_enemy_type_has_its_own_sight_range() -> void:
	var game := quiet("P.....c")
	var chaser := game.state.enemies[0]
	chaser.stun = 99
	eq([game.state.is_visible(chaser.pos), chaser.alerted], [true, false], "the player sees a chaser six tiles away first")
	moves(game, "R")
	eq([chaser.alerted, chaser.last_seen], [true, Vector2i(1, 0)], "at five tiles it notices them")
	eq(quiet("P.....k").state.enemies[0].alerted, true, "a kiter sees as far as the player")
	eq(quiet("P......s").state.enemies[0].alerted, false, "no enemy sees farther than the player")
	eq(quiet("P......s", {"enemy_sight_capped_by_vision": false}).state.enemies[0].alerted, true, "unless the rule lets it")


func test_alerted_enemy_searches_then_gives_up() -> void:
	var game := quiet(POCKET_ROOM)
	var chaser := game.state.enemies[0]
	var lost := record_events(game, &"lost_track")
	eq(chaser.alerted, true, "sees the player down the corridor")
	moves(game, "U")
	eq([chaser.alerted, chaser.unseen_steps, chaser.pos], [true, 1, Vector2i(4, 2)], "out of sight: walks to where it saw them")
	moves(game, "U")
	stand_still(game)
	eq([chaser.alerted, chaser.unseen_steps, chaser.pos], [true, 3, Vector2i(2, 2)], "searches for as long as its pursuit steps")
	eq(lost.size(), 0, "has not given up yet")
	stand_still(game)
	eq(lost.size(), 1, "then it loses track")


func test_pursuit_steps_zero_gives_up_at_once() -> void:
	var game := quiet(POCKET_ROOM)
	var chaser := game.state.enemies[0]
	own_def(chaser).pursuit_steps = 0
	moves(game, "U")
	eq([chaser.alerted, chaser.last_seen], [false, GameState.NO_TILE], "unaware on its first action without sight")


func test_hit_by_the_player_counts_as_a_sighting() -> void:
	var game := quiet("P........s")
	var shooter := game.state.enemies[0]
	shooter.hp = 5
	game.state.damage_unit(shooter, 1)
	eq(shooter.alerted, false, "damage from the terrain tells it nothing")
	var killed := quiet("P........s")
	var noticed := record_events(killed, &"alerted")
	killed.state.damage_unit(killed.state.enemies[0], 99, killed.state.player)
	eq(noticed.size(), 0, "a killed enemy notices nothing")
	game.state.damage_unit(shooter, 1, game.state.player)
	eq([shooter.alerted, shooter.last_seen], [true, Vector2i(0, 0)], "a hit by the player tells it where they stand")
	stand_still(game)
	eq(shooter.pos, Vector2i(8, 0), "and it comes looking")
	var deaf := quiet("P........s", {"damage_alerts_enemies": false})
	deaf.state.damage_unit(deaf.state.enemies[0], 1, deaf.state.player)
	eq(deaf.state.enemies[0].alerted, false, "not with the rule off")


func test_telegraphed_attack_is_carried_out_whatever_the_enemy_knows() -> void:
	var game := quiet(".........\nP.......B\n.........")
	var boss := game.state.enemies[0]
	eq(boss.alerted, false, "the boss has not seen the player")
	boss.telegraph = [Vector2i(7, 1)] as Array[Vector2i]
	boss.memory[BossBehavior.ARMED] = 0
	stand_still(game)
	eq(boss.telegraph.size(), 0, "no warning stays on the board")


func test_enemy_phase_pauses_for_an_idle_enemy_in_view() -> void:
	var game := quiet("P.....c")
	game.pause_before_enemies = true
	stand_still(game)
	eq(game.is_enemy_phase_pending(), true, "a wandering chaser in view is shown acting")


func test_unaware_chaser_wanders() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "c", Vector2i(6, 2)))
	var chaser := game.state.enemies[0]
	var visited := {chaser.pos: true}
	var longest_step := 0
	for i in 20:
		var before := chaser.pos
		stand_still(game)
		longest_step = maxi(longest_step, Grid.manhattan(before, chaser.pos))
		visited[chaser.pos] = true
	eq(chaser.alerted, false, "never sees the hidden player")
	eq(longest_step, 1, "one tile per action")
	check(visited.size() >= 3, "it gets around (%d tiles)" % visited.size())


func test_leashed_wanderer_stays_near_its_post() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "c", Vector2i(5, 2)))
	var chaser := game.state.enemies[0]
	var leashed := WanderBehavior.new()
	leashed.leash = 2
	leashed.rest_steps = 0
	own_def(chaser).idle = leashed
	var farthest := 0
	for i in 20:
		stand_still(game)
		var offset := chaser.pos - chaser.post
		farthest = maxi(farthest, maxi(absi(offset.x), absi(offset.y)))
	check(farthest >= 1 and farthest <= leashed.leash, "moves, and no farther than its leash (%d)" % farthest)


func test_kiter_paces_along_its_post() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "k", Vector2i(4, 2)))
	var kiter := game.state.enemies[0]
	var columns := []
	for i in 11:
		stand_still(game)
		columns.append(kiter.pos.x)
	eq(columns, [5, 6, 6, 6, 5, 4, 3, 2, 2, 2, 3], "two tiles to either side of its post, resting before it turns")
	eq([kiter.pos.y, kiter.alerted], [2, false], "on its row, unaware")


func test_pacing_enemy_returns_to_its_post() -> void:
	var game := quiet(with_enemy(HIDEOUT_ROOM, "k", Vector2i(4, 2)))
	var kiter := game.state.enemies[0]
	kiter.pos = Vector2i(4, 0)
	stand_still(game, 2)
	eq(kiter.pos, kiter.post, "walks back before it paces on")


func test_patrol_walks_between_its_stops() -> void:
	var game := quiet("P#...c...")
	var guard := game.state.enemies[0]
	var patrol := PatrolBehavior.new()
	patrol.stops = 2
	patrol.radius = 2
	patrol.rest_steps = 1
	own_def(guard).idle = patrol
	var columns := []
	for i in 8:
		stand_still(game)
		columns.append(guard.pos.x)
	eq(columns, [5, 6, 7, 7, 6, 5, 5, 6], "from its post to the farthest tile in reach and back, resting on each")


func test_boss_patrols_around_the_exit() -> void:
	var game := quiet(GUARDED_ROOM)
	var boss := game.state.enemies[0]
	var stood_on_stop := false
	var stood_on_exit := false
	for i in 12:
		stand_still(game)
		stood_on_exit = stood_on_exit or game.state.tile_at(boss.pos).is_exit()
		var walked: Array = boss.memory[PatrolBehavior.ROUTE]
		stood_on_stop = stood_on_stop or walked.has(boss.pos)
	var route: Array = boss.memory[PatrolBehavior.ROUTE]
	var to_exit := Pathing.distances_from(game.state, game.state.exit_tiles(), false)
	eq([route.size(), boss.alerted], [3, false], "three stops, walked unaware")
	for stop: Vector2i in route:
		check(to_exit[stop] <= 3 and not game.state.tile_at(stop).is_exit(), "stop %s is near the exit, not on it" % stop)
	check(stood_on_stop, "it reaches its stops")
	eq(stood_on_exit, false, "and never walks over the exit")


func test_restarted_room_repeats_idle_walks() -> void:
	var game := quiet("P..\n...\n..c")
	var idle_seed := game.state.idle_rng.seed
	game.config.random_seed = 0
	game._restart_room(item(heal(1)))
	eq(game.state.idle_rng.seed, idle_seed, "same draws for idle enemies")


func test_searching_enemy_stops_beside_hazard() -> void:
	var game := quiet("P#^..c")
	var chaser := game.state.enemies[0]
	chaser.last_seen = Vector2i(2, 0)
	check(chaser.def.behavior.search(chaser, game.state) != null, "walks toward a hazard the player stood on")
	chaser.pos = Vector2i(3, 0)
	eq(chaser.def.behavior.search(chaser, game.state), null, "but does not step onto it")


func test_turret_reloads_out_of_sight() -> void:
	var game := quiet(".#####\nP....t")
	stand_still(game)
	eq(game.state.projectiles.size(), 1, "first shot")
	moves(game, "U")
	eq(game.state.enemies[0].unseen_steps, 1, "the player is hidden")
	stand_still(game)
	moves(game, "D")
	eq(game.state.projectiles.size(), 2, "ready again after its fire interval")


func test_turret_fires_and_never_moves() -> void:
	var game := quiet("P....t\n......")
	var turret := game.state.enemies[0]
	eq(turret.alerted, true, "sees the player")
	stand_still(game)
	eq(game.state.projectiles.size(), 1, "fires along its row")
	moves(game, "D")
	stand_still(game, 3)
	eq(turret.pos, Vector2i(5, 0), "does not move to line up")
	eq(turret.def.behavior.search(turret, game.state), null, "and waits when the player is out of sight")


func test_kiter_lines_up_from_afar() -> void:
	var game := quiet(OPEN_FIELD)
	var kiter := game.state.enemies[0]
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 2), "closes the smaller offset first")
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 1), "into the player's row")
	stand_still(game)
	eq([kiter.pos, game.state.projectiles.size()], [Vector2i(5, 1), 1], "and fires from there")


func test_kiter_backs_off_and_does_not_close_in() -> void:
	var game := quiet(".......\n..P....\n...k...")
	var kiter := game.state.enemies[0]
	stand_still(game)
	eq(kiter.pos, Vector2i(4, 2), "two steps from the player is too close: it backs off")
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 2), "goes round to a firing line at its distance")
	stand_still(game)
	eq(kiter.pos, Vector2i(5, 1), "lined up three steps away")
	eq(kiter.def.behavior.search(kiter, game.state), null, "out of sight it holds its tile")


func test_cornered_kiter_lines_up_anyway() -> void:
	var game := quiet("k..\n.P.\n...")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(1, 0), "no way back: steps into a firing line")
	stand_still(game)
	eq(game.state.player.hp, 2, "and fires")


func test_guard_strikes_two_steps_away() -> void:
	var game := quiet("P.B")
	stand_still(game)
	eq([game.state.player.hp, game.state.enemies[0].pos], [2, Vector2i(2, 0)], "hits without stepping closer")


func test_guard_is_not_led_away_from_the_exit() -> void:
	var game := quiet("E...B..P")
	stand_still(game, 3)
	eq(game.state.enemies[0].pos, Vector2i(2, 0), "beyond its leash it goes back to block the way")


func test_guard_beyond_leash_returns_to_player_at_the_exit() -> void:
	var game := quiet("E.P.....B")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(7, 0), "comes back instead of freezing")


func test_guard_does_not_chase_around_hazard() -> void:
	var game := quiet("P.^B..E\n.......")
	stand_still(game)
	eq(game.state.enemies[0].pos, Vector2i(4, 0), "blocks the way when the step toward the player is a detour")


## A game with one enemy "B" whose behaviour is a boss with `attacks` and no
## base, so it only attacks.
func boss_game(room: String, attacks: Array[BossAttack]) -> Game:
	var game := quiet(room)
	game.state.player.hp = 99
	var def: EnemyDef = game.state.enemies[0].def.duplicate()
	var behavior := BossBehavior.new()
	behavior.attacks = attacks
	def.behavior = behavior
	for unit in game.state.enemies:
		unit.def = def
		unit.alerted = true
	return game


func test_line_attack_fires_along_the_row() -> void:
	var line := LineAttack.new()
	line.interval = 2
	line.damage = 3
	line.reach = 5
	var game := boss_game("P...B..\n.......", [line] as Array[BossAttack])
	var boss := game.state.enemies[0]
	eq(line.in_reach(boss, game.state), true, "the player stands in the boss's row")
	eq(line.tiles(boss, game.state), [Vector2i(3, 0), Vector2i(2, 0), Vector2i(1, 0), Vector2i(0, 0)] as Array[Vector2i], "the beam runs to the player and on, inside the room")
	stand_still(game)
	eq(boss.telegraph.size(), 0, "the countdown runs first")
	stand_still(game)
	eq([boss.telegraph.size(), boss.telegraph_damage], [4, 3], "then the row is marked with its damage")
	stand_still(game)
	eq(game.state.player.hp, 96, "standing in it costs 3")
	var walled := boss_game("P.#.B..", [line] as Array[BossAttack])
	eq(line.in_reach(walled.state.enemies[0], walled.state), false, "a wall in between: out of reach")
	var off_line := boss_game("P......\n....B..", [line] as Array[BossAttack])
	eq(line.in_reach(off_line.state.enemies[0], off_line.state), false, "not in the same row or column")


func test_boss_attacks_take_turns_in_list_order() -> void:
	var slam := SlamAttack.new()
	slam.interval = 1
	slam.damage = 1
	var line := LineAttack.new()
	line.interval = 1
	line.damage = 2
	var game := boss_game("...\n.PB\n...", [slam, line] as Array[BossAttack])
	var boss := game.state.enemies[0]
	stand_still(game)
	eq(boss.telegraph_damage, 1, "both are due: the first in the list goes")
	eq(boss.memory[BossBehavior.ARMED], 0, "and is armed")


func test_old_slam_settings_become_a_slam_attack() -> void:
	var behavior := BossBehavior.new()
	behavior.set(&"slam_interval", 5)
	behavior.set(&"slam_damage", 4)
	behavior.set(&"slam_radius", 2)
	behavior.set(&"slam_range", 6)
	eq(behavior.attacks.size(), 1, "one attack")
	var slam := behavior.attacks[0] as SlamAttack
	check(slam != null, "a slam")
	if slam != null:
		eq([slam.interval, slam.damage, slam.radius, slam.reach], [5, 4, 2, 6], "with the old numbers")
	var shipped: EnemyDef = load("res://data/enemies/boss.tres")
	var warden := shipped.behavior as BossBehavior
	eq(warden.attacks.size(), 1, "the warden has one attack")
	check(warden.attacks[0] is SlamAttack and warden.base is GuardBehavior, "a slam, with a guard between slams")


func test_boss_shield_swallows_a_hit_and_throws_the_player_back() -> void:
	var game := quiet("...P.G.")
	var state := game.state
	state.player.hp = 9
	var bell := state.enemies[0]
	var shield := bell.def.boss_shield()
	check(shield != null, "the death belladonna has a shield")
	if shield == null:
		return
	eq([shield.charges, shield.recharge_moves, shield.knockback, shield.impact_damage], [1, 3, 2, 2], "one charge, back after 3 moves, throws 2 tiles, a slam costs 2")
	var health := bell.hp
	state.damage_unit(bell, 3, state.player)
	eq(bell.hp, health, "the first hit is swallowed")
	eq(state.player.pos, Vector2i(3, 0), "the push waits for the end of the attack")
	state.damage_unit(bell, 2, state.player)
	eq(bell.hp, health - 2, "a second hit of the same attack lands")
	state.resolve_pushes()
	eq([state.player.pos, state.player.hp], [Vector2i(1, 0), 9], "then the player is thrown two tiles away from the boss")
	eq(shield.moves_until_back(bell, state), 3, "three moves until it is back")
	state.step_count += 3
	eq([shield.charges_left(bell, state), shield.moves_until_back(bell, state)], [0, 0], "during the third move it is still down, and after it shows as back")
	state.step_count += 1
	eq(shield.charges_left(bell, state), 1, "the fourth move meets it again")
	state.damage_unit(bell, 1, null)
	eq([bell.hp, state.pending_pushes.size()], [health - 2, 0], "it swallows any hit, but only the player's push back")


## A death belladonna next to the player with only its shield and ring.
func ring_game() -> Game:
	var ring := ShieldRingAttack.new()
	var game := boss_game(".....\n..PG.\n.....", [ring] as Array[BossAttack])
	var bell := game.state.enemies[0]
	(bell.def.behavior as BossBehavior).shield = BossShield.new()
	return game


func test_shield_ring_pushes_as_the_shield_returns() -> void:
	var game := ring_game()
	var state := game.state
	var bell := state.enemies[0]
	var ring := (bell.def.behavior as BossBehavior).attacks[0] as ShieldRingAttack
	eq(ring.is_due(bell, state), false, "nothing while the shield holds")
	state.damage_unit(bell, 1, state.player)
	state.pending_pushes.clear()
	stand_still(game)
	eq(bell.telegraph.size(), 0, "two moves until the shield is back: not yet")
	stand_still(game)
	eq(bell.telegraph.size(), 8, "one move left: the ring around the bell is marked")
	eq(bell.telegraph_damage, 0, "in phase 1 it does no damage")
	var health := state.player.hp
	stand_still(game)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 1), health], "as the shield returns the player is pushed away, unhurt")
	eq(bell.def.boss_shield().moves_until_back(bell, state), 0, "and the shield is back")


func test_shield_ring_keeps_time_with_two_moves_a_turn() -> void:
	var game := make(".....\n..PG.\n.....", {"player_moves_per_turn": 2, "win_on_all_enemies_dead": false})
	game.state.abilities = [] as Array[AbilityDef]
	give(game, ["stay"])
	game.state.player.hp = 99
	var bell := game.state.enemies[0]
	var def: EnemyDef = bell.def.duplicate()
	var behavior := BossBehavior.new()
	behavior.attacks = [ShieldRingAttack.new()] as Array[BossAttack]
	behavior.shield = BossShield.new()
	def.behavior = behavior
	bell.def = def
	bell.alerted = true
	game.state.damage_unit(bell, 1, game.state.player)
	game.state.pending_pushes.clear()
	stand_still(game, 2)
	eq(bell.telegraph.size(), 8, "end of the first turn: the shield is back before the next enemy phase, so the ring is marked")
	stand_still(game, 2)
	eq(game.state.player.pos, Vector2i(1, 1), "end of the second turn: it pushes")
	eq(bell.def.boss_shield().charges_left(bell, game.state), 1, "with the shield back")


func test_shield_ring_hurts_below_half_health() -> void:
	var game := ring_game()
	var state := game.state
	var bell := state.enemies[0]
	bell.hp = bell.max_hp / 2
	state.damage_unit(bell, 1, state.player)
	state.pending_pushes.clear()
	stand_still(game, 2)
	eq(bell.telegraph_damage, 1, "at half health the ring announces 1 damage")
	var health := state.player.hp
	stand_still(game)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 1), health - 1], "and hits and pushes")


func test_push_stops_at_walls_and_hurts_at_the_abyss() -> void:
	eq(GameState.push_direction(Vector2i(2, 2), Vector2i(4, 3)), Vector2i(1, 0), "away along the farther axis")
	eq(GameState.push_direction(Vector2i(2, 2), Vector2i(3, 3)), Vector2i(1, 1), "diagonally when both are equal")
	var walled := quiet("#P.G")
	walled.state.push_away(walled.state.player, Vector2i(3, 0), 1)
	eq(walled.state.player.pos, Vector2i(1, 0), "a wall behind: the player stays")
	var edge := quiet("VP.G")
	edge.state.player.hp = 5
	edge.state.push_away(edge.state.player, Vector2i(3, 0), 1)
	eq([edge.state.player.pos, edge.state.player.hp], [Vector2i(1, 0), 4], "the abyss behind: 1 damage, the player stays at the edge")
	var free := quiet("...P.G")
	free.state.push_away(free.state.player, Vector2i(5, 0), 2)
	eq(free.state.player.pos, Vector2i(1, 0), "a push of 2 moves two tiles")


func test_a_push_into_a_wall_slams() -> void:
	var game := quiet("#..P.G")
	var state := game.state
	state.player.hp = 9
	var preview := state.push_preview(state.player.pos, Vector2i.LEFT, 3)
	eq([preview.tiles, preview.slams, preview.falls], [[Vector2i(2, 0), Vector2i(1, 0)], Vector2i(0, 0), GameState.NO_TILE], "the preview: two tiles, then the wall")
	state.push_along(state.player, Vector2i.LEFT, 3, 2)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 0), 7], "pushed two tiles and slammed into the wall for 2")
	state.push_along(state.player, Vector2i.RIGHT, 1, 2)
	eq([state.player.pos, state.player.hp], [Vector2i(2, 0), 7], "a push that runs its full length: no slam")
	var edge := quiet("P..G")
	edge.state.player.hp = 9
	edge.state.push_away(edge.state.player, Vector2i(3, 0), 2, 2)
	eq(edge.state.player.hp, 7, "the room edge slams too")
	var fall := quiet("VP.G")
	fall.state.player.hp = 9
	fall.state.push_away(fall.state.player, Vector2i(3, 0), 2, 2)
	eq(fall.state.player.hp, 8, "the abyss costs its fall damage, not the slam")


func test_main_boss_seals_the_exit() -> void:
	var game := quiet("PE..G")
	eq(game.state.exit_sealed(), true, "sealed while the death belladonna lives")
	moves(game, "R")
	eq([game.state.status, game.state.exit_reached], [GameState.Status.PLAYING, false], "stepping onto it does nothing")
	game.state.enemies[0].hp = 0
	game.state.remove_dead_enemies()
	eq(game.state.exit_sealed(), false, "open once it is beaten")
	moves(game, "RL")
	eq(game.state.status, GameState.Status.WON, "then the exit leads on")
	var warden := quiet("PE..B")
	eq(warden.state.exit_sealed(), false, "a mini boss does not seal the exit")


func test_death_belladonna_tolls_close_and_sends_waves_far() -> void:
	var belladonna: EnemyDef = load("res://data/enemies/death_belladonna.tres")
	var parts := belladonna.behavior as BossBehavior
	eq([belladonna.boss, belladonna.sigil], [EnemyDef.BossKind.MAIN, &"bell"], "a main boss with the bell symbol")
	check(parts.base is AlignBehavior, "it moves between attacks, lining up its pushes")
	check(parts.attacks[0] is ShieldRingAttack and parts.attacks[1] is SlamAttack and parts.attacks[2] is ShockwaveAttack and parts.attacks[3] is LineAttack, "the shield ring first, then the toll, the shockwave and the sound wave")
	var game := quiet("P.......G")
	var wave := parts.attacks[3] as LineAttack
	eq(wave.in_reach(game.state.enemies[0], game.state), true, "8 tiles away in its row: the wave reaches")
	eq(wave.interval, 1, "in line, it marks the wave at once")
	var close := quiet(".....PG")
	eq(wave.in_reach(close.state.enemies[0], close.state), false, "right next to it: too close for the wave")


func test_death_belladonna_moves_between_attacks() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"death_belladonna"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	game.state.player.hp = 99
	var bell := game.state.main_boss()
	var seen := {}
	for turn in 12:
		# Left and right on the bottom row: always in reach of an attack.
		game.try_move(Grid.Dir.LEFT)
		game.try_move(Grid.Dir.RIGHT)
		seen[bell.pos] = true
	check(seen.size() > 1, "even with the player always in reach it moves (%d spots in 12 turns)" % seen.size())


func test_shockwave_throws_the_player_into_the_pillar() -> void:
	var game := quiet("#..P..G\n.......")
	var state := game.state
	state.player.hp = 9
	var bell := state.enemies[0]
	var wave := ShockwaveAttack.new()
	var marked := wave.tiles(bell, state)
	check(marked.has(Vector2i(3, 0)) and marked.has(Vector2i(5, 1)) and marked.size() == 6, "three tiles towards the player, three lanes wide where the room allows")
	eq([wave.in_reach(bell, state), wave.push_direction_for(bell, state)], [true, Vector2i.LEFT], "the player is in it, the push goes left")
	UnitActions.Telegraph.new(marked, wave.damage, wave.push, wave.push_direction_for(bell, state), wave.impact).execute(bell, state)
	eq([bell.telegraph_push, bell.telegraph_push_dir, bell.telegraph_impact], [3, Vector2i.LEFT, 2], "the telegraph knows the push, for the preview")
	wave.strike(bell, state).execute(bell, state)
	eq([state.player.pos, state.player.hp], [Vector2i(1, 0), 6], "1 damage, thrown against the wall after two tiles, slammed for 2")
	eq(bell.telegraph_push, 0, "and the telegraph is gone")


func test_death_belladonna_lines_up_a_slam() -> void:
	var game := quiet(".........\n.#..P....\n.........\n......G..")
	var state := game.state
	var bell := state.enemies[0]
	var align := (bell.def.behavior as BossBehavior).base as AlignBehavior
	var here := align.score(bell.pos, bell, state)
	var slam_spot := align.score(Vector2i(6, 1), bell, state)
	check(slam_spot > here, "a spot in the player's row, with the pillar behind them, scores best")
	var step := align.decide(bell, state)
	check(step is UnitActions.Move and (step as UnitActions.Move).target == Vector2i(6, 2), "so it steps towards it")
	var too_close := align.score(Vector2i(5, 1), bell, state)
	check(too_close < slam_spot, "but it does not walk up next to the player")


func test_main_boss_plays_its_chamber() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"boss", &"boss", &"death_belladonna"] as Array[StringName]
	cfg.random_seed = 3
	var game := Game.new(cfg)
	eq(game.upcoming_main_boss(), null, "room 1: the warden comes next, no main boss")
	enter_next_room(game)
	eq(game.upcoming_main_boss().id if game.upcoming_main_boss() != null else &"", &"death_belladonna", "room 2: the death belladonna waits behind the exit")
	enter_next_room(game)
	eq(game.run.room_number, 3, "room 3")
	var belladonna := game.state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"death_belladonna")
	eq(belladonna.size(), 1, "the death belladonna is there")
	eq([game.state.width, game.state.height], [13, 13], "in its chamber")
	eq(game.state.tile_at(Vector2i(0, 0)).id, &"abyss", "over the abyss")
	check(game.state.exit_sealed(), "with a sealed exit")


func test_design_from_before_the_main_boss_is_upgraded() -> void:
	var path := "user://_test_design_v9.tres"
	var old := Design.from_defaults(_base)
	old.version = 9
	old.enemies = old.enemies.filter(func(e: EnemyDef) -> bool: return e.id != &"death_belladonna")
	old.tiles = old.tiles.filter(func(t: TileDef) -> bool: return t.id != &"abyss")
	old.boss_plan = [&"boss", &"boss", &"boss"] as Array[StringName]
	eq(old.save(path), OK, "saved as it was before the main boss")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	check(loaded.enemy_by_symbol("G") != null and loaded.tile_by_symbol("V") != null, "it gets the death belladonna and the abyss")
	eq(loaded.boss_plan, _base.boss_plan, "and the default plan")


func charge(interval := 1) -> ChargeAttack:
	var attack := ChargeAttack.new()
	attack.interval = interval
	return attack


func test_ram_charges_into_whoever_stays_in_line() -> void:
	var game := boss_game("#P...R\n......", [charge()] as Array[BossAttack])
	var ram := game.state.enemies[0]
	stand_still(game)
	eq(ram.telegraph, [Vector2i(4, 0), Vector2i(3, 0), Vector2i(2, 0), Vector2i(1, 0)] as Array[Vector2i], "the ram marks four tiles towards the player")
	eq(ram.telegraph_damage, 2, "worth 2 damage")
	stand_still(game)
	eq([game.state.player.hp, ram.pos], [97, Vector2i(2, 0)], "the player stayed: hit, and the ram stops in front of them")
	eq(ram.stun, 0, "running into the player is no crash")


func test_ram_crashes_into_the_wall_when_dodged() -> void:
	var game := boss_game("#P...R\n......", [charge()] as Array[BossAttack])
	var ram := game.state.enemies[0]
	stand_still(game)
	game.state.player.pos = Vector2i(1, 1)
	stand_still(game)
	eq(ram.pos, Vector2i(1, 0), "the ram runs its whole charge")
	eq(ram.stun, 2, "and crashes into the wall: stunned for two actions")
	var health := ram.hp
	game.state.damage_unit(ram, 1, game.state.player)
	eq(ram.hp, health - 2, "a stunned ram takes double damage")
	ram.stun = 0
	game.state.damage_unit(ram, 1, game.state.player)
	eq(ram.hp, health - 3, "normal damage once it is back on its feet")
	var ram_def: EnemyDef = load("res://data/enemies/ram.tres")
	check(ram_def.boss == EnemyDef.BossKind.MINI and (ram_def.behavior as BossBehavior).attacks[0] is ChargeAttack, "the battering ram: a mini boss with a charge")


func test_pack_alpha_howls_for_its_pack_once() -> void:
	var alpha: EnemyDef = load("res://data/enemies/pack_alpha.tres")
	var howl := (alpha.behavior as BossBehavior).attacks[0] as SummonAttack
	var game := boss_game("...........\n...........\n.....P....L\n...........\n...........", [howl] as Array[BossAttack])
	var state := game.state
	stand_still(game)
	var pack := state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"chaser")
	eq(pack.size(), 3, "three chasers come running")
	for chaser: Unit in pack:
		var steps := Grid.manhattan(chaser.pos, state.player.pos)
		check(steps >= 3 and steps <= 7 and chaser.alerted, "each 3 to 7 steps from the player, and on the hunt")
	check(Grid.manhattan(pack[0].pos, pack[1].pos) > 2 and Grid.manhattan(pack[1].pos, pack[2].pos) > 2, "spread out, not in a clump")
	stand_still(game)
	eq(state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"chaser").size(), 3, "only once")


func test_pack_scatters_when_the_alpha_falls() -> void:
	var game := quiet("P..L.c.c")
	var state := game.state
	var leader := state.enemies[0]
	leader.hp = 0
	state.remove_dead_enemies()
	check(state.enemies.all(func(e: Unit) -> bool: return e.stun == 2), "the rest of the pack skips two actions")


func test_mirror_shade_walks_the_players_moves_mirrored() -> void:
	var game := quiet(".......\n.P...M.\n.......")
	give(game, ["step"])
	var shade := game.state.enemies[0]
	shade.alerted = true
	moves(game, "R")
	eq(shade.pos, Vector2i(4, 1), "a step right: the shade steps left")
	moves(game, "D")
	eq(shade.pos, Vector2i(4, 2), "down stays down")
	var lured := quiet("P....^M")
	give(lured, ["step"])
	lured.state.enemies[0].alerted = true
	var health := lured.state.enemies[0].hp
	moves(lured, "R")
	eq([lured.state.enemies[0].pos, lured.state.enemies[0].hp], [Vector2i(5, 0), health - 1], "steered onto the hazard, it gets hurt")


func test_mirror_shade_throws_abilities_back() -> void:
	var echo := EchoAttack.new()
	var game := boss_game(".........\n.P.....M.\n.........", [echo] as Array[BossAttack])
	var shade := game.state.enemies[0]
	stand_still(game)
	eq(shade.telegraph.size(), 0, "nothing fired, nothing to echo")
	game.state.fired_log.append({"step": game.state.step_count, "tiles": [Vector2i(2, 1), Vector2i(2, 0)] as Array[Vector2i], "anchor": Vector2i(1, 1)})
	stand_still(game)
	eq(shade.telegraph, [Vector2i(6, 1), Vector2i(6, 0)] as Array[Vector2i], "the player's ability, mirrored around the shade")
	eq(shade.telegraph_damage, 1, "for 1 damage")
	stand_still(game)
	stand_still(game)
	eq(shade.telegraph.size(), 0, "each ability is echoed once")


func test_pillars_crack_and_crumble_under_the_beam() -> void:
	var game := quiet("P.I..Y")
	var eye := game.state.enemies[0]
	var beam := LineAttack.new()
	beam.reach = 12
	eq(beam.tiles(eye, game.state), [Vector2i(4, 0), Vector2i(3, 0), Vector2i(2, 0)] as Array[Vector2i], "the beam stops at the pillar and takes it in")
	eq(beam.in_reach(eye, game.state), false, "the player behind it is covered")
	game.state.hit_tile(Vector2i(2, 0))
	eq([game.state.tile_at(Vector2i(2, 0)).id, game.state.tile_hits.get(Vector2i(2, 0), 0)], [&"pillar", 1], "the first hit cracks it")
	game.state.hit_tile(Vector2i(2, 0))
	eq(game.state.tile_at(Vector2i(2, 0)).id, &"floor", "the second breaks it")
	eq(beam.in_reach(eye, game.state), true, "and the cover is gone")
	game.state.hit_tile(Vector2i(1, 0))
	eq(game.state.tile_hits.size(), 0, "floor is not counted")


func test_eye_is_dazed_when_its_marked_pillar_breaks() -> void:
	var game := quiet(".......\n.I...I.\n...Y...\n.......\nP......")
	var state := game.state
	var eye := state.enemies[0]
	var parts := eye.def.behavior as BossBehavior
	check(parts.weak_pillar and eye.def.max_health == 6, "the eye has a weak pillar and 6 health")
	var marked := parts.marked_pillar(eye)
	check(marked == Vector2i(1, 1) or marked == Vector2i(5, 1), "on entering it marks one of the standing pillars")
	var health := eye.hp
	state.damage_unit(eye, 2, state.player)
	eq(eye.hp, health, "guarded: the hit glances off")
	var other := Vector2i(5, 1) if marked == Vector2i(1, 1) else Vector2i(1, 1)
	state.hit_tile(other)
	state.hit_tile(other)
	eq(parts.is_dazed(eye), false, "another pillar breaking does not daze it")
	state.hit_tile(marked)
	eq(parts.is_dazed(eye), false, "a crack is not enough")
	state.hit_tile(marked)
	eq(parts.is_dazed(eye), true, "the marked pillar breaks: dazed")
	eq(parts.decide(eye, state), null, "dazed, it does nothing")
	state.damage_unit(eye, 2, state.player)
	state.damage_unit(eye, 2, state.player)
	eq(eye.hp, health - 4, "every hit of that turn lands")
	parts.decide(eye, state)
	eq(parts.is_dazed(eye), true, "no pillar left to mark: it stays open")

func test_gaze_sweeps_half_the_room_but_not_the_shadows() -> void:
	var game := quiet(".......\n...I...\n...Y...\n.......\n..P....")
	var state := game.state
	var eye := state.enemies[0]
	var gaze := GazeAttack.new()
	eq([gaze.angle, gaze.wide_angle], [180, 270], "half the room, in phase 2 three quarters")
	var seen := gaze.tiles(eye, state)
	check(seen.has(Vector2i(2, 4)) and seen.has(Vector2i(6, 3)) and seen.has(Vector2i(0, 2)), "the player is further off downwards: the lower half and the eye's own row are in sight")
	check(not seen.has(Vector2i(3, 0)) and not seen.has(Vector2i(0, 1)), "the upper half is not")
	check(GazeAttack.in_sector(eye.pos, Vector2i(6, 3), Vector2i.DOWN, 180) and not GazeAttack.in_sector(eye.pos, Vector2i(6, 3), Vector2i.DOWN, 90), "180 reaches past the 90 degree cone")
	eye.hp = eye.max_hp / 2
	var wide := gaze.tiles(eye, state)
	check(wide.has(Vector2i(0, 0)) and wide.has(Vector2i(6, 1)) and not wide.has(Vector2i(3, 0)), "in phase 2 three quarters: only the quarter behind it and the pillar's shadow stay free")


func test_a_gaze_hurts_in_sight_and_cracks_the_sheltering_pillar() -> void:
	var game := quiet(".......\n...Y...\n.......\n...I...\n...P...")
	var state := game.state
	state.player.hp = 9
	var eye := state.enemies[0]
	var gaze := GazeAttack.new()
	var marked := gaze.tiles(eye, state)
	eq(marked.has(Vector2i(3, 4)), false, "the player behind the pillar is in its shadow")
	UnitActions.Gaze.new(marked, 2).execute(eye, state)
	eq([state.player.hp, state.tile_hits.get(Vector2i(3, 3), 0)], [9, 1], "unhurt, but the pillar that saved them cracks")
	UnitActions.Gaze.new(marked, 2).execute(eye, state)
	eq(state.tile_at(Vector2i(3, 3)).id, &"floor", "the second time it crumbles")
	marked = gaze.tiles(eye, state)
	UnitActions.Gaze.new(marked, 2).execute(eye, state)
	eq(state.player.hp, 7, "now the gaze finds them: 2 damage")


func test_eye_keeps_watching_and_blinks_off_who_stands_next_to_it() -> void:
	var eye_def: EnemyDef = load("res://data/enemies/eye.tres")
	var parts := eye_def.behavior as BossBehavior
	check(parts.attacks_unseen and eye_def.pursuit_steps >= 99, "it keeps attacking when it cannot see the player")
	var blink := parts.attacks[2] as SlamAttack
	eq([blink.damage, blink.push, blink.impact, blink.opens_boss], [0, 2, 2, false], "the blink: no damage, a push of 2 with slams, and it does not open the eye")
	var crack := parts.attacks[0] as PillarCrackAttack
	var game := quiet("I......\n.......\n...Y...\n.....II\n....P..")
	var eye := game.state.enemies[0]
	eye.memory[GazeAttack.GAZED_AT] = true
	eye.hp = eye.max_hp / 2
	crack.act(eye, game.state).execute(eye, game.state)
	eq([game.state.tile_hits.get(Vector2i(5, 3), 0), game.state.tile_hits.get(Vector2i(6, 3), 0), game.state.tile_hits.get(Vector2i(0, 0), 0)], [1, 1, 1], "in phase 2 the pillars nearest to the player crack after each gaze")


func test_eye_only_marks_pillars_one_can_hide_behind() -> void:
	var game := quiet("......I\n.......\n.I.Y...\n.......\n.......")
	var eye := game.state.enemies[0]
	var parts := eye.def.behavior as BossBehavior
	for i in 10:
		parts.mark_pillar(eye, game.state)
		eq(parts.marked_pillar(eye), Vector2i(1, 2), "never the corner pillar with no shadow behind it")


func test_eye_recovers_after_the_hit_and_marks_a_new_pillar() -> void:
	var game := quiet(".......\n.I...I.\n...Y...\n.......\nP......")
	var state := game.state
	var eye := state.enemies[0]
	var parts := eye.def.behavior as BossBehavior
	var first := parts.marked_pillar(eye)
	state.hit_tile(first)
	state.hit_tile(first)
	state.damage_unit(eye, 1, state.player)
	parts.decide(eye, state)
	eq(parts.is_dazed(eye), false, "after the hit, on its next action, its guard is back")
	var second := parts.marked_pillar(eye)
	check(second != first and state.tile_at(second).id == &"pillar", "and it marks the pillar that still stands")


func test_eye_blinks_before_it_gazes() -> void:
	var eye_def: EnemyDef = load("res://data/enemies/eye.tres")
	var parts := eye_def.behavior as BossBehavior
	var gaze := parts.attacks[1] as GazeAttack
	var blink := parts.attacks[2] as SlamAttack
	check(gaze.needs_priming and blink.primes, "the gaze waits for a blink")
	var game := quiet("...........\n...........\n.I...Y.....\n...........\n...........\n.....P.....")
	var state := game.state
	state.player.hp = 99
	var eye := state.enemies[0]
	eye.def = eye_def
	eye.alerted = true
	for i in 4:
		eye.memory.erase(BossBehavior.ARMED)
		var far := parts.decide(eye, state)
		check(far == null, "far from the eye: it waits instead of gazing")
	state.player.pos = Vector2i(5, 3)
	var mark := parts.decide(eye, state)
	mark.execute(eye, state)
	eq(eye.memory[BossBehavior.ARMED], 2, "next to it: the blink is marked")
	parts.decide(eye, state).execute(eye, state)
	eq(state.player.pos, Vector2i(5, 5), "the blink throws the player off")
	parts.decide(eye, state).execute(eye, state)
	check(eye.memory[BossBehavior.ARMED] == 1 and eye.telegraph.size() > 10, "then it gazes")


func test_gaze_winds_up_for_a_whole_action() -> void:
	var gaze := GazeAttack.new()
	gaze.interval = 1
	var game := boss_game(".......\n...Y...\n.......\n..P....", [gaze] as Array[BossAttack])
	var eye := game.state.enemies[0]
	stand_still(game)
	check(not eye.telegraph.is_empty() and eye.telegraph_wait == 1, "the gaze is marked, one action still to wait")
	stand_still(game)
	eq([eye.telegraph.is_empty(), eye.telegraph_wait, game.state.player.hp], [false, 0, 99], "still winding up: no hit yet")
	stand_still(game)
	eq([eye.telegraph.is_empty(), game.state.player.hp], [true, 97], "then it strikes")


func test_eye_plays_its_chamber() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"eye"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	eq([game.state.width, game.state.height, game.state.tile_at(Vector2i(3, 3)).id], [15, 15, &"pillar"], "the eye's chamber with its pillars")
	var eye_pos := game.state.main_boss().pos
	var free := true
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var pos := eye_pos + Vector2i(dx, dy)
			free = free and (pos == eye_pos or not game.state.tile_at(pos).blocks_movement)
	check(free, "three free tiles around the eye in every direction")
	check(game.state.exit_sealed() and game.state.enemies.any(func(e: Unit) -> bool: return e.def.id == &"eye"), "the eye seals the exit")


func test_patchwork_throws_gnomes_while_cages_stand() -> void:
	var game := quiet("Q.......Q\n.........\n.P.....F.")
	var state := game.state
	state.player.hp = 99
	var patchwork: Unit = state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"patchwork")[0]
	var gnomes := func() -> int: return state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"gnome").size()
	for i in 6:
		stand_still(game)
		if gnomes.call() > 0:
			break
	eq(gnomes.call(), 1, "a gnome lands")
	eq(state.player.hp, 98, "on the player, for 1 damage")
	var throw := (patchwork.def.behavior as BossBehavior).attacks[2] as ThrowAttack
	eq(throw.interval_for(patchwork, state), 2, "both cages stand: every 2 actions")
	var cages := state.enemies.filter(func(e: Unit) -> bool: return e.def.id == &"gnome_cage")
	cages[0].hp = 0
	state.remove_dead_enemies()
	eq(throw.interval_for(patchwork, state), 3, "one cage broken: every 3")
	cages[1].hp = 0
	state.remove_dead_enemies()
	eq([throw.in_reach(patchwork, state), throw.interval_for(patchwork, state)], [true, 4], "no cage left: it still throws, every 4 actions")
	var before: int = gnomes.call()
	patchwork.telegraph = throw.tiles(patchwork, state)
	throw.strike(patchwork, state).execute(patchwork, state)
	eq([gnomes.call(), state.player.hp], [before, 97], "a boulder: damage, but no gnome")


func test_patchwork_leaps_and_the_bridges_fall_in_phase_two() -> void:
	var game := quiet("P.H.H...F")
	var state := game.state
	var patchwork := state.enemies[0]
	var parts := patchwork.def.behavior as BossBehavior
	var collapse := parts.attacks[0] as CollapseAttack
	var leap := parts.attacks[1] as LeapAttack
	eq([collapse.usable(patchwork), leap.usable(patchwork)], [false, false], "above half health: no leap, the bridges hold")
	patchwork.hp = patchwork.max_hp / 2
	eq([collapse.usable(patchwork), leap.usable(patchwork)], [true, true], "at half health both are on")
	state.player.pos = Vector2i(2, 0)
	var bridges_only := CollapseAttack.new()
	bridges_only.throw_player_down = false
	bridges_only.act(patchwork, state).execute(patchwork, state)
	eq([state.tile_at(Vector2i(2, 0)).id, state.tile_at(Vector2i(4, 0)).id], [&"bridge", &"abyss"], "the bridges fall, except where someone stands")
	eq(collapse.is_due(patchwork, state), false, "only once")
	state.player.pos = Vector2i(6, 0)
	state.player.hp = 5
	patchwork.telegraph = leap.tiles(patchwork, state)
	leap.strike(patchwork, state).execute(patchwork, state)
	eq(state.player.hp, 3, "the leap hits for 2")
	check(Grid.manhattan(patchwork.pos, state.player.pos) == 1 and patchwork.stun == 1, "it lands next to the player and rests")


func test_patchwork_throws_the_player_down_and_leaps_after() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"patchwork"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	var state := game.state
	var patchwork := state.main_boss()
	var parts := patchwork.def.behavior as BossBehavior
	state.player.pos = patchwork.pos + Vector2i(0, 1)
	state.player.hp = 9
	patchwork.hp = patchwork.max_hp / 2
	var collapse := parts.attacks[0] as CollapseAttack
	var landing := collapse.landing_for(patchwork, state)
	eq(landing.y >= 7, true, "the landing is down in the arena")
	var action := parts.decide(patchwork, state)
	check(action is UnitActions.ChangeTiles, "at half health it first throws the player down")
	action.execute(patchwork, state)
	eq([state.player.pos, state.player.hp], [landing, 9], "into the middle of the arena, unhurt")
	eq(state.tile_at(Vector2i(6, 5)).id, &"abyss", "and the bridges are gone")
	var leap := parts.decide(patchwork, state)
	check(leap is UnitActions.Telegraph, "then it marks its leap at once")
	leap.execute(patchwork, state)
	check(patchwork.telegraph.has(state.player.pos), "onto the player")
	var landing_action := parts.decide(patchwork, state)
	landing_action.execute(patchwork, state)
	check(Grid.manhattan(patchwork.pos, state.player.pos) <= 1, "and lands next to them")


func test_patchwork_keeps_to_its_platform_but_strikes() -> void:
	var game := quiet("P.HHH.F")
	var state := game.state
	var patchwork := state.enemies[0]
	patchwork.alerted = true
	var parts := patchwork.def.behavior as BossBehavior
	check(parts.base is FencedChaseBehavior, "it chases between attacks")
	eq(parts.base.decide(patchwork, state) is UnitActions.Move, true, "a step towards the player on its own floor")
	patchwork.pos = Vector2i(5, 0)
	eq(parts.base.decide(patchwork, state), null, "but never onto the bridge")
	state.player.pos = Vector2i(4, 0)
	check(parts.base.decide(patchwork, state) is UnitActions.Attack, "a player next to it is struck")


func test_patchwork_plays_its_chamber() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rewards = null
	cfg.boss_plan = [&"patchwork"] as Array[StringName]
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = 1
	var game := Game.new(cfg)
	var ids := game.state.enemies.map(func(e: Unit) -> StringName: return e.def.id)
	ids.sort()
	eq(ids, [&"gnome_cage", &"gnome_cage", &"patchwork"], "patchwork and two gnome cages")
	eq([game.state.width, game.state.height], [17, 13], "in its chamber")
	eq([game.state.tile_at(Vector2i(6, 4)).id, game.state.tile_at(Vector2i(6, 5)).id, game.state.tile_at(Vector2i(6, 6)).id], [&"bridge", &"bridge", &"bridge"], "with bridges three tiles long")
	check(game.state.seen_tiles.size() == 17 * 13, "the whole chamber is known from the start")
	check(game.state.main_boss().alerted, "and the boss is aware of the player at once")
	check(game.state.exit_sealed(), "the exit is sealed")


func test_slam_countdown_waits_for_player_in_range() -> void:
	var game := quiet("E.B....P")
	var boss := game.state.enemies[0]
	var telegraphed := false
	for i in 8:
		stand_still(game)
		telegraphed = telegraphed or not boss.telegraph.is_empty()
	eq([boss.alerted, telegraphed], [true, false], "sees the player, but does not slam into the air")


func test_guard_blocks_the_way_to_the_exit() -> void:
	var game := quiet(EXIT_ROOM)
	var guard := game.state.enemies[0]
	var def := own_def(guard)
	def.behavior = GuardBehavior.new()
	def.idle = null
	def.sight_range = 6.0
	game.state.update_awareness()
	eq(guard.alerted, true, "sees the player across the room")
	moves(game, "R")
	eq(guard.pos, Vector2i(4, 2), "goes to stand two steps in front of the exit")
	moves(game, "R")
	eq(guard.pos, Vector2i(4, 2), "and holds there while the player is far")
	game.state.player.pos = Vector2i(4, 6)
	moves(game, "U")
	eq(guard.pos, Vector2i(4, 3), "within its engage distance it attacks like a chaser")


func test_enemy_from_before_sight_range_keeps_its_range() -> void:
	var path := "user://_test_old_enemy.tres"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(ENEMY_WITH_ACTIVATION_RANGE)
	file.close()
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EnemyDef
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded != null:
		eq(loaded.sight_range, 7.0, "its activation range became its sight range")


func test_design_from_before_idle_patterns_is_upgraded() -> void:
	var path := "user://_test_design_v7.tres"
	var old := Design.from_defaults(_base)
	old.version = 7
	var kept: Array[EnemyDef] = []
	for enemy in old.enemies:
		if enemy.id != &"turret" and enemy.id != &"kiter":
			enemy.idle = null
			kept.append(enemy)
	old.enemies = kept
	old.tile_by_symbol("E").enemies_avoid = false
	eq(old.save(path), OK, "saved as it was before idle patterns")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq([loaded.version, loaded.enemies.size()], [Design.VERSION, ContentLoader.load_dir(_base.enemies_dir, EnemyDef).size()], "current, with every shipped enemy type added")
	check(loaded.enemy_by_symbol("t") != null and loaded.enemy_by_symbol("k") != null, "under their own symbols")
	check(loaded.enemy_by_symbol("c").idle is WanderBehavior, "the chaser gets its wandering")
	check(loaded.enemy_by_symbol("B").idle is PatrolBehavior, "the boss its patrol")
	eq(loaded.enemy_by_symbol("s").idle, null, "the shooter keeps standing")
	eq(loaded.tile_by_symbol("E").enemies_avoid, true, "and enemies keep off the exit")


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
	eq(design.abilities.size(), 11, "all abilities listed")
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
	eq(loaded.abilities.size(), 12, "added ability kept")
	var again := loaded.abilities[11]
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
	eq(loaded.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"bow", &"halberd", &"runeblade", &"spear", &"staff", &"sword", &"weapon_1"], "it gets the default weapons and one of its own")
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
	eq(design.weapons.map(func(w: WeaponDef) -> StringName: return w.id), [&"bow", &"halberd", &"runeblade", &"spear", &"staff", &"sword"], "the shipped weapons")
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
	eq(weapon_ids(WeaponPool.obtainable(weapons, game.state)), ["halberd", "runeblade", "sword"],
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
	eq(weapon_ids(design.rollable_weapons()), ["halberd", "runeblade", "sword"], "what the design's player can roll")
	var chances := design.weapon_roll_chances()
	eq(roundi(chances[design.weapon_by_id(&"sword")] * 100.0), 70, "the sword at the common weight")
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
	eq(weapon_ids(loaded.weapons), ["bow", "halberd", "runeblade", "spear", "staff", "sword"], "the new default weapons are added")
	eq([loaded.weapon_by_id(&"staff").rarity, loaded.weapon_by_id(&"sword").display_name], [&"rare", "My Sword"], "known weapons get their rarity and keep their edits")
	check(loaded.weapon_by_id(&"halberd").abilities.all(func(a: AbilityDef) -> bool: return loaded.abilities.has(a)), "new weapons use the design's own abilities")
	eq(weapon_ids(loaded.rollable_weapons()), ["halberd", "runeblade", "sword"], "and it rolls")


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


func test_shield_refills_in_every_room() -> void:
	var game := classic("PE.....c", {"rooms_per_run": 3})
	game.state.gain_item(item(shield(1)))
	game.state.damage_unit(game.state.player, 1)
	eq(game.state.player.shield, 0, "used up")
	game.config.rewards = null
	moves(game, "R")
	game.next_room()
	eq(game.state.player.shield, 1, "back in the next room, not stacked")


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
	eq(ids, [&"bomb", &"buckler", &"giants_heart", &"healing_potion", &"heart_charm", &"hourglass", &"shockwave_amulet", &"teleport_scroll", &"thunder_horn"], "all items in data/items")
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
	kinds.sort()
	eq(kinds, ["EquipWeaponOption", "GainItemOption", "GainItemOption", "HealOption", "UpgradeAbilityOption"], "two items, a weapon, an upgrade and healing")
	var items := choice.options.filter(func(o: ChoiceOption) -> bool: return o is GainItemOption)
	check(items[0].item != items[1].item, "two different items")
	eq(game.can_enter_next_room(), false, "the choice comes before the next room")
	var heal := choice.options.find(choice.options.filter(func(o: ChoiceOption) -> bool: return o is HealOption)[0])
	game.choose(heal)
	eq(game.state.player.hp, 3, "healed by 2")
	eq(game.state.current_choice(), null, "offered only once")
	eq(game.can_enter_next_room(), true, "then on")


func test_cleared_room_can_be_explored_before_moving_on() -> void:
	var game := make("P.....E", {"rooms_per_run": 3, "player_moves_per_turn": 1})
	eq(game.can_keep_exploring(), false, "nothing to explore while the room is played")
	moves(game, "R")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "All enemies defeated"], "no enemy left: cleared")
	eq(game.can_keep_exploring(), false, "the reward comes first")
	while game.state.current_choice() != null:
		game.choose(0)
	eq(game.can_keep_exploring(), true, "then the player may stay")
	eq(game.keep_exploring(), true, "keep exploring")
	eq([game.state.status, game.state.exploring], [GameState.Status.PLAYING, true], "the room is played again")
	moves(game, "R")
	eq(game.state.status, GameState.Status.PLAYING, "an empty room does not end it again")
	eq(game.state.player.pos, Vector2i(2, 0), "the player walks on")
	eq(game.can_enter_next_room(), true, "Enter still moves on")
	eq(game.can_keep_exploring(), false, "not while exploring")
	moves(game, "RRRR")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "Exit reached"], "the exit ends the room")
	eq(game.state.current_choice(), null, "without a second reward")
	eq(game.next_room(), true, "next room")
	eq(game.state.exploring, false, "the new room starts normally")


func test_exit_can_be_left_again() -> void:
	var game := make("P.E..c", {"rooms_per_run": 3, "player_moves_per_turn": 1, "win_on_all_enemies_dead": false})
	moves(game, "RR")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "Exit reached"], "stepped onto the exit")
	eq(game.can_keep_exploring(), false, "the reward comes first")
	while game.state.current_choice() != null:
		game.choose(0)
	eq(game.keep_exploring(), true, "but the player may turn back")
	eq([game.state.status, game.state.exploring, game.state.exit_reached], [GameState.Status.PLAYING, true, false], "the room is played again")
	eq(game.state.enemies.size(), 1, "with its enemies")
	moves(game, "L")
	eq([game.state.status, game.state.player.pos], [GameState.Status.PLAYING, Vector2i(1, 0)], "stepping off the exit")
	moves(game, "R")
	eq([game.state.status, game.state.end_reason], [GameState.Status.WON, "Exit reached"], "entering it again moves on")
	eq(game.state.current_choice(), null, "without a second reward")


func test_last_room_can_be_explored_too() -> void:
	var game := make("P.....E", {"rooms_per_run": 1, "player_moves_per_turn": 1})
	moves(game, "R")
	eq(game.is_run_complete(), true, "the run is over")
	eq(game.keep_exploring(), true, "but the last room can still be looked at")
	eq(game.can_enter_next_room(), false, "there is no next room")
	moves(game, "RRRRR")
	eq(game.is_run_complete(), true, "the exit ends the run")


func test_beaten_boss_makes_rewards_rarer() -> void:
	var rarities := shipped_rarities()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pool: Array[ItemDef] = []
	for id: StringName in [&"common", &"rare", &"legendary"]:
		var item := ItemDef.new()
		item.rarity = id
		pool.append(item)
	var seen := {}
	for i in 60:
		seen[(RarityPool.roll(pool, rarities, rng, {}, 1) as ItemDef).rarity] = true
	check(not seen.has(&"common"), "one step up: never common")
	check(seen.has(&"rare") and seen.has(&"legendary"), "common becomes rare, rare becomes legendary")
	for i in 20:
		eq((RarityPool.roll(pool, rarities, rng, {}, 5) as ItemDef).rarity, &"legendary", "never past the rarest")

	var game := make("PE.....c", {"rooms_per_run": 3})
	var table: RewardTable = game.config.rewards
	eq(table.tiers_up_for(game.state), 0, "no boss beaten: normal odds")
	game.state.defeated_bosses.append(load("res://data/enemies/boss.tres"))
	eq(table.tiers_up_for(game.state), 1, "a beaten boss: one step rarer")
	var choice := table.make_choice(game.state, game.item_types, game.rarities, game.weapon_types)
	check(choice.title.contains("boss beaten"), "and the choice says so")


func test_killing_a_boss_is_remembered() -> void:
	var game := quiet("P..B...")
	var boss := game.state.enemies[0]
	boss.hp = 0
	game.state.remove_dead_enemies()
	eq(game.state.defeated_bosses, [boss.def] as Array[EnemyDef], "the boss counts as beaten")
	var other := quiet("P..c...")
	other.state.enemies[0].hp = 0
	other.state.remove_dead_enemies()
	eq(other.state.defeated_bosses.size(), 0, "a chaser is no boss")


func test_boss_plan_picks_the_boss_per_room() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	eq(cfg.boss_plan, [RoomContext.RANDOM_MINI, RoomContext.RANDOM_MINI, RoomContext.RANDOM_MAIN] as Array[StringName], "shipped: a random mini boss ends rooms 1 and 2, a random main boss room 3")
	cfg.boss_plan = [&"", &"boss"] as Array[StringName]
	eq(RoomContext.planned_boss(cfg, _enemies, 1), null, "an empty entry: no boss")
	eq(RoomContext.planned_boss(cfg, _enemies, 2).id, &"boss", "the named boss")
	eq(RoomContext.planned_boss(cfg, _enemies, 3), null, "past the plan: no boss")
	var design := Design.from_defaults(_base)
	eq(design.boss_plan, _base.boss_plan, "a design starts with the default plan")
	design.set_planned_boss(5, design.enemy_by_symbol("B"))
	eq(design.boss_plan.size(), 5, "the plan grows to the room")
	eq(design.planned_boss(5).id, &"boss", "and names the boss there")
	design.set_planned_boss(1, null)
	eq([design.planned_boss(1), design.make_config(_base).boss_plan[0]], [null, &""], "no boss in room 1, in the design and its game")
	check(design.bosses().all(func(e: EnemyDef) -> bool: return e.is_boss()) and design.bosses().size() == _enemies.filter(func(e: EnemyDef) -> bool: return e.is_boss()).size(), "the design's boss types are the shipped bosses")


func test_rewards_go_from_common_to_rare() -> void:
	var rarities: Array[Rarity] = []
	for id: StringName in [&"common", &"rare", &"legendary"]:
		var rarity := Rarity.new()
		rarity.id = id
		rarities.append(rarity)
	var options: Array[ChoiceOption] = []
	for id: StringName in [&"legendary", &"common", &"", &"rare", &"common"]:
		var item := ItemDef.new()
		item.rarity = id
		var option := GainItemOption.new()
		option.item = item
		options.append(option)
	var heal := HealOption.new()
	options.append(heal)
	var sorted := RewardTable.sort_by_rarity(options, rarities)
	eq(sorted.map(func(o: ChoiceOption) -> StringName: return o.get_rarity()), [&"", &"", &"common", &"common", &"rare", &"legendary"], "most common left, rarest right")
	eq(sorted[1], heal, "options without a rarity keep their order")
	check(sorted[2] == options[1] and sorted[3] == options[4], "ties keep their order")
	for i in 5:
		var game := make("PE.....c", {"rooms_per_run": 3})
		game.state.rng.seed = i
		moves(game, "R")
		var ranks := game.state.current_choice().options.map(func(o: ChoiceOption) -> int:
			var rarity := game.rarity_by_id(o.get_rarity())
			return game.rarities.find(rarity) if rarity != null else -1)
		var in_order := ranks.duplicate()
		in_order.sort()
		eq(ranks, in_order, "the offered rewards are sorted (seed %d)" % i)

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
	check(seen.has(&"sword"), "the common one comes up")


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
	eq(hp, {&"chaser": 2, &"turret": 2, &"kiter": 2, &"boss": 6}, "enemy health")
	eq(game.state.is_seen(Vector2i(14, 0)), true, "exit visible from the start")
	eq(game.state.is_visible(Vector2i(14, 0)), false, "but not in current vision")
	eq(game.try_move(U), true, "can move")


# --- generated rooms ---------------------------------------------------------

const ROOMS_PER_RUN := 3
const GENERATED_RUN_SEEDS := 20
const REPEATED_RUN_SEEDS := 3
const OTHER_SIZE_RUN_SEEDS := 2
const GAME_RUN_SEEDS := 2
const ENDLESS_RUN := 0
const SINGLE_ROOM_RUN := 1
const ENDLESS_RUN_SEEDS := 2
const LATE_ROOMS_OF_ENDLESS_RUN: Array[int] = [5, 9]
const LATE_BUDGET_OF_ROOM_SIZE := {Vector2i(9, 9): 16, Vector2i(12, 12): 26, Vector2i(16, 16): 26}
const SIDE_BELOW_MIN_SIZE := 4
const SOUND_ROOM := """
.....EEE....
............
..c.........
............
............
............
............
............
............
.....P......
"""
const ROOM_WITH_ENCLOSED_TILE := """
.....EEE....
............
..c...###...
......#.#...
......###...
............
............
............
............
.....P......
"""
const ROOM_WITH_SHORTCUT_THROUGH_HAZARD := """
...EEE...
.........
....c....
###^####.
.........
.........
.........
.........
...P.....
"""
const ROOM_WITH_EXIT_ON_ADJACENT_WALL := """
............
............
..c.........
E...........
E...........
E...........
............
............
............
.....P......
"""


func generated_source() -> GeneratedRoomSource:
	return _shipped.room_source as GeneratedRoomSource


func sized_source(width: int, height: int) -> GeneratedRoomSource:
	var source: GeneratedRoomSource = generated_source().duplicate()
	source.width = width
	source.height = height
	return source


## The generator tests play a plan with the warden in every room: a main boss
## brings its own chamber instead of a generated room.
const GENERATED_PLAN: Array[StringName] = [&"boss", &"boss", &"boss"]


func generated_config() -> GameConfig:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.boss_plan = GENERATED_PLAN.duplicate()
	return cfg


func room_context(run_seed: int, room_number: int) -> RoomContext:
	return RoomContext.make(generated_config(), _tiles, _enemies, run_seed, room_number, room_number == ROOMS_PER_RUN)


func room_problems(room: String) -> PackedStringArray:
	return RoomValidator.problems(room, room_context(1, 1), generated_source())


func mentions(found: PackedStringArray, part: String) -> bool:
	for problem in found:
		if problem.contains(part):
			return true
	return false


func first_attempt_room(source: GeneratedRoomSource, context: RoomContext, room: String) -> String:
	var text := source.make_room(context)
	eq([source.last_attempts, source.last_contradictions, source.last_unplaced, source.last_used_fallback], [1, 0, 0, false], "%s: one attempt, no rule conflict, nothing unplaced, no fallback" % room)
	eq(RoomValidator.problems(text, context, source), PackedStringArray(), "%s: no problem" % room)
	eq(Vector2i(text.find("\n"), RoomLoader.parse_rows(text).size()), source.room_size(), "%s: size" % room)
	return text


func generated_game(run_seed: int, rooms_per_run := ROOMS_PER_RUN) -> Game:
	var cfg := generated_config()
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = rooms_per_run
	cfg.rewards = null
	cfg.random_seed = run_seed
	return Game.new(cfg)


func boss_room_enemies(game: Game) -> int:
	var found := 0
	for enemy in game.state.enemies:
		if enemy.def.is_boss():
			found += 1
	return found


func threat_in(room_text: String) -> int:
	var threat := 0
	for character in room_text:
		for enemy in _enemies:
			if enemy.symbol == character:
				threat += enemy.threat
	return threat


func enter_next_room(game: Game) -> void:
	game.state.win("test")
	game.next_room()


func layout(game: Game) -> String:
	var rows: PackedStringArray = []
	for y in game.state.height:
		var row := ""
		for x in game.state.width:
			var pos := Vector2i(x, y)
			var enemy := game.state.enemy_at(pos)
			if pos == game.state.player.pos:
				row += game.config.player_symbol
			elif enemy != null:
				row += enemy.def.symbol
			else:
				row += game.state.tile_at(pos).symbol
		rows.append(row)
	return "\n".join(rows)


func test_generated_rooms_are_valid_on_the_first_attempt() -> void:
	var source := generated_source()
	check(source != null, "the shipped game has a generated room source")
	if source == null:
		return
	var texts := {}
	for run_seed in range(1, GENERATED_RUN_SEEDS + 1):
		for room_number in range(1, ROOMS_PER_RUN + 1):
			var room := "run seed %d, room %d" % [run_seed, room_number]
			var context := room_context(run_seed, room_number)
			var text := first_attempt_room(source, context, room)
			texts[text] = true
			if run_seed <= REPEATED_RUN_SEEDS:
				eq(source.make_room(context), text, "%s: the same room again" % room)
	eq(texts.size(), GENERATED_RUN_SEEDS * ROOMS_PER_RUN, "every seed and room number gives another room")


func test_generated_rooms_of_other_sizes() -> void:
	for room_size: Vector2i in [Vector2i(9, 9), Vector2i(10, 12), Vector2i(20, 16), Vector2i(24, 12), Vector2i(12, 24)]:
		var source := sized_source(room_size.x, room_size.y)
		for run_seed in range(1, OTHER_SIZE_RUN_SEEDS + 1):
			for room_number in range(1, ROOMS_PER_RUN + 1):
				var room := "%d x %d, run seed %d, room %d" % [room_size.x, room_size.y, run_seed, room_number]
				first_attempt_room(source, room_context(run_seed, room_number), room)


func test_generated_room_is_never_smaller_than_the_minimum() -> void:
	var source := sized_source(SIDE_BELOW_MIN_SIZE, SIDE_BELOW_MIN_SIZE)
	var text := source.make_room(room_context(1, 1))
	eq(source.last_used_fallback, false, "generated, not the fallback")
	eq(Vector2i(text.find("\n"), RoomLoader.parse_rows(text).size()), Vector2i(source.min_size, source.min_size), "sides grow to the minimum size")


func test_generated_rooms_late_in_an_endless_run() -> void:
	for room_size: Vector2i in LATE_BUDGET_OF_ROOM_SIZE:
		var source := sized_source(room_size.x, room_size.y)
		var budget: int = LATE_BUDGET_OF_ROOM_SIZE[room_size]
		for run_seed in range(1, ENDLESS_RUN_SEEDS + 1):
			for room_number: int in LATE_ROOMS_OF_ENDLESS_RUN:
				var room := "%d x %d, endless run seed %d, room %d" % [room_size.x, room_size.y, run_seed, room_number]
				var text := first_attempt_room(source, room_context(run_seed, room_number), room)
				eq(source.enemy_budget(room_number), budget, "%s: the budget is capped" % room)
				var threat := threat_in(text)
				check(threat > 0 and threat <= budget, "%s: threat %d within the budget" % [room, threat])


func test_generated_room_uses_the_symbols_of_the_given_types() -> void:
	var source := generated_source()
	var tiles: Array[TileDef] = []
	for tile in _tiles:
		var copy: TileDef = tile.duplicate()
		if copy.id == &"wall":
			copy.symbol = "X"
		tiles.append(copy)
	var context := RoomContext.make(generated_config(), tiles, _enemies, 1, 1, false)
	var text := source.make_room(context)
	eq(RoomValidator.problems(text, context, source), PackedStringArray(), "no problem with another wall symbol")
	eq(text, source.make_room(room_context(1, 1)).replace("#", "X"), "the same room in the other symbol")


func test_validator_rejects_broken_rooms() -> void:
	eq(room_problems(SOUND_ROOM), PackedStringArray(), "a sound room has no problem")
	check(mentions(room_problems(ROOM_WITH_ENCLOSED_TILE), "enclosed"), "an enclosed tile")
	check(mentions(room_problems(SOUND_ROOM.replace("P.", "Pc")), "steps from the start"), "an enemy next to the start")
	check(mentions(room_problems(ROOM_WITH_EXIT_ON_ADJACENT_WALL), "opposite"), "an exit on an adjacent wall")
	check(mentions(room_problems(SOUND_ROOM.replace("c", ".")), "no enemy"), "no enemy")
	check(mentions(room_problems(ROOM_WITH_SHORTCUT_THROUGH_HAZARD), "are far"), "an enemy that is only far when walking around a hazard")
	var left_out: Array[String] = ["c"]
	check(mentions(RoomValidator.problems(SOUND_ROOM, room_context(1, 1), generated_source(), left_out), "unplaced"), "an unplaced demand")


const SHIPPED_THREAT := {&"chaser": 2, &"kiter": 4, &"shooter": 0, &"turret": 3, &"boss": 8, &"death_belladonna": 10, &"ram": 8, &"pack_alpha": 8, &"mirror_shade": 8, &"eye": 10, &"gnome": 0, &"gnome_cage": 0, &"patchwork": 10}
const SHIPPED_BOSS := {&"chaser": EnemyDef.BossKind.NONE, &"kiter": EnemyDef.BossKind.NONE, &"shooter": EnemyDef.BossKind.NONE, &"turret": EnemyDef.BossKind.NONE, &"boss": EnemyDef.BossKind.MINI, &"death_belladonna": EnemyDef.BossKind.MAIN, &"ram": EnemyDef.BossKind.MINI, &"pack_alpha": EnemyDef.BossKind.MINI, &"mirror_shade": EnemyDef.BossKind.MINI, &"eye": EnemyDef.BossKind.MAIN, &"gnome": EnemyDef.BossKind.NONE, &"gnome_cage": EnemyDef.BossKind.NONE, &"patchwork": EnemyDef.BossKind.MAIN}


func enemy_values(enemies: Array[EnemyDef], property: StringName) -> Dictionary:
	var values := {}
	for enemy in enemies:
		values[enemy.id] = enemy.get(property)
	return values


func test_shipped_enemies_have_threat() -> void:
	var firing_range := {}
	for enemy in _enemies:
		firing_range[enemy.id] = enemy.behavior.firing_range()
	eq(enemy_values(_enemies, &"threat"), SHIPPED_THREAT, "threat; the shooter is kept out of generated rooms")
	eq(enemy_values(_enemies, &"boss"), SHIPPED_BOSS, "the warden is a mini boss, the death belladonna a main boss, the others are no bosses")
	eq(firing_range, {&"chaser": 0, &"kiter": 6, &"shooter": 8, &"turret": 6, &"boss": 0, &"death_belladonna": 0, &"ram": 0, &"pack_alpha": 0, &"mirror_shade": 0, &"eye": 0, &"gnome": 0, &"gnome_cage": 0, &"patchwork": 0}, "the ranged types fire along a lane")
	var shooting := ShootBehavior.new()
	shooting.max_range = 5
	var boss := BossBehavior.new()
	eq(boss.firing_range(), 0, "a boss without a base behaviour does not fire")
	boss.base = shooting
	eq(boss.firing_range(), 5, "a boss fires as far as its base behaviour")


func test_random_plan_entries_pick_a_boss_of_their_kind_per_run() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	var minis: Array[StringName] = []
	var mains := {}
	for run_seed in range(1, 31):
		var first := RoomContext.planned_boss(cfg, _enemies, 1, run_seed)
		var second := RoomContext.planned_boss(cfg, _enemies, 2, run_seed)
		var last := RoomContext.planned_boss(cfg, _enemies, 3, run_seed)
		check(first.boss == EnemyDef.BossKind.MINI and second.boss == EnemyDef.BossKind.MINI and last.boss == EnemyDef.BossKind.MAIN, "seed %d: mini, mini, main" % run_seed)
		check(first != second, "seed %d: two different mini bosses" % run_seed)
		eq(RoomContext.planned_boss(cfg, _enemies, 3, run_seed), last, "seed %d: the same pick every time" % run_seed)
		if not minis.has(first.id):
			minis.append(first.id)
		mains[last.id] = true
	eq(minis.size(), _enemies.filter(func(e: EnemyDef) -> bool: return e.boss == EnemyDef.BossKind.MINI).size(), "every mini boss comes up")
	eq(mains.size(), _enemies.filter(func(e: EnemyDef) -> bool: return e.boss == EnemyDef.BossKind.MAIN).size(), "every main boss comes up")
	var design := Design.from_defaults(_base)
	design.set_plan_entry(1, RoomContext.RANDOM_MAIN)
	eq([design.plan_entry(1), design.planned_boss(1)], [RoomContext.RANDOM_MAIN, null], "a design keeps a random entry, with no boss fixed")


func test_every_mini_boss_gets_a_generated_room() -> void:
	var source := generated_source()
	for boss in _enemies.filter(func(e: EnemyDef) -> bool: return e.boss == EnemyDef.BossKind.MINI):
		var cfg := generated_config()
		cfg.boss_plan = [boss.id, boss.id] as Array[StringName]
		for run_seed in range(1, 6):
			for room_number in [1, 2]:
				var context := RoomContext.make(cfg, _tiles, _enemies, run_seed, room_number, false)
				var text := source.make_room(context)
				var where := "%s, seed %d, room %d" % [boss.id, run_seed, room_number]
				eq(source.last_used_fallback, false, "%s: generated, not the fallback" % where)
				check(text.contains(boss.symbol), "%s: the boss is placed" % where)


func test_design_from_before_the_boss_plan_is_upgraded() -> void:
	var path := "user://_test_design_v8.tres"
	var old := Design.from_defaults(_base)
	old.version = 8
	old.boss_plan.clear()
	eq(old.save(path), OK, "saved as it was before the boss plan")
	var text := FileAccess.get_file_as_string(path).replace("boss = 1", "boss_room_only = true")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq(loaded.boss_plan, _base.boss_plan, "it gets the default plan")
	eq(loaded.enemy_by_symbol("B").boss, EnemyDef.BossKind.MINI, "its boss marked for the boss room is a mini boss")


func test_design_from_before_generated_rooms_is_upgraded() -> void:
	var path := "user://_test_design_v6.tres"
	var old := Design.from_defaults(_base)
	old.version = 6
	for enemy in old.enemies:
		enemy.threat = 0
		enemy.boss = EnemyDef.BossKind.NONE
	eq(old.save(path), OK, "saved as it was before generated rooms")
	var loaded := Design.load_saved(path, _base)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(loaded != null, "it loads")
	if loaded == null:
		return
	eq([loaded.version, loaded.generated_rooms], [Design.VERSION, false], "current, and it keeps playing its own room")
	eq(enemy_values(loaded.enemies, &"threat"), SHIPPED_THREAT, "enemies get their default threat")
	eq(enemy_values(loaded.enemies, &"boss"), SHIPPED_BOSS, "and the boss its boss kind")


func test_game_plays_generated_rooms() -> void:
	var source := generated_source()
	for run_seed in range(1, GAME_RUN_SEEDS + 1):
		var game := generated_game(run_seed)
		eq(game.run.seed, run_seed, "the run takes the configured seed")
		var layouts := {}
		for room_number in range(1, ROOMS_PER_RUN + 1):
			var room := "run seed %d, room %d" % [run_seed, room_number]
			eq([game.run.room_number, game.state.status], [room_number, GameState.Status.PLAYING], "%s: playing after opening" % room)
			eq(source.last_used_fallback, false, "%s: generated, not the fallback" % room)
			var bosses := 0
			var threat := 0
			for enemy in game.state.enemies:
				threat += enemy.def.threat
				if enemy.def.is_boss():
					bosses += 1
			eq(bosses, 1, "%s: the boss the plan names" % room)
			check(threat > 0 and threat <= source.enemy_budget(room_number), "%s: threat %d within the budget" % [room, threat])
			check(game.state.enemies.any(func(e: Unit) -> bool: return not e.alerted), "%s: an enemy is unaware at the start" % room)
			eq(layout(game), source.make_room(room_context(run_seed, room_number)), "%s: the room of its seed and number" % room)
			layouts[layout(game)] = true
			if room_number < ROOMS_PER_RUN:
				enter_next_room(game)
		eq(layouts.size(), ROOMS_PER_RUN, "run seed %d: every room is another" % run_seed)


func test_endless_run_follows_the_boss_plan() -> void:
	var game := generated_game(1, ENDLESS_RUN)
	game.config.boss_plan = [&"", &"boss"] as Array[StringName]
	game.restart()
	for room_number in range(1, ROOMS_PER_RUN + 1):
		var planned := 1 if room_number == 2 else 0
		eq([game.run.room_number, game.room_is_fallback, boss_room_enemies(game)], [room_number, false, planned], "room %d: generated, with the planned boss only" % room_number)
		if room_number < ROOMS_PER_RUN:
			enter_next_room(game)


func test_run_of_one_room_is_a_boss_room() -> void:
	var source := generated_source()
	for run_seed in range(1, GAME_RUN_SEEDS + 1):
		var game := generated_game(run_seed, SINGLE_ROOM_RUN)
		eq([source.last_attempts, source.last_contradictions, source.last_unplaced, game.room_is_fallback], [1, 0, 0, false], "run seed %d: one attempt, no rule conflict, nothing unplaced, no fallback" % run_seed)
		eq([game.state.status, boss_room_enemies(game)], [GameState.Status.PLAYING, 1], "run seed %d: playing a room with a boss" % run_seed)


func test_last_room_without_a_boss_type_gets_no_boss() -> void:
	var source := generated_source()
	var regulars: Array[EnemyDef] = []
	for enemy in _enemies:
		if not enemy.is_boss():
			regulars.append(enemy)
	var context := RoomContext.make(_shipped, _tiles, regulars, 1, ROOMS_PER_RUN, true)
	var text := source.make_room(context)
	eq(source.last_used_fallback, false, "generated, not the fallback")
	eq(RoomValidator.problems(text, context, source), PackedStringArray(), "no problem")


func test_room_source_without_a_room_falls_back_to_the_room_file() -> void:
	var source: GeneratedRoomSource = generated_source().duplicate()
	source.fallback = null
	var harmless: Array[EnemyDef] = []
	for enemy in _enemies:
		var copy: EnemyDef = enemy.duplicate()
		copy.threat = 0
		harmless.append(copy)
	var cfg: GameConfig = _shipped.duplicate()
	cfg.room_source = source
	cfg.random_seed = 1
	eq(source.make_room(RoomContext.make(cfg, _tiles, harmless, 1)), "", "the source has no room to give")
	var game := Game.new(cfg, "", _tiles, harmless)
	eq([game.room_is_fallback, game.state.status], [true, GameState.Status.PLAYING], "the game plays a fallback room")
	eq(layout(game), layout(Game.new(_base)), "the room of the room file")


func test_hourglass_rebuilds_the_generated_room() -> void:
	var game := generated_game(GAME_RUN_SEEDS + 1)
	var glass := usable(ItemDef.Kind.CONSUMABLE, RestartRoomEffect.new(), &"glass")
	game.state.gain_item(glass)
	var first_room := layout(game)
	enter_next_room(game)
	var entered := layout(game)
	check(entered != first_room, "room 2 is another room")
	var old := game.state
	eq(game.use_item(glass), true, "used")
	check(game.state != old, "a new room state")
	eq([game.run.room_number, layout(game)], [2, entered], "the same generated room as entered")


func test_room_text_overrides_the_room_source() -> void:
	var cfg: GameConfig = _shipped.duplicate()
	cfg.rules = _shipped.rules.duplicate()
	cfg.rules.rooms_per_run = ROOMS_PER_RUN
	cfg.rewards = null
	cfg.random_seed = 1
	var game := Game.new(cfg, "PE.....c")
	eq([game.state.width, game.state.height], [8, 1], "the given room")
	enter_next_room(game)
	eq([game.run.room_number, game.state.width, game.state.height], [2, 8, 1], "and the same as the next room")


func test_run_seed_is_rolled_unless_configured() -> void:
	var cfg: GameConfig = _base.duplicate()
	cfg.random_seed = 0
	check(Game.new(cfg, "PE.....c").run.seed > 0, "a seed is rolled")
	eq(make("PE.....c").run.seed, 1, "the configured seed is taken")

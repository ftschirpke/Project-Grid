extends "res://tests/rules_test.gd"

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
	arm(game, list)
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
	eq(game.state.history.moves.size(), 0, "nothing happened")
	eq(game.try_move(U), true, "but a step works")


func test_standing_still_is_a_move() -> void:
	var game := make("P^.", NO_KILL_WIN)
	give(game, ["stay"])
	moves(game, "R") # onto the hazard, mid-turn
	var start := game.state.player.pos
	eq(game.try_offset(Vector2i.ZERO), true, "standing still passes time")
	eq(game.state.player.pos, start, "the player stays")
	eq(game.state.history.moves, [Vector2i(1, 0), Vector2i.ZERO] as Array[Vector2i], "and it is in the history")
	eq(game.state.trail.size(), 3, "one trail entry per move")
	eq(game.state.history.turn_count, 1, "it was the second move of the turn")
	eq(game.state.player.hp, 2, "ending the turn on the hazard hurts as usual")


func test_standing_still_costs_one_step_on_slow_terrain() -> void:
	var game := make("P~.", NO_KILL_WIN)
	give(game, ["stay"])
	moves(game, "R") # two steps: a whole turn
	eq(game.state.history.turn_count, 1, "wading in took the turn")
	game.try_offset(Vector2i.ZERO)
	eq(game.state.history.turn_step, 1, "standing still on it takes one step")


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
	blocked.state.loadout.moves.append(dash)
	eq(blocked.try_offset(Vector2i(2, 0)), false, "a dash does not pass a wall")
	dash.jumps = true
	eq(blocked.try_offset(Vector2i(2, 0)), true, "with the jump switch it does")
	dash.jumps = false
	eq(blocked.try_offset(Vector2i(0, 2)), true, "and without it, it still crosses free tiles")

	var over := make("Pc.", NO_KILL_WIN)
	over.state.enemies[0].stun = 99
	over.state.loadout.moves.append(dash)
	eq(over.state.can_player_move(Vector2i(2, 0)), false, "a dash does not pass an enemy")


func test_one_allowing_move_is_enough() -> void:
	var game := make("P#.", NO_KILL_WIN)
	var dash := MoveDef.new()
	dash.offsets = [Vector2i(2, 0)] as Array[Vector2i]
	var leap := MoveDef.new()
	leap.offsets = [Vector2i(2, 0)] as Array[Vector2i]
	leap.jumps = true
	game.state.loadout.moves.append(dash)
	eq(game.state.can_player_move(Vector2i(2, 0)), false, "the dash alone is blocked")
	game.state.loadout.moves.append(leap)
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
	arm(game, list)
	eq(game.preview_offset(Vector2i(1, -2)).hits.size(), 0, "no hit without standing still first")
	game.try_offset(Vector2i.ZERO)
	eq(game.state.history.progress(leap), 1, "standing still is the first move of the pattern")
	eq(game.preview_offset(Vector2i(1, -2)).hits[0].tiles, [Vector2i(3, 1)], "as written: hits to the left of the landing")
	eq(game.preview_offset(Vector2i(-1, -2)).hits[0].tiles, [Vector2i(3, 1)], "mirrored: hits to the right of the landing")
	eq(game.preview_offset(Vector2i(1, -1)).valid, false, "a move the player lacks is not valid")
	game.try_offset(Vector2i(-1, -2))
	eq(game.state.enemies[0].hp, 1, "the mirrored jump hit the chaser")


func test_player_without_moves_is_boxed_in() -> void:
	var game := make(OPEN_ROOM, NO_KILL_WIN)
	game.state.loadout.moves.clear()
	eq(game.state.player_has_valid_move(), false, "no move at all")
	eq(game.try_move(U), true, "the boxed-in rule passes the turn")
	eq(game.state.history.moves.size(), 0, "without a move")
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

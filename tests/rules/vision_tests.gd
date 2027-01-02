extends "res://tests/rules_test.gd"

const FIELD := """
.........
.........
.........
.........
....P....
.........
.........
.........
.........
"""


func with_vision(room: String, radius: float, overrides: Dictionary = {}) -> Game:
	var game := quiet(room, overrides)
	game.config.player = game.config.player.duplicate()
	game.config.player.vision_radius = radius
	game.restart()
	give(game, ["stay"])
	return game


## One text per row: o in view, - remembered, _ unknown.
func picture(game: Game) -> Array[String]:
	var rows: Array[String] = []
	for y in game.state.height:
		var row := ""
		for x in game.state.width:
			var pos := Vector2i(x, y)
			row += "o" if game.state.is_visible(pos) else ("-" if game.state.is_seen(pos) else "_")
		rows.append(row)
	return rows


func visible_count(game: Game) -> int:
	return "".join(picture(game)).count("o")


func test_vision_is_a_circle_around_the_player() -> void:
	eq(picture(with_vision(FIELD, 3.0)), [
		"_________",
		"____o____",
		"__ooooo__",
		"__ooooo__",
		"_ooooooo_",
		"__ooooo__",
		"__ooooo__",
		"____o____",
		"_________",
	] as Array[String], "three tiles in a straight line")


func test_vision_distance_can_be_measured_differently() -> void:
	eq(visible_count(with_vision(FIELD, 3.0, {"distance_metric": Grid.Metric.MANHATTAN})), 25, "in walking steps: a diamond")
	eq(visible_count(with_vision(FIELD, 3.0, {"distance_metric": Grid.Metric.CHEBYSHEV})), 49, "diagonals count as one: a square")


func test_walls_hide_what_is_behind_them() -> void:
	eq(picture(with_vision("..#..\nP.#..\n..#..", 9.0)), ["ooo__", "ooo__", "ooo__"] as Array[String], "up to and including the wall")
	eq(picture(with_vision("..#.\nP...\n..#.", 9.0)), ["ooo_", "oooo", "ooo_"] as Array[String], "a gap shows only what lies straight behind it")


func test_only_tiles_that_block_sight_hide() -> void:
	var bush := TileDef.new()
	bush.blocks_sight = true
	var window := TileDef.new()
	window.blocks_movement = true
	window.blocks_projectiles = true
	for case: Array in [[bush, "oo_"], [window, "ooo"]]:
		var game := with_vision("P..", 9.0, {"remember_seen_tiles": false})
		game.state.set_tile(Vector2i(1, 0), case[0])
		stand_still(game)
		eq(picture(game), [case[1]] as Array[String], "a bush hides, a window does not")


func test_vision_follows_the_player_and_remembers() -> void:
	var game := with_vision("P.....", 1.0, {"player_moves_per_turn": 2})
	eq(picture(game), ["oo____"] as Array[String], "at the start")
	moves(game, "RR")
	eq(picture(game), ["-ooo__"] as Array[String], "tiles seen once stay on the map")
	moves(game, "R")
	eq(picture(game), ["--ooo_"] as Array[String], "also after the first move of a turn")
	var forgetful := with_vision("P.....", 1.0, {"remember_seen_tiles": false})
	moves(forgetful, "RR")
	eq(picture(forgetful), ["_ooo__"] as Array[String], "not with the rule off")


func test_exit_is_known_from_the_start() -> void:
	for remember: bool in [true, false]:
		var game := with_vision("P....E", 1.0, {"remember_seen_tiles": remember})
		eq(picture(game), ["oo___-"] as Array[String], "known, but not in view (remembering %s)" % remember)


func test_without_fog_everything_is_in_view() -> void:
	eq(picture(with_vision("P.#..", 1.0, {"fog_enabled": false})), ["ooooo"] as Array[String], "far tiles and behind walls")


func test_next_room_starts_unknown() -> void:
	var game := with_vision("P..E..", 1.0, {"rooms_per_run": 0})
	game.config.rewards = null
	moves(game, "RRR")
	game.next_room()
	eq(picture(game), ["oo_-__"] as Array[String], "nothing but the exit is remembered from the last room")


func test_no_enemy_notices_the_player_from_the_fog() -> void:
	var rows := [".......", "..#....", "...##..", "P......", "..#.#..", "....#..", "......."]
	var noticing := 0
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != ".":
				continue
			var room := rows.duplicate()
			room[y] = room[y].substr(0, x) + "c" + room[y].substr(x + 1)
			var game := quiet("\n".join(room))
			var enemy := game.state.enemies[0]
			enemy.def = EnemyDef.new()
			enemy.def.sight_range = 99.0
			enemy.alerted = false
			stand_still(game)
			if enemy.alerted:
				noticing += 1
			eq(enemy.alerted, game.state.is_visible(enemy.pos), "enemy on %s" % enemy.pos)
	check(noticing > 0, "some do notice")

extends SceneTree
## Headless test of the view: plays the real main scene with keys and clicks
## (ViewUser) and reads the running game or the design. It cannot see pixels.
##   godot --headless --path . --script res://tests/run_view_smoke.gd
## Every method that starts with test_ runs on a fresh main scene. Uses its own
## files in local/ and removes them, so a real sandbox design is left alone.

const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")
const ViewUser := preload("res://tests/view_user.gd")
const ViewContent := preload("res://tests/view_content.gd")
const WINDOW := Vector2i(1280, 720)
const DESIGN := "res://local/_smoke_design.tres"
const SETTINGS := "res://local/_smoke_settings.cfg"
const UNUSABLE := "res://local/_smoke_design.unusable.tres"
const INSTANT_ENEMIES := "[display]\nshow_enemy_phase=false\n"
const SHOWN_ENEMIES := "[display]\nshow_enemy_phase=true\n"
const TIME_SCALE := 8.0
const TEST_TIMEOUT_MS := 10000
const PHASE_TIMEOUT_MS := 1500
const PARTS: Array[String] = ["AbilityPanel", "MoveIndicator", "BoardView", "HotBar", "SidePanel"]
const LIST_TABS := {"Classes": &"classes", "Moves": &"moves", "Weapons": &"weapons", "Abilities": &"abilities"}
const TABS: Array[String] = ["Map", "Classes", "Moves", "Weapons", "Abilities", "Bosses", "Numbers"]
const START := Vector2i.ZERO
const WAY_TO_EXIT: Array[Key] = [KEY_D, KEY_D, KEY_D, KEY_D, KEY_D, KEY_S, KEY_S, KEY_S, KEY_S]
const KEY_INTO_WALL := KEY_A

var content: ViewContent
var user: ViewUser
var main: Control
var _failures := 0
var _checks := 0
var _script_errors := ScriptErrorCounter.new()
var _current_test := ""
var _test_running := false


func _initialize() -> void:
	OS.add_logger(_script_errors)
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_fail(what)


func eq(actual: Variant, expected: Variant, what: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [what, expected, actual])


func _fail(what: String) -> void:
	_failures += 1
	print("FAIL  %s: %s" % [_current_test, what])


func _run() -> void:
	root.size = WINDOW
	Engine.time_scale = TIME_SCALE
	OS.low_processor_usage_mode_sleep_usec = 1
	_remove_files()
	content = ViewContent.new()
	user = ViewUser.new(self)
	user.missed.connect(func(what: String) -> void: _fail("there is no %s" % what))
	for method in get_method_list():
		if method.name.begins_with("test_"):
			await _run_test(method.name)
	_remove_files()
	ViewContent.remove()
	OS.remove_logger(_script_errors)
	print("\n%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## A script error ends a coroutine without a signal, so a plain await would hang.
func _run_test(test: String) -> void:
	_current_test = test
	var errors_before := _script_errors.count
	var deadline := Time.get_ticks_msec() + TEST_TIMEOUT_MS
	_test_running = true
	_finish_test(test)
	while _test_running and _script_errors.count == errors_before and Time.get_ticks_msec() < deadline:
		await process_frame
	await _quit_game()
	if _script_errors.count > errors_before:
		_fail("script error")
	elif _test_running:
		_fail("does not end")
	_remove_files()


func _finish_test(test: String) -> void:
	await call(test)
	if test == _current_test:
		_test_running = false


func _remove_files() -> void:
	for path: String in [DESIGN, SETTINGS, UNUSABLE]:
		_remove(path)


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# --- Starting and reading the game -------------------------------------------

func _start(settings := INSTANT_ENEMIES, room := "") -> void:
	_write(SETTINGS, settings)
	var config: GameConfig = content.config
	if room != "":
		config = config.duplicate()
		config.room_source = _source_of(room)
	await _start_with(config)


func _start_with(config: GameConfig) -> void:
	main = (load("res://src/view/main.tscn") as PackedScene).instantiate()
	main.design_path = DESIGN
	main.settings_path = SETTINGS
	if config != null:
		main.config = config
	root.add_child(main)
	user.main = main
	await user.wait()


func _quit_game() -> void:
	if is_instance_valid(main):
		main.queue_free()
		await process_frame
	main = null


func _start_again() -> void:
	await _quit_game()
	await _start_with(content.config)


func _source_of(room: String) -> RoomSource:
	var path := ViewContent.DIR.path_join("other_room.txt")
	_write(path, room)
	var source := FixedRoomSource.new()
	source.room_file = path
	return source


func _state() -> GameState:
	return main.game.state


func _design() -> Design:
	return main._design


func _saved() -> Design:
	return Design.load_saved(DESIGN, main.config)


func _side() -> SidePanel:
	return main.find_children("*", "SidePanel", true, false)[0]


func _board() -> BoardView:
	return main.find_children("*", "BoardView", true, false)[0]


func _indicator() -> MoveIndicator:
	return main.find_children("*", "MoveIndicator", true, false)[0]


func _hotbar() -> HotBar:
	return main.find_children("*", "HotBar", true, false)[0]


func _names(list: Array) -> Array:
	return list.map(func(item: Resource) -> String: return item.get(&"display_name"))


func _named(list: Array, title: String) -> Resource:
	return list[_names(list).find(title)]


func _toggle_sandbox() -> void:
	await user.key(KEY_D, true)


func _open(tab: String) -> void:
	if not user.sandbox().visible:
		await _toggle_sandbox()
	await user.open_tab(tab)


## The board's top edge in the move indicator's coordinates.
func _board_top_in_indicator() -> float:
	return _board().board_rect().position.y + _board().global_position.y - _indicator().global_position.y


func _check_every_part_shows_the_game() -> void:
	for part in PARTS:
		check(user.first(part).get(&"game") == main.game, "the %s shows the running game" % part)


func _reset_to_defaults() -> void:
	await user.press("Reset to defaults")
	_reset_dialog().get_ok_button().pressed.emit()
	await user.wait()


func _reset_dialog() -> ConfirmationDialog:
	return main.find_children("*", "ConfirmationDialog", true, false)[0]


func _wait_for_enemy_phase() -> void:
	var deadline := Time.get_ticks_msec() + PHASE_TIMEOUT_MS
	while _board().phase_banner != "" and Time.get_ticks_msec() < deadline:
		await process_frame


## A rejected move: no time passes, the screen is drawn again.
func _bump_into_wall() -> void:
	await user.key(KEY_INTO_WALL)


func _gain(items: Array) -> void:
	for item: ItemDef in items:
		_state().gain_item(item)
	await _bump_into_wall()


func _gain_option(item: ItemDef) -> GainItemOption:
	var option := GainItemOption.new()
	option.item = item
	return option


func _offer(items: Array) -> void:
	var options: Array[ChoiceOption] = []
	options.assign(items.map(_gain_option))
	_state().offer_choice(Choice.new("Pick", options))
	await _bump_into_wall()


func _cards() -> Array:
	return user.shown("ItemCard")


func _card_titles() -> Array:
	return _cards().map(func(card: ItemCard) -> String: return card.title)


## Makes the edit in the open sandbox, closes it and expects the edit to be played and saved.
func _expect_played(what: String, edit: Callable) -> void:
	if user.sandbox().visible:
		await _toggle_sandbox()
	_remove(DESIGN)
	await _toggle_sandbox()
	var before: Game = main.game
	await edit.call()
	await _toggle_sandbox()
	check(main.game != before, "%s restarts the room" % what)
	check(FileAccess.file_exists(DESIGN), "%s is saved" % what)
	await _toggle_sandbox()


func _controls_outside_window() -> String:
	var window := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(0.5)
	var out: PackedStringArray = []
	for control: Control in user.shown("Control"):
		if not _is_scrolled(control) and not window.encloses(control.get_global_rect()):
			out.append("%s %s" % [control.get_class(), control.get_global_rect()])
	return ", ".join(out)


func _is_scrolled(control: Control) -> bool:
	var up := control.get_parent()
	while up is Control:
		if up is ScrollContainer or up is ItemList:
			return true
		up = up.get_parent()
	return false


func _widest_scrolled_part_fits() -> bool:
	return user.shown("ScrollContainer").all(func(scroll: ScrollContainer) -> bool:
		return (scroll.get_child(0) as Control).size.x <= scroll.size.x)


# --- Playing -----------------------------------------------------------------

func test_window_shows_the_running_game() -> void:
	await _start()
	eq(main.get_global_rect().size, Vector2(WINDOW), "the game fills the window")
	check(not user.sandbox().visible, "the sandbox starts closed")
	eq(_controls_outside_window(), "", "everything fits the window")
	_check_every_part_shows_the_game()
	eq(_indicator().arrow_rects().size(), 2, "one arrow per move of the turn")
	var arrows := _indicator().arrow_rects()
	var arrow_row := arrows[0].merge(arrows[-1])
	var board_top := _board_top_in_indicator()
	check(arrow_row.end.y <= board_top, "the arrows sit above the board")
	check(board_top - arrow_row.end.y <= 30.0, "close to it, not up at the window's top")
	check(arrow_row.position.x >= 0.0 and arrow_row.end.x <= _indicator().size.x, "the arrows fit their row")
	check(_indicator().boss_bar_rect() == Rect2(), "no boss seen yet: no health bar")
	eq(_board().previews.size(), 4, "a preview per step")
	eq(_side().previews.size(), 4, "also in the status column")


func test_key_makes_one_move_per_press() -> void:
	await _start()
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i.RIGHT, "D steps right")
	eq(_indicator().used_count(), 1, "one arrow is used")
	user.send_key(KEY_D, KEY_D, false, false)
	user.send_key(KEY_D, KEY_D, false, true, true)
	user.send_key(KEY_S, KEY_S, true)
	user.send_key(KEY_L, KEY_L)
	await user.wait()
	eq(_state().history.moves.size(), 1, "releasing, holding, Ctrl and other keys make no move")
	check(not user.sandbox().visible, "Ctrl with another key does not open the sandbox")


func test_default_keys_step_in_their_direction() -> void:
	await _start()
	await user.keys([KEY_D, KEY_S, KEY_A, KEY_W])
	eq(_state().history.moves, [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP] as Array[Vector2i], "D S A W")
	await user.keys([KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_UP])
	eq(_state().history.moves.slice(4), [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP] as Array[Vector2i], "arrows")


func test_move_keys_follow_position_on_keyboard() -> void:
	await _start()
	user.send_key(KEY_Z, KEY_S)
	await user.wait()
	eq(_state().player.pos, START + Vector2i.DOWN, "the key in the place of S steps down, whatever its letter")
	user.send_key(KEY_D, KEY_NONE)
	await user.wait()
	eq(_state().player.pos, START + Vector2i(1, 1), "a key without a position counts by its letter")


func test_clicking_tile_moves_there() -> void:
	await _start()
	await user.click_board(Vector2i(3, 3))
	await user.click_board(Vector2i(0, 1), MOUSE_BUTTON_RIGHT)
	eq(_state().player.pos, START, "a tile out of reach and the right button do nothing")
	await user.click_board(Vector2i(0, 1))
	eq(_state().player.pos, Vector2i(0, 1), "a click on a tile in reach moves there")


func test_enemy_phase_is_shown_and_blocks_input() -> void:
	await _start(SHOWN_ENEMIES)
	await _gain([content.charm, content.bell])
	await user.key(KEY_D)
	check(not main.game.is_enemy_phase_pending(), "the enemies wait for the last move of the turn")
	await user.key(KEY_D)
	check(main.game.is_enemy_phase_pending() and _board().phase_banner != "", "the enemy phase is announced")
	check(_board().previews.is_empty() and _side().previews.is_empty(), "no moves are on offer")
	eq(_indicator().used_count(), 2, "all arrows are used")
	await user.keys([KEY_D, KEY_F])
	eq(_state().player.pos, START + Vector2i(2, 0), "moves are ignored")
	eq(_state().cooldown_left(content.bell), 0, "items are ignored")
	await _wait_for_enemy_phase()
	check(not main.game.is_enemy_phase_pending() and _board().phase_banner == "", "the enemy phase ends by itself")
	eq(_state().history.turn_count, 1, "one turn has passed")
	eq(_indicator().used_count(), 0, "all arrows are free again")
	eq(_board().previews.size(), 4, "moves are on offer again")
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i(3, 0), "moves work again")


func test_enemy_phase_display_is_switched_and_remembered() -> void:
	await _start(SHOWN_ENEMIES + "\n[move_keys]\nK=Vector2i(0, -1)\n")
	check(_side().show_enemy_phase, "the setting is read")
	check(_side().log_lines.is_empty(), "nothing is logged yet")
	await user.key(KEY_P)
	check(not _side().show_enemy_phase, "the status column says so")
	check(not _side().log_lines.is_empty(), "the log too")
	await user.keys([KEY_D, KEY_D])
	eq(_state().history.turn_count, 1, "P turns the display off: the enemies act at once")
	await _start_again()
	check(not _side().show_enemy_phase, "also after a new start")
	await user.keys([KEY_D, KEY_D])
	eq(_state().history.turn_count, 1, "still off after a new start")
	await user.key(KEY_K)
	eq(_state().player.pos, START + Vector2i(2, 1), "the other settings are kept")
	await user.keys([KEY_P, KEY_D])
	check(main.game.is_enemy_phase_pending(), "P turns it on again")


func test_art_is_switched_and_remembered() -> void:
	await _start()
	check(not _board().art, "plain colours at first")
	await user.key(KEY_T)
	eq([_board().art, _side().art], [true, true], "T shows the art on the board and in the legend")
	check(not _side().log_lines.is_empty(), "the log says so")
	await _start_again()
	eq([_board().art, _side().art], [true, true], "also after a new start")
	await user.key(KEY_T)
	eq([_board().art, _side().art], [false, false], "T turns it off again")


func test_settings_file_changes_move_keys() -> void:
	await _start(INSTANT_ENEMIES + "\n[move_keys]\nK=Vector2i(0, -1)\nD=false\nNoSuchKey=Vector2i(1, 0)\n")
	await user.key(KEY_K)
	eq(_state().player.pos, START + Vector2i.DOWN, "an added key moves, written with y up")
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i.DOWN, "a key set to false is free")
	await user.key(KEY_RIGHT)
	eq(_state().player.pos, START + Vector2i(1, 1), "the default keys still work")


func test_restart_key_starts_new_run() -> void:
	await _start()
	await _gain([content.charm])
	await user.keys([KEY_D, KEY_S])
	var before := _state()
	await user.key(KEY_R)
	check(_state() != before and _state().player.pos == START, "the room starts over")
	check(main.game.run.items.is_empty(), "without items")
	check(_side().log_lines.is_empty(), "with an empty log")
	eq(_indicator().used_count(), 0, "with a full turn")
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i.RIGHT, "and goes on")
	check(not _side().log_lines.is_empty(), "with a log of what happens")


func test_item_keys_use_items() -> void:
	await _start()
	await _gain([content.bell, content.tonic, content.clock])
	_side().log_lines.append("")
	await user.key(KEY_3)
	eq(_side().log_lines[-1], "", "an empty slot does nothing")
	await user.key(KEY_1)
	eq(main.game.run.items.size(), 3, "nothing to heal at full health")
	check(_side().log_lines[-1] != "", "the log says that it cannot be used now")
	_state().player.hp = 1
	await user.key(KEY_F)
	eq(_state().cooldown_left(content.bell), 3, "F uses the active item")
	await user.key(KEY_1)
	eq(_state().player.hp, 3, "1 uses the first consumable")
	eq(main.game.run.items, [content.bell, content.clock] as Array[ItemDef], "which is gone")
	eq(_state().history.moves.size(), 0, "using items is no move")


func test_item_that_restarts_room_shows_new_room() -> void:
	await _start()
	await _gain([content.clock])
	_state().player.hp = 2
	await user.key(KEY_D)
	var before := _state()
	await user.key(KEY_1)
	check(_state() != before and _state().player.pos == START and _state().player.hp == 5, "the room is as it was entered")
	var lines := _side().log_lines.size()
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i.RIGHT, "and is played on")
	check(_side().log_lines.size() > lines, "with a log of what happens")


func test_item_use_that_costs_a_move_brings_enemy_phase() -> void:
	var config: GameConfig = content.config.duplicate()
	config.rules = config.rules.duplicate()
	config.rules.item_use_costs_a_move = true
	await _start_with(config)
	await _gain([content.bell])
	await user.keys([KEY_D, KEY_F])
	check(main.game.is_enemy_phase_pending() and _board().phase_banner != "", "the enemy phase is announced")
	await _wait_for_enemy_phase()
	eq(_state().history.turn_count, 1, "and ends the turn")


func test_hotbar_shows_what_is_carried() -> void:
	await _start()
	eq(_hotbar_titles(), ["Stick"], "only the weapon at first")
	await _gain([content.tonic, content.clock, content.bell, content.charm, content.charm])
	eq(_hotbar_titles(), ["Charm", "Charm", "Bell", "Tonic", "Clock", "Stick"], "passive, active, consumables, weapons")


func _hotbar_titles() -> Array:
	var bar := _hotbar()
	var middle := bar.slot_rect(content.charm).get_center().y if bar.slot_rect(content.charm).has_area() else bar.size.y * 0.6
	var titles := []
	var last := ""
	for x in range(0, int(bar.size.x), 4):
		var tip := bar.get_tooltip(Vector2(x, middle))
		if tip != last and tip != "":
			var holder: Control = bar._make_custom_tooltip(tip)
			titles.append((holder.get_child(0) as ItemCard).title)
			holder.free()
		last = tip
	return titles


func test_clicking_hotbar_slot_uses_item() -> void:
	await _start()
	await _gain([content.charm, content.bell, content.tonic])
	_state().player.hp = 1
	await user.hover(_hotbar().get_global_transform() * _hotbar().slot_rect(content.tonic).get_center())
	await _click_slot(content.charm)
	await _click_slot(content.tonic, MOUSE_BUTTON_RIGHT)
	await user.click(_hotbar().get_global_rect().position + Vector2(2, 2))
	eq(main.game.run.items.size(), 3, "hovering, a passive item, the right button and the empty bar do nothing")
	await _click_slot(content.tonic)
	eq(_state().player.hp, 3, "a click uses a consumable")
	await _click_slot(content.bell)
	eq(_state().cooldown_left(content.bell), 3, "and an active item")


func _click_slot(item: ItemDef, button := MOUSE_BUTTON_LEFT) -> void:
	await user.click(_hotbar().get_global_transform() * _hotbar().slot_rect(item).get_center(), button)


func test_choice_is_picked_by_click() -> void:
	await _start()
	await _offer([content.tonic, content.charm])
	eq(_card_titles(), ["Tonic", "Charm"], "a card per option")
	check(_cards().all(func(card: ItemCard) -> bool: return card.size == ItemCard.SIZE), "all of one size")
	check(_board().previews.is_empty(), "no moves are on offer")
	await user.key(KEY_D)
	eq(_state().player.pos, START, "no moves while a choice is open")
	await user.click_control(_cards()[1])
	eq(main.game.run.items, [content.charm] as Array[ItemDef], "a click picks the card")
	eq(_card_titles(), [], "and closes the choice")
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i.RIGHT, "the game goes on")


func test_very_slow_tile_shows_every_enemy_phase() -> void:
	await _start(SHOWN_ENEMIES)
	var bog: TileDef = _state().tile_at(START).duplicate()
	bog.move_cost = 5
	_state().set_tile(START + Vector2i(1, 0), bog)
	await user.key(KEY_D)
	await _wait_for_enemy_phase()
	eq([main.game.is_enemy_phase_pending(), _state().history.turn_count], [false, 2], "five steps end two turns")
	eq(_state().player.pos, START + Vector2i(1, 0), "and the player arrives")


func test_choice_is_picked_by_number() -> void:
	await _start()
	await _gain([content.clock])
	await _offer([content.tonic, content.charm])
	await user.key(KEY_9)
	eq(_card_titles().size(), 2, "a number without a card picks nothing")
	await user.key(KEY_2)
	eq(main.game.run.items, [content.clock, content.charm] as Array[ItemDef], "2 picks the second card and uses no item")


func test_moves_start_from_the_new_tile_after_teleport() -> void:
	await _start()
	await _gain([content.scroll])
	await user.key(KEY_1)
	check(_state().player.pos != START, "the player is elsewhere")
	check(_board().previews.all(func(preview: Dictionary) -> bool: return preview.target == _state().player.pos + preview.offset), "the moves on offer start there")


func test_choices_open_one_after_the_other() -> void:
	await _start()
	_state().offer_choice(Choice.new("First", [_gain_option(content.charm)] as Array[ChoiceOption]))
	await _offer([content.tonic, content.clock])
	eq(_card_titles(), ["Charm"], "the first choice")
	await user.key(KEY_1)
	eq(_card_titles(), ["Tonic", "Clock"], "then the next")


func test_enter_leads_to_next_room_after_reward() -> void:
	await _start()
	await _gain([content.charm])
	var first_room := _state()
	await user.key(KEY_ENTER)
	check(_state() == first_room, "Enter does nothing in an unfinished room")
	await user.keys(WAY_TO_EXIT)
	eq(_state().status, GameState.Status.WON, "the exit wins the room")
	check(not _cards().is_empty(), "a reward is offered")
	check(_board().previews.is_empty(), "no moves are on offer")
	await user.key(KEY_ENTER)
	check(_state() == first_room, "the reward comes first")
	await user.keys([KEY_1, KEY_ENTER])
	eq(main.game.run.room_number, 2, "Enter leads to the next room")
	check(_cards().is_empty(), "the choice is gone")
	check(main.game.run.items.has(content.charm), "items come along")
	eq(_state().player.pos, START, "from its start")
	eq(_board().previews.size(), 4, "moves are on offer again")
	_side().log_lines.append("")
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i.RIGHT, "and played")
	check(_side().log_lines[-1] != "", "with a log of what happens")


func test_won_room_can_be_explored_before_moving_on() -> void:
	await _start()
	var first_room := _state()
	await user.key(KEY_X)
	check(not first_room.exploring, "X does nothing in an unfinished room")
	await user.keys(WAY_TO_EXIT)
	await user.key(KEY_X)
	eq(first_room.status, GameState.Status.WON, "the reward comes first")
	await user.keys([KEY_1, KEY_X])
	eq([_state() == first_room, first_room.status, first_room.exploring], [true, GameState.Status.PLAYING, true], "X goes back into the room")
	await user.keys([KEY_W, KEY_S])
	eq(first_room.status, GameState.Status.WON, "entering the exit again ends it")
	check(_cards().is_empty(), "without a second reward")
	await user.keys([KEY_X, KEY_ENTER])
	eq([main.game.run.room_number, _state().exploring], [2, false], "Enter moves on while exploring")


func test_rooms_from_source_or_file_are_told_apart() -> void:
	await _start()
	var fixed := _side().room_kind
	await _quit_game()
	await _start(INSTANT_ENEMIES, "P..\n...")
	eq(_state().width, 3, "the room source makes the room")
	check(_side().room_kind not in ["", fixed], "the status column says so")
	await _quit_game()
	await _start(INSTANT_ENEMIES, "; no room")
	eq(_state().width, 6, "without a room from the source the room file is played")
	check(_side().room_kind not in ["", fixed, "generated"], "and the status column tells it is a fallback")


func _hinted_keys() -> Array:
	return ["WASD", "Space", "Q E Z C"].filter(_side().move_hint.contains)


# --- Sandbox: opening, closing, saving ---------------------------------------

func test_sandbox_opens_over_the_game() -> void:
	await _start()
	await _toggle_sandbox()
	check(user.sandbox().visible and _state().history.moves.is_empty(), "Ctrl+D opens the sandbox and is no move")
	await user.keys([KEY_S, KEY_R, KEY_P])
	user.send_key(KEY_D, KEY_D, true, true, true)
	user.send_key(KEY_D, KEY_D, true, false)
	await user.wait()
	check(user.sandbox().visible and _state().history.moves.is_empty(), "the game ignores keys under it")
	var same_game: Game = main.game
	await _toggle_sandbox()
	check(not user.sandbox().visible and main.game == same_game, "closing without edits keeps the room")
	check(not FileAccess.file_exists(DESIGN), "and writes no file")
	await user.key(KEY_S)
	eq(_state().player.pos, START + Vector2i.DOWN, "the game goes on")


func test_every_tab_fits_the_window() -> void:
	await _start()
	for tab in TABS:
		await _open(tab)
		eq(user.open_tab_title(), tab, "a click opens the tab")
		eq(_controls_outside_window(), "", "%s fits the window" % tab)
		check(_widest_scrolled_part_fits(), "%s needs no sideways scrolling" % tab)
	await _open("Map")
	var canvas := user.first("MapCanvas")
	check(canvas.size.x > 400 and canvas.size.y > 400, "the map has room")


func test_close_button_plays_the_edits() -> void:
	await _start()
	await user.key(KEY_D)
	check(not _side().log_lines.is_empty(), "the room has a log")
	await _open("Numbers")
	await user.set_number(["Player", "Max Health"], "7")
	await user.press("Close and play")
	check(not user.sandbox().visible, "the sandbox is closed")
	eq(_state().player.max_hp, 7, "the edit is played")
	check(_side().log_lines.is_empty(), "the log starts empty")
	_check_every_part_shows_the_game()


func test_reopening_keeps_tab_and_selection() -> void:
	await _start()
	await _open("Weapons")
	await user.select("Wand")
	await user.press("Sweep")
	await _toggle_sandbox()
	await _toggle_sandbox()
	eq(user.open_tab_title(), "Weapons", "the tab")
	eq(user.selected(), "Wand", "the selection")


func test_edits_are_loaded_on_next_start() -> void:
	await _start()
	var note := _side().sandbox_note
	await _open("Weapons")
	await user.select("Club")
	await user.rename("Mace")
	await user.press("Player has it")
	await _open("Map")
	await _paint("Wall", Vector2i(3, 1))
	await _toggle_sandbox()
	check(_side().sandbox_note != note, "the status column tells the room is edited")
	await _start_again()
	check(_side().sandbox_note != note, "also after a new start")
	eq(_names(_state().loadout.weapons), ["Mace"], "the edited weapon is carried")
	eq(_state().tile_at(Vector2i(3, 1)).id, &"wall", "the edited room is played")
	await _open("Weapons")
	check(user.entries().has("Mace") and not user.entries().has("Club"), "the sandbox shows the edits")


func test_typed_number_counts_without_enter() -> void:
	await _start()
	await _open("Numbers")
	await user.type_number(["Player", "Max Health"], "6")
	await _toggle_sandbox()
	eq(_state().player.max_hp, 6, "it is played")
	eq(_saved().player.max_health, 6, "and saved")


func test_closing_while_typing_a_name_keeps_it() -> void:
	await _start()
	await _open("Weapons")
	await user.rename("Cane")
	await _toggle_sandbox()
	eq(_names(_state().loadout.weapons), ["Cane"], "the name is played")
	await user.key(KEY_D)
	eq(_state().player.pos, START + Vector2i.RIGHT, "keys move again")


func test_closing_the_window_saves_open_edits() -> void:
	await _start()
	await _open("Numbers")
	await user.type_number(["Player", "Max Health"], "9")
	main.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(FileAccess.file_exists(DESIGN) and _saved().player.max_health == 9, "the typed number is saved")


func test_testing_aids_apply_to_the_running_room() -> void:
	await _start()
	var note := _side().sandbox_note
	check(not note.contains("fog off") and not note.contains("invulnerable"), "no aid is on at first")
	var same_game: Game = main.game
	await user.keys([KEY_D, KEY_A])
	check(not _state().is_visible(Vector2i(5, 4)), "there is fog")
	await _toggle_sandbox()
	await user.press("Fog off")
	await _toggle_sandbox()
	check(main.game == same_game and _state().history.moves.size() == 2, "fog off does not restart the room")
	check(_state().is_visible(Vector2i(5, 4)), "everything is visible")
	check(_side().sandbox_note != note and _side().sandbox_note.contains("fog off"), "the status column says so")
	check(_saved().fog_off and not _saved().invulnerable, "the aid is saved")
	note = _side().sandbox_note
	await _toggle_sandbox()
	await user.press("Invulnerable")
	await _toggle_sandbox()
	check(main.game.config.rules.player_invulnerable and _side().sandbox_note != note, "invulnerable works the same way")
	await _start_again()
	check(not main.game.config.rules.fog_enabled and main.game.config.rules.player_invulnerable, "both are on after a new start")
	await _toggle_sandbox()
	check(user.is_on("Fog off") and user.is_on("Invulnerable"), "and shown as on")
	await user.press("Fog off")
	await _toggle_sandbox()
	check(main.game.config.rules.fog_enabled, "the fog is back")


func test_reset_returns_to_defaults_after_asking() -> void:
	await _start()
	var note := _side().sandbox_note
	await user.key(KEY_D)
	await _toggle_sandbox()
	await user.press("Fog off")
	await _open("Map")
	await user.press("Dummy")
	await _open("Numbers")
	var fields := user.shown("SpinBox").size()
	await user.set_number(["Player", "Max Health"], "8")
	await _open("Weapons")
	await user.press("Delete")
	await _toggle_sandbox()
	await _toggle_sandbox()
	await user.press("Reset to defaults")
	check(_reset_dialog().visible and FileAccess.file_exists(DESIGN), "nothing is reset before the answer")
	_reset_dialog().hide()
	await _reset_to_defaults()
	eq(_names(_state().loadout.weapons), ["Stick"], "the defaults are played")
	check(not FileAccess.file_exists(DESIGN), "the saved design is removed")
	eq(_side().sandbox_note, note, "the status column says defaults")
	check(not user.is_on("Fog off") and main.game.config.rules.fog_enabled, "the testing aids are off")
	check(user.entries().has("Stick"), "the sandbox shows the defaults")
	await _open("Map")
	check(user.is_on("Dummy"), "the brush in use is still shown")
	await _open("Numbers")
	eq(user.number(["Player", "Max Health"]).value, 5.0, "the numbers are the defaults")
	eq(user.shown("SpinBox").size(), fields, "each is shown once")
	var same_game: Game = main.game
	await _toggle_sandbox()
	check(main.game == same_game and not FileAccess.file_exists(DESIGN), "closing afterwards changes nothing")


func test_unusable_design_is_set_aside() -> void:
	print("(the next loading errors are expected: the test loads a broken file)")
	_write(DESIGN, "this is not a design")
	await _start()
	eq(_names(_state().loadout.weapons), ["Stick"], "the defaults are played")
	check(not FileAccess.file_exists(DESIGN), "the file is out of the way")
	eq(FileAccess.get_file_as_string(UNUSABLE), "this is not a design", "and kept under another name")


# --- Sandbox: lists ----------------------------------------------------------

func test_list_tabs_add_rename_duplicate_and_delete() -> void:
	await _start()
	for tab: String in LIST_TABS:
		var property: StringName = LIST_TABS[tab]
		await _open(tab)
		var names := _names(_design().get(property))
		eq(user.entries(), names, "%s lists all" % tab)
		eq(user.selected(), names[0], "%s: the first is selected" % tab)
		await user.select(names[1])
		eq([user.selected(), user.name_shown()], [names[1], names[1]], "%s: a click selects" % tab)

		await _expect_played("%s: New" % tab, user.press.bind("New"))
		var list: Array = _design().get(property)
		eq(list.size(), names.size() + 1, "%s: New adds one" % tab)
		eq(user.selected(), list[-1].display_name, "%s: and selects it" % tab)

		check(user.selected() != "", "%s: it has a name" % tab)
		if tab != "Abilities":
			check(not user.owned_entries().has(user.selected()), "%s: the player does not have it yet" % tab)

		await user.select(names[1])
		await _expect_played("%s: a new name" % tab, user.rename.bind("Zed"))
		eq(list[1].display_name, "Zed", "%s: the name changes" % tab)
		eq(user.selected(), "Zed", "%s: also in the list" % tab)

		await _expect_played("%s: Duplicate" % tab, user.press.bind("Duplicate"))
		list = _design().get(property)
		eq(list.size(), names.size() + 2, "%s: Duplicate adds one" % tab)
		var copy: Resource = list[-1]
		eq(user.selected(), copy.get(&"display_name"), "%s: and selects it" % tab)
		eq(_parts_of(copy), _parts_of(list[1]), "%s: with the same parts" % tab)
		var ids := list.map(func(item: Resource) -> StringName: return item.get(&"id"))
		check(ids.all(func(id: StringName) -> bool: return id != &"" and ids.count(id) == 1), "%s: every one has its own id" % tab)

		await _expect_played("%s: Delete" % tab, user.press.bind("Delete"))
		list = _design().get(property)
		check(list.size() == names.size() + 1 and not list.has(copy), "%s: Delete removes it" % tab)
		eq(user.selected(), list[-1].display_name, "%s: the last one is selected" % tab)
		await user.select("Zed")
		await user.press("Delete")
		eq(user.selected(), names[2], "%s: the next one is selected" % tab)


func _parts_of(item: Resource) -> Array:
	if item is ClassDef:
		return item.moves
	if item is WeaponDef:
		return item.abilities
	if item is MoveDef:
		return [item.offsets, item.jumps]
	return [item.sequence, item.area, item.rotatable, item.mirrorable, item.effects.size()]


func test_list_tabs_work_when_empty() -> void:
	await _start()
	for tab: String in LIST_TABS:
		var property: StringName = LIST_TABS[tab]
		await _open(tab)
		for i in user.entries().size():
			await user.press("Delete")
		eq(user.entries(), [], "%s can be emptied" % tab)
		await user.press("Delete")
		await user.press("Duplicate")
		check(_design().get(property).is_empty(), "%s: nothing to delete or duplicate" % tab)
		if tab in ["Classes", "Moves"]:
			check(_warns(), "%s: a player who cannot move is warned about" % tab)
	await _open("Abilities")
	await _toggle_sandbox()
	check(_state().loadout.moves.is_empty() and _state().loadout.weapons.is_empty() and _state().loadout.abilities.is_empty(), "the empty design is played")
	for tab: String in LIST_TABS:
		await _open(tab)
		await user.press("New")
		eq(user.entries().size(), 1, "%s starts again with New" % tab)


func test_duplicate_is_edited_on_its_own() -> void:
	await _start()
	await _open("Moves")
	await user.select("Slant")
	await user.press("Duplicate")
	await user.click_offset(ViewContent.HOP)
	await _open("Abilities")
	await user.select("Poke")
	await user.press("Duplicate")
	await user.click_offset(ViewContent.RIGHT)
	eq((_design().moves[-1] as MoveDef).offsets.size(), 5, "the copied move changes")
	eq((_named(_design().moves, "Slant") as MoveDef).offsets.size(), 4, "the original does not")
	eq(_design().abilities[-1].sequence.size(), 2, "the copied ability changes")
	eq((_named(_design().abilities, "Poke") as AbilityDef).sequence.size(), 1, "the original does not")


func test_duplicate_weapon_keeps_its_rarity() -> void:
	await _start()
	await _open("Weapons")
	var rare: WeaponDef = _design().weapons.filter(func(weapon: WeaponDef) -> bool: return weapon.rarity != &"common")[0]
	await user.select(rare.display_name)
	await user.press("Duplicate")
	eq(_design().weapons[-1].rarity, rare.rarity, "same rarity as the original")


# --- Sandbox: classes and moves ----------------------------------------------

func test_class_is_given_and_taken() -> void:
	await _start()
	await _open("Classes")
	eq(user.owned_entries(), ["Walker"], "the list marks the player's class")
	await user.select("Monk")
	check(not user.is_on("Player has it"), "not owned yet")
	await _expect_played("a second class", user.press.bind("Player has it"))
	eq(_names(_state().loadout.classes), ["Walker", "Monk"], "both classes are played")
	eq(user.owned_entries(), ["Walker", "Monk"], "the list marks both")
	check(user.is_on("Player has it"), "owned now")
	await user.select("Dancer")
	check(not user.is_enabled("Player has it"), "a third class cannot be taken")
	check(user.says("2"), "a warning tells the limit")
	await user.select("Walker")
	check(user.is_enabled("Player has it"), "an owned class can be given back")
	await user.press("Player has it")
	eq(user.owned_entries(), ["Monk"], "the class is gone")
	await user.select("Dancer")
	check(user.is_enabled("Player has it"), "there is room for another class")


func test_moves_of_class_are_switched() -> void:
	await _start()
	await _open("Classes")
	var walker: ClassDef = _design().classes[0]
	var preview := user.first("OffsetGrid") as OffsetGrid
	eq(preview.hinted.size(), 4, "the preview shows the steps")
	check(user.is_on("Step") and not user.is_on("Hop"), "the boxes show the moves of the class")
	await _expect_played("a move of a class", user.press.bind("Hop"))
	eq(_names(walker.moves), ["Step", "Hop"], "the class has the move")
	check((user.first("OffsetGrid") as OffsetGrid).hinted.has(ViewContent.HOP), "the preview shows it")
	await _open("Moves")
	eq(user.owned_entries(), ["Step", "Hop"], "the moves tab marks it")
	await _open("Classes")
	await user.press("Step")
	await user.press("Hop")
	check(walker.moves.is_empty(), "moves are taken away")
	check(_warns(), "a player without moves is warned about")
	await user.press("Hop")
	check(not _warns(), "the warning ends")
	await user.press("Player has it")
	check(_warns(), "a player without classes is warned about")


func _warns() -> bool:
	return user.says("cannot move")


func test_move_given_in_sandbox_is_played() -> void:
	await _start()
	await _open("Classes")
	await user.select("Walker")
	for move: String in ["Stay", "Slant", "Hop"]:
		await user.press(move)
	await _toggle_sandbox()
	await user.key(KEY_SPACE)
	eq(_state().history.moves, [Vector2i.ZERO] as Array[Vector2i], "Space stands still")
	await user.key(KEY_C)
	eq(_state().player.pos, Vector2i(1, 1), "C steps down and right")
	await user.key(KEY_E)
	eq(_state().player.pos, Vector2i(2, 0), "E up and right")
	await user.key(KEY_Z)
	eq(_state().player.pos, Vector2i(1, 1), "Z down and left")
	await user.key(KEY_Q)
	eq(_state().player.pos, Vector2i(0, 0), "Q up and left")
	await user.keys([KEY_S, KEY_S])
	await user.click_board(Vector2i(1, 0))
	eq(_state().player.pos, Vector2i(1, 0), "a click on its tile makes the hop")


func test_move_is_edited() -> void:
	await _start()
	await _open("Moves")
	await user.press("New")
	var made: MoveDef = _design().moves[-1]
	check(not made.jumps and user.says("no tile"), "a new move reaches nothing")
	await _expect_played("a tile of a move", user.click_offset.bind(Vector2i(3, -3)))
	eq(made.offsets, [Vector2i(3, -3)] as Array[Vector2i], "a click adds the tile")
	check(not user.says("no tile"), "the warning ends")
	await user.click_offset(Vector2i.ZERO)
	eq(made.offsets.size(), 2, "the centre makes it standing still")
	await user.click_offset(Vector2i(3, -3))
	eq(made.offsets, [Vector2i.ZERO] as Array[Vector2i], "another click removes the tile")
	await _expect_played("jumping", user.press.bind("Jumps"))
	check(made.jumps, "the move jumps")
	await user.select("Step")
	check(not user.is_on("Jumps"), "the box belongs to the selected move")
	await user.press("Delete")
	check(_state().loadout.moves.size() == 1 and user.says("cannot move"), "a player without moves is warned about")


# --- Sandbox: weapons --------------------------------------------------------

func test_weapon_is_carried_and_dropped() -> void:
	await _start()
	await _open("Weapons")
	eq(user.owned_entries(), ["Stick"], "the list marks the carried weapon")
	await user.select("Club")
	await _expect_played("another weapon", user.press.bind("Player has it"))
	eq(user.owned_entries(), ["Club"], "with one slot it replaces the first")
	eq(_names(_state().loadout.abilities), ["Sweep"], "its abilities are played")
	await user.press("Player has it")
	eq(user.owned_entries(), [], "and is dropped")
	await _open("Numbers")
	await user.set_number(["Player", "Max Weapons"], "2")
	await _open("Weapons")
	for weapon: String in ["Stick", "Club"]:
		await user.select(weapon)
		await user.press("Player has it")
	await _toggle_sandbox()
	eq(_names(_state().loadout.weapons), ["Stick", "Club"], "with two slots both are carried")
	eq(_names(_state().loadout.abilities), ["Poke", "Sweep"], "with the abilities of both")


func test_abilities_of_weapon_are_switched() -> void:
	await _start()
	await _open("Weapons")
	check(user.is_on("Poke") and not user.is_on("Sweep"), "the boxes show the abilities of the weapon")
	await _expect_played("an ability of a weapon", user.press.bind("Sweep"))
	eq(_names(_state().loadout.abilities), ["Poke", "Sweep"], "the ability is played")
	await user.press("Poke")
	eq(_names(_design().weapons[0].abilities), ["Sweep"], "and another is taken away")


func test_weapon_out_of_reach_of_moves_is_flagged() -> void:
	await _start()
	await _open("Weapons")
	await user.select("Wand")
	check(user.says("Prayer"), "a pattern the moves cannot walk is named")
	await user.press("Prayer")
	check(not user.says("Prayer"), "not once the weapon is without it")
	await user.press("Prayer")
	check(user.says("Prayer"), "and again with it")
	await _open("Classes")
	await user.select("Monk")
	await user.press("Player has it")
	await _open("Weapons")
	check(not user.says("Prayer"), "a class with the move ends the warning")


func test_roll_chances_follow_every_edit() -> void:
	await _start()
	await _open("Weapons")
	await user.select("Crown")
	check(_chances_tell(["100%", "Club"], ["Stick", "Wand", "Crown"]), "only what is not carried, walkable and has a weight")
	await _expect_played("a weight", user.set_number.bind(["Roll weights", "Legendary"], "9"))
	eq(_design().rarities[2].roll_weight, 9.0, "the weight changes")
	await user.set_number(["Roll weights", "Rare"], "2.5")
	eq(_design().rarities[1].roll_weight, 2.5, "also by halves")
	check(_chances_tell(["25%", "Club", "75%", "Crown"], ["Wand"]), "3 to 9")
	var pick_rarity := func() -> void: await user.choose_entry(user.first("OptionButton") as OptionButton, 0)
	await _expect_played("a rarity", pick_rarity)
	eq((_named(_design().weapons, "Crown") as WeaponDef).rarity, &"common", "the rarity changes")
	check(_chances_tell(["100%", "Club", "Crown"], ["Wand"]), "both are common")
	await user.press("Prayer")
	check(_chances_tell(["Club"], ["Crown"]), "an ability out of reach takes it out")
	await user.press("Prayer")
	await user.press("Player has it")
	check(_chances_tell(["Club", "Stick"], ["Crown"]), "so does carrying it")


func _chances_tell(present: Array, absent: Array) -> bool:
	var text := user.text_after("Chance when a weapon is rolled")
	return present.all(text.contains) and not absent.any(text.contains)


func test_rolled_weapon_is_carried() -> void:
	await _start()
	await _open("Weapons")
	check((user.first("OptionButton") as OptionButton).selected == 0, "the rarity of the weapon is shown")
	await user.set_number(["Roll weights", "Common"], "0")
	await user.press("Roll and carry")
	eq(user.owned_entries(), ["Stick"], "nothing can be rolled")
	await user.set_number(["Roll weights", "Legendary"], "1")
	await _expect_played("a roll", user.press.bind("Roll and carry"))
	eq(user.owned_entries(), ["Crown"], "the rolled weapon is carried")
	eq(user.selected(), "Crown", "and selected")
	check(user.says("Crown"), "a text tells what was rolled")
	eq((user.first("OptionButton") as OptionButton).selected, 2, "with its rarity")


func test_rewards_roll_from_edited_weapons_and_rarities() -> void:
	await _start()
	await _open("Weapons")
	await user.select("Crown")
	await user.press("Delete")
	await user.press("New")
	await user.rename("Mace")
	await user.press("Sweep")
	await user.choose_entry(user.first("OptionButton") as OptionButton, 2)
	await user.set_number(["Roll weights", "Common"], "0")
	await user.set_number(["Roll weights", "Rare"], "0")
	await user.set_number(["Roll weights", "Legendary"], "1")
	await _toggle_sandbox()
	await user.keys(WAY_TO_EXIT)
	check(_card_titles().has("Mace"), "the only weapon with a chance is offered")
	for card: ItemCard in _cards():
		if card.title == "Mace":
			await user.click_control(card)
	eq(_names(_state().loadout.weapons), ["Mace"], "and carried after the pick")


# --- Sandbox: abilities ------------------------------------------------------

func test_new_ability_joins_carried_weapon() -> void:
	await _start()
	await _open("Abilities")
	eq(user.owned_entries(), ["Poke"], "the list marks the abilities of the carried weapon")
	await user.press("New")
	var made: AbilityDef = _design().abilities[-1]
	check(_design().weapons[0].abilities.has(made) and user.owned_entries().size() == 2, "the new one is among them")
	check(not made.area.is_empty() and made.effects.size() == 1, "and does something")
	await _expect_played("a weapon of an ability", user.press.bind("Stick"))
	check(not _design().weapons[0].abilities.has(made), "a click takes it from the weapon")
	eq(user.owned_entries(), ["Poke"], "the list follows")
	await user.press("Club")
	check(_design().weapons[1].abilities.has(made), "and gives it to another")


func test_pattern_is_edited() -> void:
	await _start()
	await _open("Abilities")
	await user.press("New")
	var made: AbilityDef = _design().abilities[-1]
	await user.press("Remove last")
	await user.press("Clear")
	eq((user.first("OffsetGrid") as OffsetGrid).hinted.size(), 4, "the grid shows where the player's moves lead")
	await _expect_played("a move of a pattern", user.click_offset.bind(ViewContent.UP))
	await user.click_offset(ViewContent.RIGHT)
	eq(made.sequence, [ViewContent.UP, ViewContent.RIGHT] as Array[Vector2i], "clicks add moves")
	check(not user.says("no moves to walk"), "steps can be walked")
	await user.click_offset(ViewContent.HOP)
	check(user.says("no moves to walk"), "a hop cannot")
	await _expect_played("a shorter pattern", user.press.bind("Remove last"))
	eq(made.sequence.size(), 2, "Remove last takes one away")
	check(not user.says("no moves to walk"), "the warning ends")
	await _expect_played("an empty pattern", user.press.bind("Clear"))
	check(made.sequence.is_empty(), "Clear takes all away")


func test_switches_of_ability() -> void:
	await _start()
	await _open("Abilities")
	var poke: AbilityDef = _design().abilities[0]
	check(user.is_on("Rotatable") and not user.is_on("Mirrorable"), "the boxes show the ability")
	await _expect_played("rotatable", user.press.bind("Rotatable"))
	await _expect_played("mirrorable", user.press.bind("Mirrorable"))
	check(not poke.rotatable and poke.mirrorable, "both are switched")
	var picker := user.first("ColorPickerButton") as ColorPickerButton
	eq(picker.color, poke.color, "the colour is shown")
	await _expect_played("a colour", func() -> void: picker.color_changed.emit(Color.RED))
	eq(poke.color, Color.RED, "the colour changes")


func test_effects_are_added_edited_and_removed() -> void:
	await _start()
	await _open("Abilities")
	var poke: AbilityDef = _design().abilities[0]
	await _expect_played("an effect", user.press.bind("+ Stun"))
	check(poke.effects.size() == 2 and poke.effects[1] is StunEffect, "+ Stun adds a stun")
	await _expect_played("a number of an effect", user.set_number.bind(["Effects", "Stun", "Turns"], "4"))
	eq((poke.effects[1] as StunEffect).turns, 4, "its number changes")
	await _expect_played("one effect less", user.press.bind("Remove"))
	check(poke.effects.size() == 1 and poke.effects[0] is StunEffect, "Remove takes the first away")
	await user.press("Remove")
	check(poke.effects.is_empty(), "the last one too")
	await user.press("+ Damage")
	check(poke.effects.size() == 1 and poke.effects[0] is DamageEffect, "+ Damage adds damage")
	check(_widest_scrolled_part_fits(), "no sideways scrolling")


func test_area_belongs_to_selected_ability() -> void:
	await _start()
	await _open("Abilities")
	await user.press("Own area")
	await user.select("Sweep")
	await user.click_area(ViewContent.RIGHT)
	check(_design().abilities[1].area.has(ViewContent.RIGHT), "a click edits the selected ability")
	check(not _design().abilities[0].effects[0].area.has(ViewContent.RIGHT), "not the one selected before")


func test_effect_gets_own_area() -> void:
	await _start()
	await _open("Abilities")
	var poke: AbilityDef = _design().abilities[0]
	var damage := poke.effects[0]
	await _expect_played("a tile of the area", user.click_area.bind(ViewContent.RIGHT))
	eq(poke.area, [ViewContent.UP, ViewContent.RIGHT] as Array[Vector2i], "clicks edit the shared area")
	await _expect_played("an own area", user.press.bind("Own area"))
	eq(damage.area, poke.area, "it starts as a copy")
	var areas := user.first("OptionButton") as OptionButton
	eq([areas.item_count, areas.selected], [2, 1], "it is the area on show")
	await user.click_area(Vector2i(-2, 3))
	check(damage.area.has(Vector2i(-2, 3)) and not poke.area.has(Vector2i(-2, 3)), "clicks edit the own area only")
	await user.choose_entry(user.first("OptionButton") as OptionButton, 0)
	await user.click_area(ViewContent.RIGHT)
	check(not poke.area.has(ViewContent.RIGHT) and damage.area.has(ViewContent.RIGHT), "the shared area can be picked again")
	await user.choose_entry(user.first("OptionButton") as OptionButton, 1)
	for offset: Vector2i in damage.area.duplicate():
		await user.click_area(offset)
	check(damage.area.is_empty() and not user.is_on("Own area"), "an emptied own area is the shared one again")
	await user.click_area(ViewContent.UP)
	check(poke.area.is_empty() and damage.area.is_empty(), "clicks edit the shared area again")
	await user.press("Own area")
	check(not damage.area.is_empty(), "an own area is never empty at first")
	await user.press("Own area")
	check(damage.area.is_empty(), "and is switched off again")
	await user.click_area(Vector2i(3, 3))
	check(damage.area.is_empty() and poke.area.has(Vector2i(3, 3)), "then clicks edit the shared area")
	await user.click_area(Vector2i(3, 3))
	await user.press("Own area")
	await user.press("Remove")
	await user.click_area(ViewContent.RIGHT)
	eq(poke.area, [ViewContent.RIGHT] as Array[Vector2i], "without the effect the shared area is edited")


# --- Sandbox: map ------------------------------------------------------------

func _map_point(cell: Vector2i) -> Vector2:
	return user.map_point(cell, Vector2i(_design().width(), _design().height()))


func _paint(brush: String, cell: Vector2i) -> void:
	await user.press(brush)
	await user.click(_map_point(cell))


func test_map_is_painted() -> void:
	await _start()
	await _open("Map")
	check(user.is_on("Floor"), "the brush in use is shown")
	await user.click(_map_point(Vector2i(4, 3)))
	eq(_design().cell(Vector2i(4, 3)), ".", "the brush starts as floor and removes an enemy")
	await _expect_played("a painted tile", _paint.bind("Wall", Vector2i(1, 1)))
	eq(_state().tile_at(Vector2i(1, 1)).id, &"wall", "a wall is painted")
	await _paint("Dummy", Vector2i(2, 2))
	await _paint("Player start", Vector2i(5, 0))
	await user.press("Wall")
	await user.drag([_map_point(Vector2i(0, 2)), _map_point(Vector2i(1, 2))])
	await user.click(_map_point(Vector2i(1, 1)), MOUSE_BUTTON_RIGHT)
	await user.drag([_map_point(Vector2i(0, 3)), _map_point(Vector2i(0, 2))], MOUSE_BUTTON_RIGHT)
	await user.hover(_map_point(Vector2i(1, 2)))
	await user.click(_map_point(Vector2i(1, 2)), MOUSE_BUTTON_MIDDLE)
	eq(_design().rows, PackedStringArray([".....P", "......", ".#d...", "......", ".....E"]), "painted, dragged, and cleared with the right button")
	await user.click(user.first("MapCanvas").get_global_rect().position + Vector2(1, 1))
	await user.click(_map_point(Vector2i(5, 0)))
	eq(_design().player_pos(), Vector2i(5, 0), "the player start cannot be painted over")
	await _toggle_sandbox()
	eq(_state().player.pos, Vector2i(5, 0), "the player starts there")
	eq(_state().enemies[0].pos, Vector2i(2, 2), "the enemy stands there")


func test_map_is_resized() -> void:
	await _start()
	await _open("Map")
	var boxes := user.shown("SpinBox")
	eq([boxes[0].value, boxes[1].value], [6.0, 5.0], "the boxes show the size")
	await _expect_played("a new size", func() -> void:
		await user.type_into(boxes[0].get_line_edit(), "9")
		await user.key(KEY_ENTER))
	await user.type_into(boxes[1].get_line_edit(), "4")
	await user.key(KEY_ENTER)
	await _toggle_sandbox()
	eq([_state().width, _state().height], [9, 4], "width and height are played")
	await _toggle_sandbox()
	await user.type_into(boxes[0].get_line_edit(), "1")
	await user.key(KEY_ENTER)
	eq(_design().width(), Design.MIN_SIZE, "not smaller than the smallest room")
	await user.type_into(boxes[0].get_line_edit(), "99")
	await user.key(KEY_ENTER)
	eq(_design().width(), Design.MAX_SIZE, "not larger than the largest")


func test_fixed_room_game_offers_no_generated_rooms() -> void:
	await _start()
	await _open("Map")
	check(not user.is_enabled("Play generated rooms") and not user.is_enabled("Generate"), "no room source, nothing to offer")
	check(not user.is_on("Play generated rooms"), "and nothing switched on")


func test_edited_map_is_played_instead_of_generated_rooms() -> void:
	await _start(INSTANT_ENEMIES, "P..\n...\n...")
	await _open("Map")
	check(user.is_on("Play generated rooms") and user.is_enabled("Generate"), "generated rooms are on")
	await _paint("Wall", Vector2i(1, 1))
	check(not user.is_on("Play generated rooms"), "painting turns them off")
	await _toggle_sandbox()
	eq(_state().width, 6, "the painted room is played")
	check(not _saved().generated_rooms, "the switch is saved")
	await _toggle_sandbox()
	await _expect_played("generated rooms", user.press.bind("Play generated rooms"))
	eq(_state().width, 3, "the box turns them on again")
	await user.type_into(user.shown("SpinBox")[0].get_line_edit(), "7")
	await user.key(KEY_ENTER)
	check(not user.is_on("Play generated rooms"), "resizing turns them off too")
	await user.press("Generate")
	eq(_design().rows, PackedStringArray(["P..", "...", "..."]), "Generate fills the map with a room")
	var boxes := user.shown("SpinBox")
	eq([boxes[0].value, boxes[1].value], [3.0, 3.0], "the size boxes follow")
	check(not user.is_on("Play generated rooms"), "to be played as it is")
	await _paint("Wall", Vector2i(2, 1))
	await _toggle_sandbox()
	eq(_state().tile_at(Vector2i(2, 1)).id, &"wall", "and can be edited")
	await _toggle_sandbox()
	await _reset_to_defaults()
	check(user.is_on("Play generated rooms") and _design().generated_rooms, "a reset brings generated rooms back")


func test_generate_without_a_room_keeps_the_map() -> void:
	await _start(INSTANT_ENEMIES, "; no room")
	await _open("Map")
	var rows := _design().rows
	await user.press("Generate")
	eq(_design().rows, rows, "nothing is generated, nothing is lost")


func test_shipped_game_generates_rooms() -> void:
	_write(SETTINGS, INSTANT_ENEMIES)
	await _start_with(null)
	check(main.config.room_source != null and _design().generated_rooms, "the defaults play generated rooms")
	eq(_state().status, GameState.Status.PLAYING, "a room is played")
	check(_state().player_has_valid_move(), "with a move to make")
	eq(_side().room_kind, "generated", "the status column says so")
	await _open("Map")
	eq(_controls_outside_window(), "", "the map tab fits the window")
	var before := _design().room_text()
	await _expect_played("a room from Generate", user.press.bind("Generate"))
	check(_design().room_text() != before and _design().is_usable(), "a new room is made")
	eq(_state().player.pos, _design().player_pos(), "and played")
	check(_state().player_has_valid_move(), "with a move to make")


# --- Sandbox: numbers --------------------------------------------------------

func test_numbers_are_edited() -> void:
	await _start()
	await _open("Numbers")
	await _expect_played("a whole number", user.set_number.bind(["Player", "Max Health"], "8"))
	eq(_state().player.max_hp, 8, "the player's health")
	await user.set_number(["Player", "Vision Radius"], "2.5")
	eq(_design().player.vision_radius, 2.5, "a number with a half")
	await user.set_number(["Dummy", "Max Health"], "3")
	eq(_named(_design().enemies, "Dummy").max_health, 3, "a number of an enemy")
	var behavior: ChaseBehavior = _named(_design().enemies, "Brute").behavior
	await user.set_number(["Brute", "Chase Behavior", "Damage"], "2")
	await _expect_played("a switch", user.switch_after.bind(["Brute", "Chase Behavior", "Attack After Move"]))
	check(behavior.damage == 2 and behavior.attack_after_move, "a number and a switch of its behaviour")
	await user.set_number(["Thorns", "Tile Damage Effect", "Amount"], "6")
	eq(_named(_design().tiles, "Thorns").on_end_step[0].amount, 6, "a number of a tile effect")


func test_numbers_stay_in_their_range() -> void:
	await _start()
	await _open("Numbers")
	await user.set_number(["Player", "Max Health"], "0")
	eq(_design().player.max_health, 1, "not below the lowest")
	await user.set_number(["Player", "Max Classes"], "50")
	eq(_design().player.max_classes, 4, "not above the highest")


## Turns the test content's dummy into a boss of `kind` in the Bosses tab.
func _make_dummy_a_boss(kind: EnemyDef.BossKind) -> EnemyDef:
	await _open("Bosses")
	var dummy: EnemyDef = _design().enemy_by_symbol("d")
	var editor := user.first("BossEditor") as BossEditor
	editor.set_kind(dummy, kind)
	editor.refresh()
	editor.changed.emit()
	await user.wait()
	return dummy


func test_main_boss_health_bar_sits_over_the_board() -> void:
	await _start()
	await _make_dummy_a_boss(EnemyDef.BossKind.MAIN)
	await user.press("Close and play")
	var bar := _indicator().boss_bar_rect()
	var arrows := _indicator().arrow_rects()
	check(bar.size.x > 100.0, "a main boss shows its health bar at once")
	check(arrows[0].end.y < bar.position.y and bar.end.y <= _board_top_in_indicator(), "under the arrows, above the board")
	check(_board_top_in_indicator() - bar.end.y <= 20.0, "close to the board")
	var board := _board().board_rect()
	var board_middle := board.get_center().x + _board().global_position.x - _indicator().global_position.x
	check(absf(bar.get_center().x - board_middle) < 1.0, "centred over the board")
	check(_state().exit_sealed(), "and its exit is sealed")


func test_bosses_tab_plans_rooms_and_edits_bosses() -> void:
	await _start()
	var dummy := await _make_dummy_a_boss(EnemyDef.BossKind.MINI)
	check(dummy.is_boss() and dummy.behavior is BossBehavior, "an enemy made a boss gets boss parts")
	var pickers := user.shown("OptionButton").filter(func(node: Node) -> bool: return String(node.name).begins_with("Room"))
	check(not pickers.is_empty(), "a boss picker per room of the run")
	if pickers.is_empty():
		return
	var first_room := pickers[0] as OptionButton
	first_room.select(first_room.item_count - 1)
	first_room.item_selected.emit(first_room.item_count - 1)
	eq(_design().plan_entry(1), dummy.id, "the new boss can be planned for room 1")
	await user.press("+ Line attack")
	var attacks: Array = (dummy.behavior as BossBehavior).attacks
	check(attacks.size() == 1 and attacks[0] is LineAttack, "+ Line attack gives it a line attack")
	eq(_controls_outside_window(), "", "the bosses tab fits the window")

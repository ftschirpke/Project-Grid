extends SceneTree
## Headless smoke test of the view: starts the real main scene, opens the
## sandbox layer, edits through the same handlers the buttons call, closes it
## and checks that the room restarted with the edits and that they were saved.
## It cannot see pixels; it catches script errors and broken wiring. Run with:
##   godot --headless --path . --script res://tests/run_view_smoke.gd
## Uses its own files in local/ and removes them, so a real sandbox design is
## left alone.

const DESIGN := "res://local/_smoke_design.tres"
const SETTINGS := "res://local/_smoke_settings.cfg"
const UNUSABLE := "res://local/_smoke_design.unusable.tres"
const SHIPPED_CONFIG := "res://data/game.tres"
const TAB_CLASSES := 1
const TAB_MOVES := 2
const TAB_WEAPONS := 3
const TAB_ABILITIES := 4
const TAB_BOSSES := 5
const TAB_NUMBERS := 6

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL  %s" % what)


func _key(keycode: Key, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.ctrl_pressed = ctrl
	event.pressed = true
	root.push_input(event)


## A real left click at `at` (viewport coordinates), routed like a mouse click.
func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event, true)


## Clicks the first visible button under `parent` with this text.
func _click_button(parent: Node, text: String) -> void:
	await process_frame
	for button: BaseButton in parent.find_children("*", "BaseButton", true, false):
		if button.get("text") == text and button.is_visible_in_tree():
			_click(button.get_global_rect().get_center())
			break
	await process_frame
	await process_frame


## Controls of the layer that reach outside the window, as readable text.
func _outside(layer: Control) -> String:
	var window := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(0.5)
	var out: PackedStringArray = []
	for control: Control in layer.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or control.get_parent() is ScrollContainer:
			continue
		var inside_scroll := false
		var up := control.get_parent()
		while up != null and up != layer:
			if up is ScrollContainer or up is ItemList:
				inside_scroll = true
			up = up.get_parent()
		if not inside_scroll and not window.encloses(control.get_global_rect()):
			out.append("%s %s" % [control.get_class(), control.get_global_rect()])
	return ", ".join(out)


func _start(config: GameConfig = null) -> Control:
	var main: Control = (load("res://src/view/main.tscn") as PackedScene).instantiate()
	main.design_path = DESIGN
	main.settings_path = SETTINGS
	if config != null:
		main.config = config
	root.add_child(main)
	return main


func _fixed_room_config() -> GameConfig:
	var config: GameConfig = load(SHIPPED_CONFIG).duplicate()
	config.room_source = null
	return config


func _can_step(state: GameState) -> bool:
	for offset: Vector2i in state.move_offsets():
		if offset != Vector2i.ZERO and state.can_player_move(offset):
			return true
	return false


func _floor_cell(design: Design) -> Vector2i:
	for y in design.height():
		for x in design.width():
			if design.cell(Vector2i(x, y)) == design.floor_symbol:
				return Vector2i(x, y)
	return GameState.NO_TILE


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _cleanup() -> void:
	for path: String in [DESIGN, SETTINGS, UNUSABLE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _run() -> void:
	_cleanup()
	root.size = Vector2i(1280, 720)
	var main := _start(_fixed_room_config())
	await process_frame
	await process_frame
	check(main.get_global_rect().size == Vector2(1280, 720), "the test window is 1280x720")
	var layer: SandboxLayer = main._sandbox
	check(not layer.visible, "layer starts closed")
	check(main.game.state.width == 16 and not main._design_edited, "plays the defaults")

	# D moves, Ctrl+D opens the layer, and the game ignores keys under it.
	var start: Vector2i = main.game.state.player.pos
	var indicator: MoveIndicator = main._move_indicator
	check(indicator.arrow_rects().size() == main.game.moves_per_turn() and indicator.used_count() == 0, "an arrow per move of the turn, none used yet")
	var arrow_row: Rect2 = indicator.arrow_rects()[0].merge(indicator.arrow_rects()[-1])
	var board_top: float = main._board.board_rect().position.y + main._board.global_position.y - indicator.global_position.y
	check(arrow_row.end.y <= board_top, "the arrows sit above the board")
	check(board_top - arrow_row.end.y <= 30.0, "close to it, not up at the window's top (gap %d)" % int(board_top - arrow_row.end.y))
	check(arrow_row.position.x >= 0.0 and arrow_row.end.x <= indicator.size.x, "and fit their row")
	check(indicator.boss_bar_rect() == Rect2() and indicator.size.y == MoveIndicator.HEIGHT, "no boss seen yet: no health bar, one row of arrows")
	_key(KEY_D)
	await process_frame
	check(main.game.state.player.pos == start + Vector2i(1, 0), "D still moves right")
	check(indicator.used_count() == 1, "the first move greys out one arrow")
	indicator.enemy_phase_shown = true
	check(indicator.used_count() == main.game.moves_per_turn(), "all arrows are grey while the enemy phase is shown")
	indicator.enemy_phase_shown = false
	_key(KEY_D, true)
	await process_frame
	check(layer.visible, "Ctrl+D opens the layer")
	check(main.game.state.player.pos == start + Vector2i(1, 0), "Ctrl+D is not a move")
	_key(KEY_W)
	await process_frame
	check(main.game.state.player.pos == start + Vector2i(1, 0), "no moves while the layer is open")

	# Closing without edits keeps the running room and saves nothing.
	var same_game: Game = main.game
	_key(KEY_D, true)
	await process_frame
	check(not layer.visible and main.game == same_game, "closing without edits keeps the room")
	check(not FileAccess.file_exists(DESIGN), "and writes no file")

	# Map: paint, place, resize.
	_key(KEY_D, true)
	await process_frame
	var design: Design = main._design
	await process_frame
	var canvas_size: Vector2 = layer._map._canvas.size
	check(canvas_size.x > 400 and canvas_size.y > 400, "the map canvas has room (%s)" % canvas_size)
	check(_outside(layer) == "", "map tab fits the window: %s" % _outside(layer))
	check(layer._map._generated.disabled and layer._map._generate.disabled, "no room source, no generated rooms on offer")
	layer._map._canvas.brush = "#"
	layer._map._canvas._paint(Vector2i(0, 0), "#")
	layer._map._canvas._paint(Vector2i(1, 0), "c")
	layer._map._width.value = 10
	layer._map._height.value = 12
	check(design.cell(Vector2i(0, 0)) == "#" and design.cell(Vector2i(1, 0)) == "c", "canvas paints")
	check(design.width() == 10 and design.height() == 12, "size boxes resize")

	# Abilities: new, pattern, effect, own area, switches, duplicate, delete.
	var editor: AbilityEditor = layer._abilities
	var before := design.abilities.size()
	editor._new_ability()
	var made: AbilityDef = editor._selected
	check(design.abilities.size() == before + 1 and design.player_has_ability(made), "new ability, in the carried weapon")
	made.sequence.append(Vector2i(0, 1))
	made.sequence.append(Vector2i(-1, 0))
	editor._pattern_changed()
	made.mirrorable = true
	made.effects.append(StunEffect.new())
	editor._rebuild_detail()
	editor._set_own_area(made, made.effects[1], true)
	check(made.effects[1].area == made.area and editor._area_target == made.effects[1], "own area starts as a copy")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(AreaGrid.RADIUS + 1.5, AreaGrid.RADIUS + 0.5) * AreaGrid.CELL
	editor._grid._gui_input(click)
	check(made.effects[1].area.has(Vector2i(1, 0)) and not made.area.has(Vector2i(1, 0)), "grid edits the selected area only")
	editor._duplicate_ability()
	check(editor._selected != made and editor._selected.sequence == made.sequence, "duplicate")
	check(editor._selected.id != made.id, "with its own id")
	editor._delete_ability()
	check(design.abilities.size() == before + 1, "delete")
	await process_frame

	# Real mouse clicks: a list entry, then the New button.
	var tabs := layer.find_children("*", "TabContainer", true, false)[0] as TabContainer
	tabs.current_tab = TAB_ABILITIES
	await process_frame
	await process_frame
	var list: ItemList = editor._list
	_click(list.get_global_rect().position + list.get_item_rect(1).get_center())
	await process_frame
	check(editor._selected == design.abilities[1], "clicking a list entry selects it")
	check(list.is_selected(1), "and the list shows it")
	for button: Button in editor.find_children("*", "Button", true, false):
		if button.text == "New":
			_click(button.get_global_rect().get_center())
	await process_frame
	check(design.abilities.size() == before + 2, "clicking New adds an ability")
	# These buttons rebuild the panel they sit in from their own click.
	var fresh: AbilityDef = editor._selected
	await _click_button(editor, "+ Stun")
	check(fresh.effects.size() == 2 and fresh.effects[1] is StunEffect, "clicking + Stun adds the effect")
	await _click_button(editor, "Own area (otherwise the shared area)")
	check(not fresh.effects[0].area.is_empty() and editor._area_target == fresh.effects[0], "clicking Own area gives the effect an area")
	await _click_button(editor, "Remove")
	check(fresh.effects.size() == 1 and fresh.effects[0] is StunEffect, "clicking Remove removes the effect")
	check(editor._grid != null and editor._grid.is_inside_tree(), "and the panel is rebuilt")
	check(_outside(layer) == "", "abilities tab fits the window: %s" % _outside(layer))
	var detail_scroll := editor._detail.get_parent() as ScrollContainer
	check(editor._detail.size.x <= detail_scroll.size.x, "ability detail needs no sideways scrolling")
	print("ability detail: %s in a view of %s" % [editor._detail.size, detail_scroll.size])
	# The pattern picker adds the move of the clicked tile: here a knight jump.
	var picker: OffsetGrid = editor._picker
	_click(picker.get_global_rect().position + picker.cell_center(Vector2i(1, 2)))
	await process_frame
	check(editor._selected.sequence == ([Vector2i(1, 2)] as Array[Vector2i]), "the pattern picker adds a knight jump")
	check(editor._pattern_text.text.contains("no moves to walk"), "and warns that the player cannot make it")
	editor._selected.sequence.clear()

	# Moves tab: make a new move with real clicks.
	tabs.current_tab = TAB_MOVES
	await process_frame
	await process_frame
	var move_editor: MoveEditor = layer._moves
	check(_outside(layer) == "", "moves tab fits the window: %s" % _outside(layer))
	var knight := design.move_by_id(&"knight")
	_click(move_editor._list.get_global_rect().position + move_editor._list.get_item_rect(design.moves.find(knight)).get_center())
	await process_frame
	check(move_editor._selected == knight, "clicking a move selects it")
	await _click_button(move_editor, "New")
	var dash: MoveDef = move_editor._selected
	check(design.moves.size() == 5 and not design.has_move(dash), "clicking New adds a move no class has")
	_click(move_editor._grid.get_global_rect().position + move_editor._grid.cell_center(Vector2i(0, 0)))
	await process_frame
	check(dash.offsets == ([Vector2i.ZERO] as Array[Vector2i]), "clicking the centre makes it standing still")

	# Classes tab: a new class with the knight jump, given to the player with real clicks.
	tabs.current_tab = TAB_CLASSES
	await process_frame
	await process_frame
	var class_editor: ClassEditor = layer._classes
	check(_outside(layer) == "", "classes tab fits the window: %s" % _outside(layer))
	var mage := design.class_by_id(&"mage")
	_click(class_editor._list.get_global_rect().position + class_editor._list.get_item_rect(design.classes.find(mage)).get_center())
	await process_frame
	check(class_editor._selected == mage, "clicking a class selects it")
	await _click_button(class_editor, "New")
	var made_class: ClassDef = class_editor._selected
	check(design.classes.size() == 4 and not design.has_class(made_class), "clicking New adds a class the player does not have")
	await _click_button(class_editor, "Player has it")
	check(design.has_class(made_class), "clicking Player has it gives the class")
	await _click_button(class_editor, knight.display_name)
	check(made_class.moves.has(knight) and design.has_move(knight), "clicking a move gives it to the class and the player")
	check(class_editor._preview.hinted.has(Vector2i(1, 2)), "and the preview shows where it leads")
	design.set_class_move(made_class, design.move_by_id(&"diagonal"), true)
	design.set_class_move(made_class, dash, true)
	class_editor._select(mage)
	await process_frame
	var mage_owned: CheckBox = null
	for box: CheckBox in class_editor.find_children("*", "CheckBox", true, false):
		if box.text == "Player has it":
			mage_owned = box
	check(mage_owned != null and mage_owned.disabled, "a third class cannot be taken")
	tabs.current_tab = TAB_MOVES
	await process_frame
	check(move_editor._list.get_item_text(design.moves.find(knight)).begins_with("[x]"), "the moves tab marks the class's move")

	# Weapons tab: a new weapon holding the new ability, carried next to the spear.
	design.player.max_weapons = 2
	tabs.current_tab = TAB_WEAPONS
	await process_frame
	await process_frame
	var weapon_editor: WeaponEditor = layer._weapons
	check(_outside(layer) == "", "weapons tab fits the window: %s" % _outside(layer))
	var staff := design.weapon_by_id(&"staff")
	_click(weapon_editor._list.get_global_rect().position + weapon_editor._list.get_item_rect(design.weapons.find(staff)).get_center())
	await process_frame
	check(weapon_editor._selected == staff, "clicking a weapon selects it")
	check(not weapon_editor._warning.visible, "the player's new class can stand still, so the staff is fine")
	design.set_class_move(made_class, dash, false)
	weapon_editor.refresh()
	check(weapon_editor._warning.visible and weapon_editor._warning.text.contains("Arcane Bolt"), "a weapon the player cannot walk is flagged")
	design.set_class_move(made_class, dash, true)
	weapon_editor.refresh()
	check(weapon_editor._chances.text.contains("Common") and weapon_editor._chances.text.contains("Sword"), "the weapons tab lists the roll chances: %s" % weapon_editor._chances.text)
	design.rarity_by_id(&"common").roll_weight = 0.0
	design.rarity_by_id(&"rare").roll_weight = 0.0
	weapon_editor.refresh()
	check(weapon_editor._chances.text == "Legendary 100%: Runeblade", "they follow the weights: %s" % weapon_editor._chances.text)
	await _click_button(weapon_editor, "Roll and carry")
	var rolled: WeaponDef = weapon_editor._selected
	check(rolled.id == &"runeblade" and design.has_weapon(rolled), "clicking Roll and carry carries the rolled weapon")
	check(weapon_editor._rolled.text == "Rolled: Runeblade (Legendary)", "and says what was rolled")
	design.set_weapon(rolled, false)
	await _click_button(weapon_editor, "New")
	var made_weapon: WeaponDef = weapon_editor._selected
	check(design.weapons.size() == 7 and not design.has_weapon(made_weapon), "clicking New adds a weapon the player does not carry")
	await _click_button(weapon_editor, "Player has it")
	check(design.has_weapon(made_weapon) and design.player.weapons.size() == 2, "clicking Player has it carries it too")
	await _click_button(weapon_editor, "Lance")
	check(made_weapon.abilities.size() == 1 and made_weapon.abilities[0].id == &"lance", "clicking an ability gives it to the weapon")

	tabs.current_tab = TAB_NUMBERS
	await process_frame
	await process_frame
	check(_outside(layer) == "", "numbers tab fits the window: %s" % _outside(layer))
	check(layer._tuning._columns.size.x <= layer._tuning.size.x, "numbers need no sideways scrolling")
	print("numbers: %s in a view of %s" % [layer._tuning._columns.size, layer._tuning.size])
	tabs.current_tab = TAB_BOSSES
	await process_frame
	await process_frame
	var bosses: BossEditor = layer._bosses
	check(_outside(layer) == "", "bosses tab fits the window: %s" % _outside(layer))
	var room_pickers := bosses.find_children("Room*", "OptionButton", true, false)
	check(room_pickers.size() == main.config.rules.rooms_per_run, "a boss picker per room of the run")
	var first_room := room_pickers[0] as OptionButton
	first_room.select(0)
	first_room.item_selected.emit(0)
	check(design.planned_boss(1) == null, "picking None takes the boss out of room 1")
	var warden: EnemyDef = design.enemy_by_symbol("B")
	var attacks_before: int = (warden.behavior as BossBehavior).attacks.size()
	for button: Button in bosses.find_children("*", "Button", true, false):
		if button.text == "+ Line attack":
			# The first is the warden's: enemies are listed in file order.
			bosses.ensure_control_visible(button)
			break
	await process_frame
	await _click_button(bosses, "+ Line attack")
	check((warden.behavior as BossBehavior).attacks.size() == attacks_before + 1 and (warden.behavior as BossBehavior).attacks[-1] is LineAttack, "clicking + Line attack gives the boss a line attack")
	var chaser: EnemyDef = design.enemy_by_symbol("c")
	bosses.set_kind(chaser, EnemyDef.BossKind.MINI)
	check(chaser.is_boss() and chaser.behavior is BossBehavior and (chaser.behavior as BossBehavior).base is ChaseBehavior, "a chaser made a boss keeps chasing between attacks")
	bosses.set_kind(chaser, EnemyDef.BossKind.NONE)
	design.set_planned_boss(1, warden)
	bosses.refresh()
	tabs.current_tab = TAB_ABILITIES
	editor._delete_ability()
	editor._select(design.abilities[1])
	var kept: AbilityDef = editor._selected

	# Numbers: the generated fields write into the design.
	design.enemy_by_symbol("c").max_health = 5
	layer._tuning.bind(design)
	var spins := layer._tuning.find_children("*", "SpinBox", true, false)
	check(spins.size() >= 10, "number fields are generated (%d)" % spins.size())
	(spins[0] as SpinBox).value = 8
	check(design.player.max_health == 8, "first field is the player's health")
	layer._invulnerable.button_pressed = true
	check(design.invulnerable, "testing aid switches the design")
	await process_frame

	# Close: the room restarts with the edits and they are saved.
	_key(KEY_D, true)
	await process_frame
	var state: GameState = main.game.state
	check(not layer.visible and main.game != same_game, "closing with edits restarts the room")
	check(indicator.game == main.game and indicator.used_count() == 0, "the arrows follow the restarted room")
	check(state.width == 10 and state.height == 12, "edited size is played")
	check(state.tile_at(Vector2i(0, 0)).id == &"wall", "edited tile is played")
	check(state.player.max_hp == 8, "edited health is played")
	check(state.weapons.size() == 2 and state.weapons[1] == made_weapon, "both weapons are carried in the game")
	check(state.abilities.size() == 4 and state.abilities[2].id == made.id and state.abilities[3].id == &"lance", "the abilities of both weapons are played")
	check(main.game.config.rules.player_invulnerable, "testing aid is on")
	check(FileAccess.file_exists(DESIGN), "the design was saved")

	# The moves given in the sandbox are played, by key and by clicking the board.
	if main._show_enemy_phase:
		main._toggle_enemy_phase() # no waiting for the enemy phase between moves
	check(state.moves.size() == 4, "the player's moves are played (%d)" % state.moves.size())
	var stood_on: Vector2i = state.player.pos
	_key(KEY_SPACE)
	await process_frame
	check(state.history.size() == 1 and state.history[0] == Vector2i.ZERO and state.player.pos == stood_on, "Space stands still")
	var diagonal_keys := {KEY_Q: Vector2i(-1, -1), KEY_E: Vector2i(1, -1), KEY_Z: Vector2i(-1, 1), KEY_C: Vector2i(1, 1)}
	var stepped := false
	for code: Key in diagonal_keys:
		if not stepped and state.can_player_move(diagonal_keys[code]):
			_key(code)
			await process_frame
			check(state.player.pos == stood_on + diagonal_keys[code], "%s steps diagonally" % OS.get_keycode_string(code))
			stepped = true
	check(stepped, "a diagonal step was possible")
	var board: BoardView = main._board
	var jump := {}
	for preview: Dictionary in board.previews:
		var by: Vector2i = preview.offset
		if preview.valid and absi(by.x) + absi(by.y) == 3 and by.x != 0 and by.y != 0:
			jump = preview
	check(not jump.is_empty(), "a knight jump is on offer")
	if not jump.is_empty():
		_click(board.get_global_rect().position + board.tile_center(jump.target))
		await process_frame
		check(state.player.pos == jump.target, "clicking its tile on the board jumps there")
		check(state.history[-1] == jump.offset, "and the jump is in the history")

	# A testing aid alone does not restart the room.
	var edited_game: Game = main.game
	_key(KEY_D, true)
	await process_frame
	check(editor._selected == kept and tabs.current_tab == TAB_ABILITIES, "reopening keeps the selection and the tab")
	layer._fog_off.button_pressed = true
	_key(KEY_D, true)
	await process_frame
	check(main.game == edited_game and not main.game.config.rules.fog_enabled, "fog off applies to the running room")
	check(main.game.state.is_visible(Vector2i(9, 0)), "everything is visible")

	# A number typed into a field but not confirmed with Enter still counts.
	_key(KEY_D, true)
	await process_frame
	(layer.find_children("*", "TabContainer", true, false)[0] as TabContainer).current_tab = TAB_NUMBERS
	await process_frame
	var typed := layer._tuning.find_children("*", "SpinBox", true, false)[0] as SpinBox
	typed.get_line_edit().grab_focus()
	check(typed.get_line_edit().has_focus(), "the field takes focus")
	typed.get_line_edit().text = "6"
	_key(KEY_D, true)
	await process_frame
	check(main._design.player.max_health == 6, "a typed number is applied on Ctrl+D")
	check(main.game != edited_game and main.game.state.player.max_hp == 6, "and played")
	check((Design.load_saved(DESIGN) as Design).player.max_health == 6, "and saved")

	# A new start loads the saved design.
	main.queue_free()
	await process_frame
	main = _start(_fixed_room_config())
	await process_frame
	check(main._design_edited and main.game.state.width == 10, "saved design is loaded on start")
	check(main._design.fog_off and not main.game.config.rules.fog_enabled, "with its testing aids")

	# Reset returns to the defaults and removes the file.
	_key(KEY_D, true)
	await process_frame
	for button: Button in main._sandbox.find_children("*", "Button", true, false):
		if button.text == "Reset to defaults":
			_click(button.get_global_rect().get_center())
	await process_frame
	var dialog: ConfirmationDialog = main._sandbox._confirm_reset
	check(dialog.visible, "the reset button asks first")
	check(FileAccess.file_exists(DESIGN), "and nothing is reset before the answer")
	dialog.get_ok_button().pressed.emit()
	await process_frame
	check(main.game.state.width == 16 and main.game.state.abilities.size() == 2, "reset plays the defaults")
	check(not FileAccess.file_exists(DESIGN) and not main._design_edited, "reset removes the saved design")
	check(main._sandbox._map.design == main._design, "the layer shows the new design")
	main._toggle_enemy_phase()
	check(FileAccess.file_exists(SETTINGS), "settings are written inside the project")

	main.queue_free()
	await process_frame

	# A saved design that cannot be loaded is set aside, not overwritten, and
	# a key added in the settings file works next to the default keys.
	print("(the next loading errors are expected: the test loads a broken file)")
	_write(DESIGN, "this is not a design")
	_write(SETTINGS, "[display]\nshow_enemy_phase=false\n\n[move_keys]\nK=Vector2i(1, 0)\nSpace=false\n")
	main = _start(_fixed_room_config())
	await process_frame
	check(not main._design_edited and main.game.state.width == 16, "a broken design falls back to the defaults")
	check(not FileAccess.file_exists(DESIGN) and FileAccess.get_file_as_string(UNUSABLE) == "this is not a design", "and is kept under another name")
	var at: Vector2i = main.game.state.player.pos
	check(main.game.state.can_player_move(Vector2i(1, 0)) and main.game.state.can_player_move(Vector2i(-1, 0)), "room to step right and back")
	_key(KEY_K)
	await process_frame
	check(main.game.state.player.pos == at + Vector2i(1, 0), "a key added in the settings file moves")
	_key(KEY_LEFT)
	await process_frame
	check(main.game.state.player.pos == at, "and the default keys still work")
	check(not main._move_keys.has(KEY_SPACE), "a key set to false is freed")

	# Items: F uses the active item, number keys the consumables, and a click
	# on its slot in the hotbar uses it too.
	var room: GameState = main.game.state
	var amulet: ItemDef = load("res://data/items/shockwave_amulet.tres")
	var potion: ItemDef = load("res://data/items/healing_potion.tres")
	room.gain_item(amulet)
	room.gain_item(potion)
	room.gain_item(potion)
	room.player.hp = 1
	main._refresh()
	await process_frame
	_key(KEY_F)
	await process_frame
	check(room.cooldown_left(amulet) > 0, "F uses the active item")
	_key(KEY_1)
	await process_frame
	check(room.player.hp == 3 and main.game.run.items_of(ItemDef.Kind.CONSUMABLE).size() == 1, "1 uses the first consumable")
	room.player.hp = 1
	main._refresh()
	await process_frame
	var hotbar: HotBar = main._hotbar
	var potion_rect := hotbar.slot_rect(potion)
	check(potion_rect.size != Vector2.ZERO, "the consumable has a slot in the hotbar")
	var card: Variant = hotbar._make_custom_tooltip(hotbar._get_tooltip(potion_rect.get_center()))
	check(card is Control and card.get_child(0) is ItemCard and card.get_child(0).title == potion.display_name, "hovering the slot shows the item's card")
	if card is Node:
		card.free()
	_click(hotbar.get_global_transform() * potion_rect.get_center())
	await process_frame
	check(room.player.hp == 3 and main.game.run.items_of(ItemDef.Kind.CONSUMABLE).is_empty(), "clicking it uses it")

	# A choice shows one card per option, all the same size; a click picks.
	var charm: ItemDef = load("res://data/items/heart_charm.tres")
	var gain := GainItemOption.new()
	gain.item = charm
	var heal := HealOption.new()
	room.player.hp = 1
	room.offer_choice(Choice.new("Pick", [heal, gain] as Array[ChoiceOption]))
	main._refresh()
	await process_frame
	await process_frame
	var cards: Array = main._choice_cards.get_children()
	check(cards.size() == 2, "a card per option")
	check(cards.size() == 2 and cards[0].size == cards[1].size and cards[0].size == ItemCard.SIZE, "cards keep one size")
	if cards.size() == 2:
		_click(cards[1].get_global_rect().get_center())
		await process_frame
	check(main.game.run.items.has(charm) and room.current_choice() == null, "clicking a card picks it")

	main.queue_free()
	await process_frame
	await _check_generated_rooms()
	await _check_keep_exploring()
	await _check_boss_bar()
	_cleanup()
	print("\n%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## X after a room is cleared stays in it; Enter still moves on.
## A main boss's health bar sits in the row above the board, beside the
## move arrows, not over the board.
func _check_boss_bar() -> void:
	_cleanup()
	var config := _fixed_room_config()
	config.room_file = "res://data/rooms/chamber_eye.txt"
	var main := _start(config)
	await process_frame
	await process_frame
	var indicator: MoveIndicator = main._move_indicator
	var bar := indicator.boss_bar_rect()
	var arrows := indicator.arrow_rects()
	check(bar.size.x > 100.0, "the eye's health bar shows at once")
	var top_of_board: float = main._board.board_rect().position.y + main._board.global_position.y - indicator.global_position.y
	check(arrows[0].end.y < bar.position.y and bar.end.y <= top_of_board, "above the board, under the arrows")
	check(top_of_board - bar.end.y <= 20.0, "close to the board (gap %d)" % int(top_of_board - bar.end.y))
	var board: Rect2 = main._board.board_rect()
	var board_middle: float = board.get_center().x + main._board.global_position.x - indicator.global_position.x
	check(absf(bar.get_center().x - board_middle) < 1.0, "centred over the board")
	check(absf((arrows[0].position.x + arrows[-1].end.x) * 0.5 - indicator.size.x * 0.5) < 1.0, "the arrows stay centred")
	main.queue_free()
	await process_frame


func _check_keep_exploring() -> void:
	_cleanup()
	var main := _start(_fixed_room_config())
	await process_frame
	await process_frame
	var room: GameState = main.game.state
	room.enemies.clear()
	for key: Key in [KEY_D, KEY_S, KEY_A, KEY_W]:
		_key(key)
		await process_frame
		if room.status != GameState.Status.PLAYING:
			break
	check(room.status == GameState.Status.WON and room.end_reason == "All enemies defeated", "an empty room is cleared")
	while room.current_choice() != null:
		_key(KEY_1)
		await process_frame
	check(main.game.can_keep_exploring(), "then exploring is offered")
	_key(KEY_X)
	await process_frame
	check(room.exploring and room.status == GameState.Status.PLAYING and main.game.state == room, "X stays in the cleared room")
	var number: int = main.game.run.room_number
	_key(KEY_ENTER)
	await process_frame
	check(main.game.run.room_number == number + 1 and not main.game.state.exploring, "Enter moves on to the next room")
	main.queue_free()
	await process_frame


func _check_generated_rooms() -> void:
	_cleanup()
	var main := _start()
	await process_frame
	await process_frame
	check(main.config.room_source != null, "the shipped configuration has a room source")
	check(main._design.generated_rooms and main._plays_generated_rooms(), "the defaults play generated rooms")
	check(main.game.state.status == GameState.Status.PLAYING, "a generated room is being played")
	check(_can_step(main.game.state), "with a move to make")
	check(main._side.room_kind == "generated", "and the status column says so")

	_key(KEY_D, true)
	await process_frame
	await process_frame
	var layer: SandboxLayer = main._sandbox
	var map_editor: MapEditor = layer._map
	check(map_editor._generated.button_pressed and not map_editor._generated.disabled and not map_editor._generate.disabled, "the map tab offers generated rooms")
	check(_outside(layer) == "", "map tab with a room source fits the window: %s" % _outside(layer))
	var drawn: Design = main._design
	var wall_at := _floor_cell(drawn)
	map_editor._canvas._paint(wall_at, "#")
	check(not drawn.generated_rooms and not map_editor._generated.button_pressed, "painting a tile turns generated rooms off")
	_key(KEY_D, true)
	await process_frame
	var painted: GameState = main.game.state
	check(not main._plays_generated_rooms() and painted.status == GameState.Status.PLAYING, "the painted room is played")
	check(painted.width == drawn.width() and painted.height == drawn.height() and painted.player.pos == drawn.player_pos(), "as drawn")
	check(painted.tile_at(wall_at).id == &"wall", "with the painted tile")
	check(not (Design.load_saved(DESIGN) as Design).generated_rooms, "and the switch is saved")

	_key(KEY_D, true)
	await process_frame
	await _click_button(map_editor, "Play generated rooms")
	check(drawn.generated_rooms, "the checkbox turns generated rooms back on")
	var before_generating := drawn.room_text()
	await _click_button(map_editor, "Generate")
	check(drawn.room_text() != before_generating and drawn.is_usable(), "Generate fills the canvas with a new room")
	check(not drawn.generated_rooms and not map_editor._generated.button_pressed, "to be played as a fixed room")
	check(int(map_editor._width.value) == drawn.width() and int(map_editor._height.value) == drawn.height(), "and the size boxes follow")
	_key(KEY_D, true)
	await process_frame
	var from_canvas: GameState = main.game.state
	check(from_canvas.status == GameState.Status.PLAYING and from_canvas.player.pos == drawn.player_pos(), "the room from Generate is played")
	check(_can_step(from_canvas), "with a move to make")

	_key(KEY_D, true)
	await process_frame
	await _click_button(layer, "Reset to defaults")
	var dialog: ConfirmationDialog = layer._confirm_reset
	check(dialog.visible, "reset asks first")
	dialog.get_ok_button().pressed.emit()
	await process_frame
	check(main._design != drawn and main._design.generated_rooms and main._plays_generated_rooms(), "reset brings generated rooms back")
	check(map_editor._generated.button_pressed, "and the map tab shows it")
	check(main.game.state.status == GameState.Status.PLAYING and not FileAccess.file_exists(DESIGN), "on a generated room, with the saved design removed")

	main.queue_free()
	await process_frame

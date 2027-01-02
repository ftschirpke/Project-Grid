extends RefCounted
## Uses the running game as a person does: presses keys and clicks what is
## visible, found by its text. Knows no editor and no private field.

signal missed(what: String)

const MARK_OWNED := "[x]"
const MARK_END := "]"
const CLICK_INSET := 10.0
const FRAMES_PER_ACTION := 2

var tree: SceneTree
var main: Control


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


func wait(frames := FRAMES_PER_ACTION) -> void:
	for i in frames:
		await tree.process_frame


# --- Keyboard and mouse ------------------------------------------------------

func key(code: Key, ctrl := false) -> void:
	send_key(code, code, ctrl)
	await wait()


func keys(codes: Array) -> void:
	for code: Key in codes:
		await key(code)


func send_key(code: Key, physical: Key, ctrl := false, pressed := true, echo := false, unicode := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = physical
	event.ctrl_pressed = ctrl
	event.pressed = pressed
	event.echo = echo
	event.unicode = unicode
	tree.root.push_input(event)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_mouse_button(at, button, true)
	_mouse_button(at, button, false)
	await wait()


func drag(points: Array, button := MOUSE_BUTTON_LEFT) -> void:
	_mouse_button(points[0], button, true)
	for at: Vector2 in points:
		_mouse_motion(at, MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT)
	_mouse_button(points[-1], button, false)
	await wait()


func hover(at: Vector2) -> void:
	_mouse_motion(at, 0)
	await wait()


func _mouse_motion(at: Vector2, held_buttons: int) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.button_mask = held_buttons
	tree.root.push_input(motion, true)


func _mouse_button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = at
	event.global_position = at
	tree.root.push_input(event, true)


# --- What is on the screen ---------------------------------------------------

func sandbox() -> Control:
	return main.find_children("*", "SandboxLayer", true, false)[0]


func screen() -> Control:
	return sandbox() if sandbox().visible else main


func shown(type: String) -> Array[Node]:
	return screen().find_children("*", type, true, false).filter(func(node: Node) -> bool: return node.is_visible_in_tree())


func first(type: String) -> Control:
	var found := shown(type)
	if found.is_empty():
		missed.emit("a visible %s" % type)
		return null
	return found[0]


## The first visible button or checkbox with this text, or else one whose
## text starts with it.
func button(text: String) -> BaseButton:
	var buttons := shown("BaseButton")
	for exact: BaseButton in buttons:
		if exact.get("text") == text:
			return exact
	for longer: BaseButton in buttons:
		if str(longer.get("text")).begins_with(text):
			return longer
	return null


func is_on(text: String) -> bool:
	return button(text) != null and button(text).button_pressed


func is_enabled(text: String) -> bool:
	return button(text) != null and not button(text).disabled


func says(text: String) -> bool:
	return shown("Label").any(func(label: Label) -> bool: return label.text.contains(text))


func text_after(heading: String) -> String:
	var label := _after([heading], "Label") as Label
	return label.text if label != null else ""


## The first control of `type` after all `headings`, each below the one before.
func _after(headings: Array, type: String) -> Control:
	var passed := 0
	for control: Control in shown("Control"):
		if passed == headings.size() and control.is_class(type):
			return control
		if passed < headings.size() and control is Label and control.text == headings[passed]:
			passed += 1
	missed.emit("a %s after %s" % [type, headings])
	return null


# --- Buttons, tabs, fields ---------------------------------------------------

func press(text: String) -> void:
	var found := button(text)
	if found == null:
		missed.emit("a button '%s'" % text)
		return
	await click_control(found)


func click_control(control: Control) -> void:
	await _scroll_to(control)
	var box := control.get_global_rect()
	await click(box.position + Vector2(minf(CLICK_INSET, box.size.x * 0.5), box.size.y * 0.5))


func _scroll_to(control: Control) -> void:
	var up := control.get_parent()
	while up != null:
		if up is ScrollContainer:
			up.ensure_control_visible(control)
		up = up.get_parent()
	await wait(1)


func open_tab(title: String) -> void:
	var bar := (first("TabContainer") as TabContainer).get_tab_bar()
	for i in bar.tab_count:
		if bar.get_tab_title(i) == title:
			await click(bar.get_global_rect().position + bar.get_tab_rect(i).get_center())
			return
	missed.emit("a tab '%s'" % title)


func open_tab_title() -> String:
	var tabs := first("TabContainer") as TabContainer
	return tabs.get_tab_title(tabs.current_tab)


func type_into(field: LineEdit, text: String) -> void:
	await click_control(field)
	send_key(KEY_A, KEY_A, true)
	for letter in text:
		send_key(KEY_NONE, KEY_NONE, false, true, false, letter.unicode_at(0))
	await wait()


func rename(text: String) -> void:
	await type_into(first("LineEdit") as LineEdit, text)


func name_shown() -> String:
	return (first("LineEdit") as LineEdit).text


func number(headings: Array) -> SpinBox:
	return _after(headings, "SpinBox") as SpinBox


func type_number(headings: Array, value: String) -> void:
	await type_into(number(headings).get_line_edit(), value)


func set_number(headings: Array, value: String) -> void:
	await type_number(headings, value)
	await key(KEY_ENTER)


func switch_after(headings: Array) -> void:
	await click_control(_after(headings, "CheckBox"))


func choose_entry(picker: OptionButton, index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)
	await wait()


# --- Lists -------------------------------------------------------------------

func entries() -> Array:
	var list := first("ItemList") as ItemList
	return range(list.item_count).map(func(i: int) -> String: return _entry_name(list, i))


func _entry_name(list: ItemList, index: int) -> String:
	return list.get_item_text(index).get_slice(MARK_END, 1).strip_edges()


func select(entry: String) -> void:
	var list := first("ItemList") as ItemList
	var index := entries().find(entry)
	if index < 0:
		missed.emit("a list entry '%s'" % entry)
		return
	await click(list.get_global_rect().position + list.get_item_rect(index).get_center())


func selected() -> String:
	var list := first("ItemList") as ItemList
	return _entry_name(list, list.get_selected_items()[0]) if list.is_anything_selected() else ""


func owned_entries() -> Array:
	var list := first("ItemList") as ItemList
	return entries().filter(func(entry: String) -> bool: return list.get_item_text(entries().find(entry)).begins_with(MARK_OWNED))


# --- Grids -------------------------------------------------------------------

func click_offset(offset: Vector2i) -> void:
	var grid := first("OffsetGrid") as OffsetGrid
	await _scroll_to(grid)
	await click(grid.get_global_transform() * grid.cell_center(offset))


func click_area(offset: Vector2i) -> void:
	var grid := first("AreaGrid") as AreaGrid
	await _scroll_to(grid)
	var cell := Vector2(offset.x + AreaGrid.RADIUS, -offset.y + AreaGrid.RADIUS) + Vector2(0.5, 0.5)
	await click(grid.get_global_transform() * (cell * AreaGrid.CELL))


func map_point(cell: Vector2i, room_size: Vector2i) -> Vector2:
	var canvas := first("MapCanvas")
	var tile := floorf(minf(canvas.size.x / room_size.x, canvas.size.y / room_size.y))
	return canvas.get_global_rect().get_center() + (Vector2(cell) + Vector2(0.5, 0.5) - Vector2(room_size) * 0.5) * tile


func click_board(tile: Vector2i, mouse_button := MOUSE_BUTTON_LEFT) -> void:
	var board := first("BoardView") as BoardView
	await click(board.get_global_transform() * board.tile_center(tile), mouse_button)

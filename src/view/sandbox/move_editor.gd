class_name MoveEditor
extends HBoxContainer
## Sandbox tab for the player's moves: the list of every move type in the
## design on the left, the selected one on the right (the tiles it reaches,
## whether it jumps, whether the player has it).

signal changed

var design: Design
var _selected: MoveDef
var _list: ItemList
var _detail: VBoxContainer
var _grid: OffsetGrid
var _warning: Label


func _init() -> void:
	add_theme_constant_override("separation", 24)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 250
	add_child(side)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(index: int) -> void: _select(design.moves[index]))
	side.add_child(_list)
	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	buttons.add_child(_button("New", _new_move))
	buttons.add_child(_button("Duplicate", _duplicate_move))
	buttons.add_child(_button("Delete", _delete_move))
	side.add_child(_note("[x] marks the moves the player has."))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 10)
	scroll.add_child(_detail)


func bind(new_design: Design) -> void:
	design = new_design
	_select(design.moves[0] if not design.moves.is_empty() else null)


# --- List --------------------------------------------------------------------

func _select(move: MoveDef) -> void:
	_selected = move
	_refresh_list()
	_rebuild_detail()


func _refresh_list() -> void:
	_list.clear()
	for move in design.moves:
		var mark := "[x]" if design.has_move(move) else "[  ]"
		_list.add_item("%s  %s" % [mark, move.display_name])
	var selected := design.moves.find(_selected)
	if selected >= 0:
		_list.select(selected)


func _new_move() -> void:
	var move := MoveDef.new()
	move.id = design.free_move_id()
	move.display_name = "New Move"
	design.add_move(move)
	_select(move)
	changed.emit()


func _duplicate_move() -> void:
	if _selected == null:
		return
	var copy := Design.deep_copy(_selected) as MoveDef
	copy.id = design.free_move_id(String(_selected.id))
	copy.display_name = "%s Copy" % _selected.display_name
	design.add_move(copy, design.has_move(_selected))
	_select(copy)
	changed.emit()


func _delete_move() -> void:
	if _selected == null:
		return
	var index := design.moves.find(_selected)
	design.remove_move(_selected)
	var next := mini(index, design.moves.size() - 1)
	_select(design.moves[next] if next >= 0 else null)
	changed.emit()


# --- Detail ------------------------------------------------------------------

func _rebuild_detail() -> void:
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	_grid = null
	_warning = _note("")
	_warning.modulate = Color(1.0, 0.6, 0.4)
	if _selected == null:
		_detail.add_child(_note("No move selected. Create one with New."))
		_detail.add_child(_warning)
		_update_warning()
		return
	var move := _selected

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_detail.add_child(row)
	var name_edit := LineEdit.new()
	name_edit.text = move.display_name
	name_edit.custom_minimum_size.x = 220
	name_edit.text_changed.connect(func(text: String) -> void:
		move.display_name = text
		_refresh_list()
		changed.emit())
	row.add_child(name_edit)
	row.add_child(_check("Player has it", design.has_move(move), func(on: bool) -> void:
		design.set_move(move, on)
		_refresh_list()
		_update_warning()))
	_detail.add_child(_check("Jumps over walls and enemies (otherwise the tiles in between must be free)", move.jumps, func(on: bool) -> void:
		move.jumps = on))
	_detail.add_child(_warning)

	_detail.add_child(HSeparator.new())
	_detail.add_child(_heading("Tiles the move reaches"))
	_grid = OffsetGrid.new(3, 40.0)
	_grid.offsets = move.offsets
	_grid.player_color = design.player.color
	_grid.edited.connect(func() -> void:
		_update_warning()
		changed.emit())
	_detail.add_child(_grid)
	_detail.add_child(_note("Click tiles to add or remove them. The square is the player; clicking it makes standing still part of the move. Every move takes one of the turn's moves.\n\nIn the game: arrows or WASD step, Space stands still, Q E Z C step diagonally, and any move can be made by clicking its tile on the board."))
	_update_warning()


func _update_warning() -> void:
	if design.player.moves.is_empty():
		_warning.text = "The player has no move at all and cannot move."
	elif _selected != null and _selected.offsets.is_empty():
		_warning.text = "This move reaches no tile yet."
	else:
		_warning.text = ""
	_warning.visible = _warning.text != ""


# --- Small builders ----------------------------------------------------------

func _button(text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	return button


## Checkbox that reports a change after running `toggled`.
func _check(text: String, on: bool, toggled: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = on
	box.focus_mode = Control.FOCUS_NONE
	box.toggled.connect(func(value: bool) -> void:
		toggled.call(value)
		changed.emit())
	return box


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	return label


func _note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.modulate = Color(1, 1, 1, 0.6)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 240
	return label

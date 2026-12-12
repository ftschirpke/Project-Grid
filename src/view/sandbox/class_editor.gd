class_name ClassEditor
extends HBoxContainer

signal changed

const LIST_WIDTH := 250
const NAME_WIDTH := 220
const PREVIEW_RADIUS := 3
const PREVIEW_CELL := 30.0
const WARNING_TINT := Color(1.0, 0.6, 0.4)

var design: Design
var _selected: ClassDef
var _list: ItemList
var _detail: VBoxContainer
var _preview: OffsetGrid
var _warning: Label


func _init() -> void:
	add_theme_constant_override("separation", 24)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = LIST_WIDTH
	add_child(side)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(index: int) -> void: _select(design.classes[index]))
	side.add_child(_list)
	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	buttons.add_child(Ui.button("New", _new_class))
	buttons.add_child(Ui.button("Duplicate", _duplicate_class))
	buttons.add_child(Ui.button("Delete", _delete_class))
	side.add_child(Ui.note("[x] marks the player's classes. The player can make every move of every class they have."))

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
	_select(design.classes[0] if not design.classes.is_empty() else null)


func refresh() -> void:
	if design != null:
		_refresh_list()
		_rebuild_detail()


func _select(player_class: ClassDef) -> void:
	_selected = player_class
	refresh()


func _refresh_list() -> void:
	_list.clear()
	for listed in design.classes:
		var mark := "[x]" if design.has_class(listed) else "[  ]"
		_list.add_item("%s  %s" % [mark, listed.display_name])
	var selected := design.classes.find(_selected)
	if selected >= 0:
		_list.select(selected)


func _new_class() -> void:
	var made := ClassDef.new()
	made.id = design.free_class_id()
	made.display_name = "New Class"
	design.add_class(made)
	_select(made)
	changed.emit()


func _duplicate_class() -> void:
	if _selected == null:
		return
	var copy := ClassDef.new()
	copy.id = design.free_class_id(String(_selected.id))
	copy.display_name = "%s Copy" % _selected.display_name
	copy.moves = _selected.moves.duplicate()
	design.add_class(copy)
	_select(copy)
	changed.emit()


func _delete_class() -> void:
	if _selected == null:
		return
	var index := design.classes.find(_selected)
	design.remove_class(_selected)
	var next := mini(index, design.classes.size() - 1)
	_select(design.classes[next] if next >= 0 else null)
	changed.emit()


func _rebuild_detail() -> void:
	Ui.clear(_detail)
	_preview = null
	_warning = Ui.note("")
	_warning.modulate = WARNING_TINT
	if _selected == null:
		_detail.add_child(Ui.note("No class selected. Create one with New."))
		_detail.add_child(_warning)
		_update_warning()
		return
	var shown := _selected

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_detail.add_child(row)
	var name_edit := LineEdit.new()
	name_edit.text = shown.display_name
	name_edit.custom_minimum_size.x = NAME_WIDTH
	name_edit.text_changed.connect(func(text: String) -> void:
		shown.display_name = text
		_refresh_list()
		changed.emit())
	row.add_child(name_edit)
	var owned := _check("Player has it", design.has_class(shown), func(on: bool) -> void:
		design.set_class(shown, on)
		_refresh_list()
		_update_warning())
	owned.disabled = not design.has_class(shown) and not design.can_take_class()
	row.add_child(owned)
	_detail.add_child(_warning)

	_detail.add_child(HSeparator.new())
	_detail.add_child(Ui.heading("Moves"))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 30)
	_detail.add_child(columns)
	var checks := VBoxContainer.new()
	columns.add_child(checks)
	for move in design.moves:
		checks.add_child(_check(move.display_name, shown.moves.has(move), func(on: bool) -> void:
			design.set_class_move(shown, move, on)
			_update_preview()
			_update_warning()))
	if design.moves.is_empty():
		checks.add_child(Ui.note("No moves exist yet. Create one in the Moves tab."))
	_preview = OffsetGrid.new(PREVIEW_RADIUS, PREVIEW_CELL)
	_preview.picking = true
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.player_color = design.player.color
	columns.add_child(_preview)
	_detail.add_child(Ui.note("The tinted tiles are where this class can go in one move. Moves are edited in the Moves tab. Rewards whose patterns the player's moves cannot walk are not offered."))
	_update_preview()
	_update_warning()


func _update_preview() -> void:
	var reached: Array[Vector2i] = []
	for move in _selected.moves:
		reached.append_array(move.offsets)
	_preview.hinted = reached
	_preview.queue_redraw()


func _update_warning() -> void:
	if design.player.classes.is_empty():
		_warning.text = "The player has no class and cannot move."
	elif design.player.move_list().is_empty():
		_warning.text = "The player's classes have no moves: the player cannot move."
	elif _selected != null and not design.has_class(_selected) and not design.can_take_class():
		_warning.text = "The player already has %d classes (the limit, see Numbers)." % design.player.max_classes
	else:
		_warning.text = ""
	_warning.visible = _warning.text != ""


func _check(text: String, on: bool, toggled: Callable) -> CheckBox:
	return Ui.check(text, on, func(value: bool) -> void:
		toggled.call(value)
		changed.emit())

class_name ListEditor
extends HBoxContainer
## Sandbox tab for one kind of thing in the design: the list of all of them
## on the left, the selected one on the right. A new kind is a subclass that
## answers the questions in the last section.

signal changed

const LIST_WIDTH := 250
const NAME_WIDTH := 220
const WARNING_TINT := Color(1.0, 0.6, 0.4)

var design: Design
var _selected: Resource
var _list: ItemList
var _detail: VBoxContainer
var _warning: Label


func _init() -> void:
	add_theme_constant_override("separation", 24)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = LIST_WIDTH
	add_child(side)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(index: int) -> void: _select(_entries()[index]))
	side.add_child(_list)
	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	buttons.add_child(Ui.button("New", _new))
	buttons.add_child(Ui.button("Duplicate", _duplicate))
	buttons.add_child(Ui.button("Delete", _delete))
	side.add_child(Ui.note(_list_note()))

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
	_select(_entries()[0] if not _entries().is_empty() else null)


## Shows the selected entry again, after another tab changed the design.
func refresh() -> void:
	if design != null:
		_refresh_list()
		_rebuild_detail()


func _select(entry: Resource) -> void:
	_selected = entry
	refresh()


func _refresh_list() -> void:
	_list.clear()
	for entry: Resource in _entries():
		var mark := "[x]" if _is_owned(entry) else "[  ]"
		_list.add_item("%s  %s" % [mark, entry.get(&"display_name")])
	var selected := _entries().find(_selected)
	if selected >= 0:
		_list.select(selected)


func _new() -> void:
	_select(_add_new("New %s" % _noun().capitalize()))
	changed.emit()


func _duplicate() -> void:
	if _selected == null:
		return
	_select(_add_copy(_selected, "%s Copy" % _selected.get(&"display_name")))
	changed.emit()


func _delete() -> void:
	if _selected == null:
		return
	var index := _entries().find(_selected)
	_remove(_selected)
	var next := mini(index, _entries().size() - 1)
	_select(_entries()[next] if next >= 0 else null)
	changed.emit()


func _rebuild_detail() -> void:
	Ui.clear(_detail)
	_warning = Ui.note("")
	_warning.modulate = WARNING_TINT
	if _selected == null:
		_detail.add_child(Ui.note("No %s selected. Create one with New." % _noun()))
		_detail.add_child(_warning)
	else:
		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 12)
		header.add_child(_name_edit(_selected))
		_detail.add_child(header)
		_detail.add_child(_warning)
		_build_detail(header)
	_update_warning()


func _name_edit(entry: Resource) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = entry.get(&"display_name")
	edit.custom_minimum_size.x = NAME_WIDTH
	edit.text_changed.connect(func(text: String) -> void:
		entry.set(&"display_name", text)
		_refresh_list()
		changed.emit())
	return edit


func _update_warning() -> void:
	_warning.text = _warning_text()
	_warning.visible = _warning.text != ""


func _check(text: String, on: bool, toggled: Callable) -> CheckBox:
	return Ui.check(text, on, func(value: bool) -> void:
		toggled.call(value)
		changed.emit())


# --- For subclasses ----------------------------------------------------------

func _noun() -> String:
	return "entry"


func _entries() -> Array:
	return []


func _list_note() -> String:
	return ""


## Whether the player has it.
func _is_owned(_entry: Resource) -> bool:
	return false


## Adds a new entry with this name to the design and returns it.
func _add_new(_display_name: String) -> Resource:
	return null


func _add_copy(_original: Resource, _display_name: String) -> Resource:
	return null


func _remove(_entry: Resource) -> void:
	pass


## Shows the selected entry; `header` is the row with its name.
func _build_detail(_header: HBoxContainer) -> void:
	pass


func _warning_text() -> String:
	return ""

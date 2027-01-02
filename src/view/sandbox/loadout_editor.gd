class_name LoadoutEditor
extends HBoxContainer
## Sandbox tab for a kind of group the player can have (classes, weapons):
## the list of groups on the left, the selected one on the right with a
## checkbox per part (a class's moves, a weapon's abilities). A new kind of
## group is a subclass that answers the questions in the last section.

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
	_list.item_selected.connect(func(index: int) -> void: _select(_groups()[index]))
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
	_select(_groups()[0] if not _groups().is_empty() else null)


func refresh() -> void:
	if design != null:
		_refresh_list()
		_rebuild_detail()


func _select(group: Resource) -> void:
	_selected = group
	refresh()


func _refresh_list() -> void:
	_list.clear()
	for group: Resource in _groups():
		var mark := "[x]" if _is_owned(group) else "[  ]"
		_list.add_item("%s  %s" % [mark, group.get(&"display_name")])
	var selected := _groups().find(_selected)
	if selected >= 0:
		_list.select(selected)


func _new() -> void:
	_select(_create("New %s" % _noun().capitalize()))
	changed.emit()


func _duplicate() -> void:
	if _selected == null:
		return
	var copy := _create("%s Copy" % _selected.get(&"display_name"))
	var own_to_copy: Array[StringName] = [&"id", &"display_name"]
	for property in _selected.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not own_to_copy.has(property.name):
			var value: Variant = _selected.get(property.name)
			copy.set(property.name, value.duplicate() if value is Array else value)
	_select(copy)
	changed.emit()


func _delete() -> void:
	if _selected == null:
		return
	var index := _groups().find(_selected)
	_remove(_selected)
	var next := mini(index, _groups().size() - 1)
	_select(_groups()[next] if next >= 0 else null)
	changed.emit()


func _rebuild_detail() -> void:
	Ui.clear(_detail)
	_warning = Ui.note("")
	_warning.modulate = WARNING_TINT
	if _selected == null:
		_detail.add_child(Ui.note("No %s selected. Create one with New." % _noun()))
		_detail.add_child(_warning)
		_update_warning()
		return
	var shown := _selected

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_detail.add_child(row)
	var name_edit := LineEdit.new()
	name_edit.text = shown.get(&"display_name")
	name_edit.custom_minimum_size.x = NAME_WIDTH
	name_edit.text_changed.connect(func(text: String) -> void:
		shown.set(&"display_name", text)
		_refresh_list()
		changed.emit())
	row.add_child(name_edit)
	var owned := _check("Player has it", _is_owned(shown), func(on: bool) -> void:
		_set_owned(shown, on)
		_refresh_list()
		_update_warning())
	owned.disabled = not _can_switch_owned(shown)
	row.add_child(owned)
	_detail.add_child(_warning)

	_detail.add_child(HSeparator.new())
	_detail.add_child(Ui.heading(_parts_heading()))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 30)
	_detail.add_child(columns)
	var checks := VBoxContainer.new()
	columns.add_child(checks)
	for part: Resource in _parts():
		checks.add_child(_check(part.get(&"display_name"), _parts_of(shown).has(part), func(on: bool) -> void:
			_set_part(shown, part, on)
			_parts_changed()
			_update_warning()))
	if _parts().is_empty():
		checks.add_child(Ui.note("Nothing to pick from yet."))
	_build_aside(columns)
	_detail.add_child(Ui.note(_detail_note()))
	_parts_changed()
	_update_warning()


func _update_warning() -> void:
	_warning.text = _warning_text()
	_warning.visible = _warning.text != ""


func _check(text: String, on: bool, toggled: Callable) -> CheckBox:
	return Ui.check(text, on, func(value: bool) -> void:
		toggled.call(value)
		changed.emit())


# --- For subclasses ----------------------------------------------------------

func _noun() -> String:
	return "group"


func _groups() -> Array:
	return []


func _parts() -> Array:
	return []


func _parts_of(_group: Resource) -> Array:
	return []


func _parts_heading() -> String:
	return "Parts"


func _list_note() -> String:
	return ""


func _detail_note() -> String:
	return ""


## Adds a new, empty group with this name to the design and returns it.
func _create(_display_name: String) -> Resource:
	return null


func _remove(_group: Resource) -> void:
	pass


func _is_owned(_group: Resource) -> bool:
	return false


func _set_owned(_group: Resource, _owned: bool) -> void:
	pass


func _can_switch_owned(_group: Resource) -> bool:
	return true


func _set_part(_group: Resource, _part: Resource, _included: bool) -> void:
	pass


## Anything shown beside the part checkboxes.
func _build_aside(_columns: HBoxContainer) -> void:
	pass


func _parts_changed() -> void:
	pass


func _warning_text() -> String:
	return ""

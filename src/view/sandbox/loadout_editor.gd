class_name LoadoutEditor
extends ListEditor
## Sandbox tab for a kind of group the player can have (classes, weapons),
## with a checkbox per part (a class's moves, a weapon's abilities). A new
## kind of group is a subclass that also answers the questions in the last
## section.


func _add_copy(original: Resource, display_name: String) -> Resource:
	var copy := _add_new(display_name)
	var own_to_copy: Array[StringName] = [&"id", &"display_name"]
	for property in original.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not own_to_copy.has(property.name):
			var value: Variant = original.get(property.name)
			copy.set(property.name, value.duplicate() if value is Array else value)
	return copy


func _build_detail(header: HBoxContainer) -> void:
	var shown := _selected
	var owned := _check("Player has it", _is_owned(shown), func(on: bool) -> void:
		_set_owned(shown, on)
		_refresh_list()
		_update_warning())
	owned.disabled = not _can_switch_owned(shown)
	header.add_child(owned)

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


# --- For subclasses ----------------------------------------------------------

func _parts() -> Array:
	return []


func _parts_of(_group: Resource) -> Array:
	return []


func _parts_heading() -> String:
	return "Parts"


func _detail_note() -> String:
	return ""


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

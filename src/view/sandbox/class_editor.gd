class_name ClassEditor
extends LoadoutEditor

const PREVIEW_RADIUS := 3
const PREVIEW_CELL := 30.0

var _preview: OffsetGrid


func _noun() -> String:
	return "class"


func _entries() -> Array:
	return design.classes


func _parts() -> Array:
	return design.moves


func _parts_of(group: Resource) -> Array:
	return (group as ClassDef).moves


func _parts_heading() -> String:
	return "Moves"


func _list_note() -> String:
	return "[x] marks the player's classes. The player can make every move of every class they have."


func _detail_note() -> String:
	return "The tinted tiles are where this class can go in one move. Moves are edited in the Moves tab. Rewards whose patterns the player's moves cannot walk are not offered."


func _add_new(display_name: String) -> Resource:
	var made := ClassDef.new()
	made.id = design.free_class_id()
	made.display_name = display_name
	design.add_class(made)
	return made


func _remove(group: Resource) -> void:
	design.remove_class(group)


func _is_owned(group: Resource) -> bool:
	return design.has_class(group)


func _set_owned(group: Resource, owned: bool) -> void:
	design.set_class(group, owned)


func _can_switch_owned(group: Resource) -> bool:
	return design.has_class(group) or design.can_take_class()


func _set_part(group: Resource, part: Resource, included: bool) -> void:
	design.set_class_move(group, part, included)


func _build_aside(columns: HBoxContainer) -> void:
	_preview = OffsetGrid.new(PREVIEW_RADIUS, PREVIEW_CELL)
	_preview.picking = true
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.player_color = design.player.color
	columns.add_child(_preview)


func _parts_changed() -> void:
	var reached: Array[Vector2i] = []
	for move in (_selected as ClassDef).moves:
		reached.append_array(move.offsets)
	_preview.hinted = reached
	_preview.queue_redraw()


func _warning_text() -> String:
	if design.player.classes.is_empty():
		return "The player has no class and cannot move."
	if design.player.move_list().is_empty():
		return "The player's classes have no moves: the player cannot move."
	if _selected != null and not _can_switch_owned(_selected):
		return "The player already has %d classes (the limit, see Numbers)." % design.player.max_classes
	return ""

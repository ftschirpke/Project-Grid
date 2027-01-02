class_name MoveEditor
extends ListEditor
## Sandbox tab for the player's moves: the tiles a move reaches and whether
## it jumps.

const REACH := 3
const TILE_SIZE := 40.0


func _noun() -> String:
	return "move"


func _entries() -> Array:
	return design.moves


func _list_note() -> String:
	return "[x] marks the moves the player has through their classes (Classes tab)."


func _is_owned(entry: Resource) -> bool:
	return design.has_move(entry)


func _add_new(display_name: String) -> Resource:
	var move := MoveDef.new()
	move.id = design.free_move_id()
	move.display_name = display_name
	design.add_move(move)
	return move


func _add_copy(original: Resource, display_name: String) -> Resource:
	var copy := Design.deep_copy(original) as MoveDef
	copy.id = design.free_move_id(String(copy.id))
	copy.display_name = display_name
	design.add_move(copy)
	return copy


func _remove(entry: Resource) -> void:
	design.remove_move(entry)


func _build_detail(_header: HBoxContainer) -> void:
	var move := _selected as MoveDef
	_detail.add_child(_check("Jumps over walls and enemies (otherwise the tiles in between must be free)", move.jumps, func(on: bool) -> void:
		move.jumps = on))
	_detail.add_child(HSeparator.new())
	_detail.add_child(Ui.heading("Tiles the move reaches"))
	var grid := OffsetGrid.new(REACH, TILE_SIZE)
	grid.offsets = move.offsets
	grid.player_color = design.player.color
	grid.edited.connect(func() -> void:
		_update_warning()
		changed.emit())
	_detail.add_child(grid)
	_detail.add_child(Ui.note("Click tiles to add or remove them. The square is the player; clicking it makes standing still part of the move. Every move takes one of the turn's moves.\n\nIn the game: arrows or WASD step, Space stands still, Q E Z C step diagonally, and any move can be made by clicking its tile on the board."))


func _warning_text() -> String:
	if design.player.move_list().is_empty():
		return "The player has no move at all and cannot move."
	if _selected != null and (_selected as MoveDef).offsets.is_empty():
		return "This move reaches no tile yet."
	return ""

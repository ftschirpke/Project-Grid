class_name OffsetGrid
extends Control
## A clickable grid of offsets around the player's tile (x to the right, y
## UP, as in the data files). Two uses: editing a list of offsets in place
## (the tiles a move reaches), or picking one offset (the next move of a
## pattern).

## The list was changed by a click.
signal edited
## In picking mode: the clicked offset.
signal picked(offset: Vector2i)

const ON := Color(1.0, 0.75, 0.0)
const OFF := Color(0.93, 0.93, 0.95)
const HINT := Color(0.72, 0.8, 0.95)

## Tiles in every direction from the centre.
var radius := 3
var cell := 34.0
## The list being edited. Ignored when `picking`.
var offsets: Array[Vector2i] = []
## Clicks report an offset instead of changing `offsets`.
var picking := false
## Offsets drawn tinted, e.g. the moves the player has.
var hinted: Array[Vector2i] = []
var player_color := Color.BLUE
var _hover := Vector2i(-99, -99)


func _init(grid_radius := 3, cell_size := 34.0) -> void:
	radius = grid_radius
	cell = cell_size
	var side := (radius * 2 + 1) * cell
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void:
		_hover = Vector2i(-99, -99)
		queue_redraw())


## Centre of the cell of `offset`, in this control's coordinates.
func cell_center(offset: Vector2i) -> Vector2:
	return (Vector2(offset.x + radius, -offset.y + radius) + Vector2(0.5, 0.5)) * cell


func _offset_at(point: Vector2) -> Vector2i:
	var index := Vector2i((point / cell).floor()) - Vector2i(radius, radius)
	return Vector2i(index.x, -index.y)


func _gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouse
	if mouse == null:
		return
	var offset := _offset_at(mouse.position)
	if offset != _hover:
		_hover = offset
		queue_redraw()
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if absi(offset.x) > radius or absi(offset.y) > radius:
		return
	if picking:
		picked.emit(offset)
		return
	if offsets.has(offset):
		offsets.erase(offset)
	else:
		offsets.append(offset)
	queue_redraw()
	edited.emit()


func _draw() -> void:
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var offset := Vector2i(x, y)
			var rect := Rect2(cell_center(offset) - Vector2(cell, cell) * 0.5, Vector2(cell, cell))
			var color := OFF
			if not picking and offsets.has(offset):
				color = ON
			elif hinted.has(offset):
				color = HINT
			draw_rect(rect, color)
			draw_rect(rect, Color(0, 0, 0, 0.7), false, 1.0)
			if offset == Vector2i.ZERO:
				draw_rect(rect.grow(-cell * 0.24), player_color)
			if offset == _hover:
				draw_rect(rect.grow(-1.5), Color(0.1, 0.1, 0.12), false, 3.0)

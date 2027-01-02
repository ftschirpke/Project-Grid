class_name MoveIndicator
extends Control

const HEIGHT := 44.0
const ARROW_SIZE := Vector2(72, 36)
const GAP := 14.0
const SHAFT_LENGTH_FRACTION := 0.52
const SHAFT_THICKNESS_FRACTION := 0.42
const AVAILABLE := Color(0.16, 0.72, 0.3)
const USED := Color(0.74, 0.74, 0.77)
const AVAILABLE_LINE := Color(0.04, 0.3, 0.1)
const USED_LINE := Color(0.55, 0.55, 0.6)
const LINE_WIDTH := 2.0

var game: Game
var enemy_phase_shown := false


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(new_game: Game) -> void:
	game = new_game
	queue_redraw()


func used_count() -> int:
	var room_over := game.state.status != GameState.Status.PLAYING
	var no_move_possible := room_over or enemy_phase_shown
	return game.state.history.turn_length() if no_move_possible else game.state.history.steps_used()


func arrow_rects() -> Array[Rect2]:
	var count := game.state.history.turn_length()
	var gaps := GAP * (count - 1)
	var out: Array[Rect2] = []
	if size.x <= gaps:
		return out
	var width_per_arrow := (size.x - gaps) / count
	var arrow := Vector2(minf(ARROW_SIZE.x, width_per_arrow), minf(ARROW_SIZE.y, size.y))
	var left := (size.x - arrow.x * count - gaps) * 0.5
	var top := (size.y - arrow.y) * 0.5
	for i in count:
		out.append(Rect2(Vector2(left + i * (arrow.x + GAP), top), arrow))
	return out


func _draw() -> void:
	if game == null:
		return
	var used := used_count()
	var rects := arrow_rects()
	for i in rects.size():
		var made := i < used
		_draw_arrow(rects[i], USED if made else AVAILABLE, USED_LINE if made else AVAILABLE_LINE)


func _draw_arrow(rect: Rect2, fill: Color, line: Color) -> void:
	var neck := rect.position.x + rect.size.x * SHAFT_LENGTH_FRACTION
	var middle := rect.get_center().y
	var half_shaft := rect.size.y * SHAFT_THICKNESS_FRACTION * 0.5
	var outline := PackedVector2Array([
		Vector2(rect.position.x, middle - half_shaft),
		Vector2(neck, middle - half_shaft),
		Vector2(neck, rect.position.y),
		Vector2(rect.end.x, middle),
		Vector2(neck, rect.end.y),
		Vector2(neck, middle + half_shaft),
		Vector2(rect.position.x, middle + half_shaft),
	])
	draw_colored_polygon(outline, fill)
	outline.append(outline[0])
	draw_polyline(outline, line, LINE_WIDTH, true)

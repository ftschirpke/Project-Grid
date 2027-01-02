class_name MoveIndicator
extends Control
## Above the board: one arrow per move of the turn, grey once made, centred.
## While a boss is in the room its health bar follows in a second row,
## centred over the board, so nothing covers the board. Both rows are placed
## up from the board's top edge with a small gap (drop()), so they keep close
## to the board instead of to the top of the window.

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
const BOSS_ROW := 36.0
const BOSS_BAR_HEIGHT := 28.0
const BOSS_BAR_WIDTH := 440.0
## Space between the lowest row and the board.
const BOARD_GAP := 8.0
const BOSS_BAR_BACK := Color(0.1, 0.1, 0.12, 0.92)
const BOSS_TICK := Color(0.95, 0.72, 0.2)

var game: Game
## Where the board sits, to line the row up with it; optional.
var board: BoardView
var enemy_phase_shown := false


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# The rows follow the board, so redraw whenever the layout moves either.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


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
	var arrow := Vector2(minf(ARROW_SIZE.x, width_per_arrow), minf(ARROW_SIZE.y, HEIGHT))
	var left := (size.x - arrow.x * count - gaps) * 0.5
	var top := drop() + (HEIGHT - arrow.y) * 0.5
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
	var boss := _boss()
	if boss != null:
		_draw_boss_bar(boss, boss_bar_rect())


## Grows by a row while a boss's health bar shows. Call when the room or the
## boss's visibility may have changed.
func refresh_size() -> void:
	var wanted := HEIGHT + (BOSS_ROW if _boss() != null else 0.0)
	if custom_minimum_size.y != wanted:
		custom_minimum_size = Vector2(0, wanted)


## The boss health bar's rectangle: under the arrows, centred over the board;
## empty when there is none.
func boss_bar_rect() -> Rect2:
	if _boss() == null:
		return Rect2()
	var span := _board_span()
	var width := minf(BOSS_BAR_WIDTH, span.size.x)
	return Rect2(span.get_center().x - width * 0.5, drop() + HEIGHT + (BOSS_ROW - BOSS_BAR_HEIGHT) * 0.5, width, BOSS_BAR_HEIGHT)


## How far below this control's top the rows are drawn: as far as it takes
## for the lowest row to end BOARD_GAP above the board (never above the
## control's top).
func drop() -> float:
	if board == null or board.game == null:
		return 0.0
	var board_top := board.board_rect().position.y + board.global_position.y - global_position.y
	var rows := HEIGHT + (BOSS_ROW if _boss() != null else 0.0)
	return maxf(0.0, board_top - BOARD_GAP - rows)


func _boss() -> Unit:
	return board.bar_boss() if board != null and game != null else null


## The board's left and right edges in this row.
func _board_span() -> Rect2:
	if board == null:
		return Rect2(Vector2.ZERO, size)
	var rect := board.board_rect()
	rect.position.x += board.global_position.x - global_position.x
	return rect


## Name, a bar with a notch per health point, a tick at half health where
## phase 2 begins, and the numbers.
func _draw_boss_bar(boss: Unit, band: Rect2) -> void:
	if band.size.x < 80.0:
		return
	var font := get_theme_default_font()
	draw_rect(band, BOSS_BAR_BACK)
	var name_width := minf(font.get_string_size(boss.display_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, band.size.x * 0.4)
	draw_string(font, band.position + Vector2(8, 19), boss.display_name(), HORIZONTAL_ALIGNMENT_LEFT, name_width, 14, Color.WHITE)
	var numbers := "%d/%d" % [maxi(boss.hp, 0), boss.max_hp]
	var numbers_width := font.get_string_size(numbers, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var bar := Rect2(band.position + Vector2(name_width + 16, 7), Vector2(band.size.x - name_width - numbers_width - 32, band.size.y - 14))
	draw_rect(bar, Color(0.25, 0.25, 0.28))
	var share := clampf(float(boss.hp) / maxf(1.0, boss.max_hp), 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), boss.def.color.lightened(0.15))
	for i in range(1, boss.max_hp):
		var x := bar.position.x + bar.size.x * i / boss.max_hp
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.5), 1.0)
	if BoardView.has_phase_two(boss.def):
		var half := bar.position.x + bar.size.x * 0.5
		draw_line(Vector2(half, band.position.y + 2), Vector2(half, band.end.y - 2), BOSS_TICK, 2.0)
	draw_rect(bar, Color.BLACK, false, 1.0)
	DrawUtil.text(self, font, Vector2(bar.end.x + 8, band.position.y + 19), numbers, 13, Color.WHITE)
	# Shielded: the same blue as the bubble around the boss.
	if BoardView.is_guarded(boss, game.state):
		draw_rect(bar, Color(BoardView.SHIELD_BLUE, 0.35))
		draw_rect(band.grow(1.0), BoardView.SHIELD_BLUE, false, 3.0)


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

class_name DrawUtil
extends RefCounted
## Small drawing helpers shared by the view controls. Arrows are drawn as
## shapes so the prototype does not depend on font glyphs.

const INK := Color(0.1, 0.1, 0.12)
const MUTED := Color(0.42, 0.42, 0.46)


static func arrow(ci: CanvasItem, from: Vector2, to: Vector2, color: Color, width: float = 2.0, head: float = 7.0) -> void:
	var delta := to - from
	if delta.length() < 0.01:
		return
	var dir := delta.normalized()
	var side := Vector2(-dir.y, dir.x)
	ci.draw_line(from, to - dir * head * 0.8, color, width, true)
	ci.draw_colored_polygon(PackedVector2Array([to, to - dir * head + side * head * 0.6, to - dir * head - side * head * 0.6]), color)


## Arrow for a Grid.Dir, centred on `center`.
static func dir_arrow(ci: CanvasItem, center: Vector2, dir: int, length: float, color: Color, width: float = 2.0) -> void:
	var v := Vector2(Grid.vec(dir))
	arrow(ci, center - v * length * 0.5, center + v * length * 0.5, color, width, maxf(5.0, length * 0.4))


## Sign for a move by a grid offset, centred on `center`: an arrow pointing
## along it, or a ring for standing still.
static func move_glyph(ci: CanvasItem, center: Vector2, offset: Vector2i, length: float, color: Color, width: float = 2.0) -> void:
	if offset == Vector2i.ZERO:
		ci.draw_arc(center, length * 0.32, 0.0, TAU, 20, color, width, true)
		return
	var v := Vector2(offset).normalized()
	arrow(ci, center - v * length * 0.5, center + v * length * 0.5, color, width, maxf(5.0, length * 0.4))


static func text(ci: CanvasItem, font: Font, pos: Vector2, string: String, size: int, color: Color = INK) -> void:
	ci.draw_string(font, pos, string, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Text centred horizontally and vertically in `rect`.
static func text_centered(ci: CanvasItem, font: Font, rect: Rect2, string: String, size: int, color: Color = INK) -> void:
	var baseline := rect.position.y + rect.size.y * 0.5 + size * 0.36
	ci.draw_string(font, Vector2(rect.position.x, baseline), string, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, color)


const BLADE := Color(0.5, 0.55, 0.63)
const GRIP := Color(0.35, 0.22, 0.12)


## A knife standing upright: a long thin triangle (blade) over a smaller
## square (grip). `height` is the whole knife, `center` its middle. `alpha`
## and `grey` are for used knives in the ammo bar.
static func knife(ci: CanvasItem, center: Vector2, height: float, alpha: float = 1.0, grey: bool = false) -> void:
	var grip := height * 0.28
	var blade_width := height * 0.3
	var top := center.y - height * 0.5
	var blade_bottom := top + height - grip
	var blade_color := Color(0.75, 0.75, 0.75) if grey else BLADE
	var grip_color := Color(0.7, 0.7, 0.7) if grey else GRIP
	var outline := Color(INK, alpha)
	var blade := PackedVector2Array([
		Vector2(center.x, top),
		Vector2(center.x + blade_width * 0.5, blade_bottom),
		Vector2(center.x - blade_width * 0.5, blade_bottom),
	])
	ci.draw_colored_polygon(blade, Color(blade_color, alpha))
	var closed := blade.duplicate()
	closed.append(blade[0])
	ci.draw_polyline(closed, outline, 1.0, true)
	var grip_rect := Rect2(center.x - grip * 0.5, blade_bottom, grip, grip)
	ci.draw_rect(grip_rect, Color(grip_color, alpha))
	ci.draw_rect(grip_rect, outline, false, 1.0)

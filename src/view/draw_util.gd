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


## Small sign for a kind of reward or item (ChoiceOption.get_kind()) inside
## `rect`, drawn in dark ink over the item's colour.
static func kind_glyph(ci: CanvasItem, rect: Rect2, kind: StringName) -> void:
	var ink := Color(0, 0, 0, 0.6)
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.32
	var w := maxf(1.5, r * 0.28)
	match kind:
		&"item_passive":
			ci.draw_arc(c, r * 0.75, 0.0, TAU, 24, ink, w, true)
		&"item_active":
			var bolt := PackedVector2Array([
				c + Vector2(0.1, -1.0) * r, c + Vector2(-0.6, 0.15) * r, c + Vector2(-0.05, 0.15) * r,
				c + Vector2(-0.15, 1.0) * r, c + Vector2(0.6, -0.15) * r, c + Vector2(0.05, -0.15) * r])
			ci.draw_colored_polygon(bolt, ink)
		&"item_consumable":
			var flask := PackedVector2Array([
				c + Vector2(-0.25, -1.0) * r, c + Vector2(-0.25, -0.35) * r, c + Vector2(-0.8, 0.85) * r,
				c + Vector2(0.8, 0.85) * r, c + Vector2(0.25, -0.35) * r, c + Vector2(0.25, -1.0) * r])
			ci.draw_polyline(flask, ink, w, true)
			ci.draw_line(c + Vector2(-0.45, -1.0) * r, c + Vector2(0.45, -1.0) * r, ink, w, true)
		&"weapon":
			ci.draw_line(c + Vector2(-0.85, 0.85) * r, c + Vector2(0.8, -0.8) * r, ink, w * 1.2, true)
			ci.draw_line(c + Vector2(-0.55, 0.1) * r, c + Vector2(-0.1, 0.55) * r, ink, w * 1.2, true)
		&"upgrade":
			for dy: float in [-0.35, 0.45]:
				ci.draw_polyline(PackedVector2Array([c + Vector2(-0.75, dy + 0.35) * r, c + Vector2(0, dy - 0.4) * r, c + Vector2(0.75, dy + 0.35) * r]), ink, w, true)
		&"ability":
			var diamond := PackedVector2Array([c + Vector2(0, -0.9) * r, c + Vector2(0.9, 0) * r, c + Vector2(0, 0.9) * r, c + Vector2(-0.9, 0) * r, c + Vector2(0, -0.9) * r])
			ci.draw_polyline(diamond, ink, w, true)
		&"heal":
			ci.draw_line(c + Vector2(0, -0.85) * r, c + Vector2(0, 0.85) * r, ink, w * 1.4)
			ci.draw_line(c + Vector2(-0.85, 0) * r, c + Vector2(0.85, 0) * r, ink, w * 1.4)
		_:
			ci.draw_circle(c, r * 0.3, ink)


## An item's colour box with its kind sign and a black frame.
static func item_tile(ci: CanvasItem, rect: Rect2, color: Color, kind: StringName) -> void:
	ci.draw_rect(rect, color)
	kind_glyph(ci, rect, kind)
	ci.draw_rect(rect, Color.BLACK, false, 1.5)


## Placeholder symbol of a main boss, drawn into `rect` (on the exit of the
## room before its chamber). Each boss will get its own art; until then
## `sigil` picks a simple shape: &"bell", anything else a crown.
static func boss_sigil(ci: CanvasItem, rect: Rect2, sigil: StringName, color: Color) -> void:
	var p := func(x: float, y: float) -> Vector2: return rect.position + Vector2(x, y) * rect.size
	var outline := Color(0.08, 0.06, 0.02)
	if sigil == &"bell":
		var bell := PackedVector2Array([p.call(0.5, 0.1), p.call(0.66, 0.16), p.call(0.74, 0.34), p.call(0.76, 0.6),
				p.call(0.9, 0.74), p.call(0.1, 0.74), p.call(0.24, 0.6), p.call(0.26, 0.34), p.call(0.34, 0.16)])
		ci.draw_colored_polygon(bell, color)
		bell.append(bell[0])
		ci.draw_polyline(bell, outline, maxf(1.5, rect.size.x * 0.05))
		ci.draw_circle(p.call(0.5, 0.84), rect.size.x * 0.08, color)
		ci.draw_arc(p.call(0.5, 0.84), rect.size.x * 0.08, 0.0, TAU, 16, outline, maxf(1.0, rect.size.x * 0.04))
		return
	if sigil == &"eye":
		var eye := PackedVector2Array()
		for i in 17:
			var t := float(i) / 16.0
			eye.append(p.call(0.08 + 0.84 * t, 0.5 - 0.3 * sin(PI * t)))
		for i in range(15, 0, -1):
			var t := float(i) / 16.0
			eye.append(p.call(0.08 + 0.84 * t, 0.5 + 0.3 * sin(PI * t)))
		ci.draw_colored_polygon(eye, Color(0.96, 0.94, 0.88))
		eye.append(eye[0])
		ci.draw_polyline(eye, outline, maxf(1.5, rect.size.x * 0.05))
		ci.draw_circle(p.call(0.5, 0.5), rect.size.x * 0.17, color)
		ci.draw_circle(p.call(0.5, 0.5), rect.size.x * 0.07, outline)
		return
	if sigil == &"patch":
		var head := Rect2(p.call(0.2, 0.14), rect.size * Vector2(0.6, 0.72))
		ci.draw_rect(head, color)
		ci.draw_rect(Rect2(head.position, Vector2(head.size.x, head.size.y * 0.22)), outline)
		ci.draw_rect(head, outline, false, maxf(1.5, rect.size.x * 0.05))
		var stitch_y := head.position.y + head.size.y * 0.75
		ci.draw_line(Vector2(head.position.x + head.size.x * 0.12, stitch_y), Vector2(head.end.x - head.size.x * 0.12, stitch_y), outline, maxf(1.0, rect.size.x * 0.04))
		for i in 4:
			var x := head.position.x + head.size.x * (0.2 + 0.2 * i)
			ci.draw_line(Vector2(x, stitch_y - rect.size.y * 0.06), Vector2(x, stitch_y + rect.size.y * 0.06), outline, maxf(1.0, rect.size.x * 0.04))
		return
	var crown := PackedVector2Array([p.call(0.12, 0.78), p.call(0.12, 0.3), p.call(0.32, 0.52), p.call(0.5, 0.2),
			p.call(0.68, 0.52), p.call(0.88, 0.3), p.call(0.88, 0.78)])
	ci.draw_colored_polygon(crown, color)
	crown.append(crown[0])
	ci.draw_polyline(crown, outline, maxf(1.5, rect.size.x * 0.05))

class_name Art
extends RefCounted
## Every picture of the game. Assign one with preload("res://assets/...");
## what stays null keeps its plain look. T switches all art on and off.

## One row of square pictures. TILES gives the column of each tile type; a tile
## without one is its colour laid over the floor, glowing along its open sides.
const TILEMAP := preload("res://assets/tilemap.png")
const TILES := {
	&"floor": 0,
	&"hazard": 1,
	&"slow": 2,
	&"wall": 3,
	&"exit": null,
	&"upgrade": null,
	&"new_ability": null,
}
const PLAYER: Texture2D = null
const ENEMIES := {
	&"chaser": null,
	&"turret": null,
	&"kiter": null,
	&"boss": null,
	&"shooter": null,
}
## Drawn flying up; turned to the direction of flight.
const PROJECTILE: Texture2D = null
## A tile the player has never seen.
const FOG: Texture2D = null

const SHADE := 0.3
const GLOW := 0.75
const GLOW_REACH := 0.35


static func has_tile(tile: TileDef) -> bool:
	return TILES.get(tile.id) != null


## `open_sides` are the directions in which the neighbour is another tile.
static func draw_tile(canvas: CanvasItem, tile: TileDef, rect: Rect2, open_sides: Array[Vector2i] = Grid.VECTORS) -> void:
	if has_tile(tile):
		_draw_column(canvas, TILES[tile.id], rect)
		return
	_draw_column(canvas, TILES[&"floor"], rect)
	canvas.draw_rect(rect, Color(tile.color, SHADE))
	for side in open_sides:
		_draw_glow(canvas, tile.color, rect, side)


static func draw_projectile(canvas: CanvasItem, rect: Rect2, dir: int) -> void:
	var center := rect.get_center()
	var corners := PackedVector2Array()
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	for uv in uvs:
		corners.append(center + ((uv - Vector2(0.5, 0.5)) * rect.size).rotated(dir * PI / 2.0))
	canvas.draw_colored_polygon(corners, Color.WHITE, uvs, PROJECTILE)


static func _draw_column(canvas: CanvasItem, column: int, rect: Rect2) -> void:
	var side := TILEMAP.get_height()
	canvas.draw_texture_rect_region(TILEMAP, rect, Rect2(column * side, 0, side, side))


static func _draw_glow(canvas: CanvasItem, color: Color, rect: Rect2, side: Vector2i) -> void:
	var outward := Vector2(side) * rect.size * 0.5
	var along := outward.orthogonal()
	var edge := rect.get_center() + outward
	var inner := edge - outward * 2.0 * GLOW_REACH
	var bright := Color(color, GLOW)
	var faded := Color(color, 0.0)
	canvas.draw_polygon([edge - along, edge + along, inner + along, inner - along], [bright, bright, faded, faded])

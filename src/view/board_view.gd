class_name BoardView
extends Control
## Draws the room. Reads GameState only; never changes it.

const FOG := Color(0.2, 0.2, 0.24)
const DIM := Color(0.24, 0.24, 0.3)
const GRID_LINE := Color(0, 0, 0, 0.6)
const FLASH_TIME := 0.5
const TRAIL_LENGTH := 6
## Tiles of the snail trail (Jar of Snails).
const SLIME := Color(0.45, 0.7, 0.3, 0.4)

## A tile was clicked that one of the player's moves leads to.
signal move_requested(offset: Vector2i)

var game: Game
## Results of Game.preview_offset() for every move the player could make.
var previews: Array = []
## Text shown across the top of the board, e.g. during the enemy phase.
var phase_banner := ""
var _flashes: Array = [] # { tiles, color, time }
var _hover := GameState.NO_TILE


func _init() -> void:
	mouse_exited.connect(func() -> void:
		_hover = GameState.NO_TILE
		queue_redraw())


func bind(new_game: Game) -> void:
	game = new_game
	_flashes.clear()
	queue_redraw()


## The board tile under a point of this control, or NO_TILE.
func tile_at_point(point: Vector2) -> Vector2i:
	var ts := _tile_size()
	if game == null or ts <= 0.0:
		return GameState.NO_TILE
	var tile := Vector2i(((point - _origin()) / ts).floor())
	return tile if game.state.in_bounds(tile) else GameState.NO_TILE


## Centre of a board tile in this control's coordinates.
func tile_center(pos: Vector2i) -> Vector2:
	return _center(pos)


func _gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouse
	if game == null or mouse == null:
		return
	var tile := tile_at_point(mouse.position)
	if tile != _hover:
		_hover = tile
		queue_redraw()
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		var preview := _preview_to(tile)
		if not preview.is_empty():
			move_requested.emit(preview.offset)


## The preview of the move that leads to `tile`, or {} if none does.
func _preview_to(tile: Vector2i) -> Dictionary:
	if tile == GameState.NO_TILE:
		return {}
	for preview: Dictionary in previews:
		if preview.target == tile:
			return preview
	return {}


## Briefly highlights tiles (ability fired, attack landed).
func flash(tiles: Array, color: Color) -> void:
	_flashes.append({"tiles": tiles.duplicate(), "color": color, "time": FLASH_TIME})
	set_process(true)
	queue_redraw()


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	for f in _flashes:
		f.time -= delta
	_flashes = _flashes.filter(func(f: Dictionary) -> bool: return f.time > 0.0)
	if _flashes.is_empty():
		set_process(false)
	queue_redraw()


func _tile_size() -> float:
	var s := game.state
	return floorf(minf(size.x / s.width, size.y / s.height))


func _origin() -> Vector2:
	var s := game.state
	var ts := _tile_size()
	return ((size - Vector2(s.width, s.height) * ts) * 0.5).floor()


func _rect(pos: Vector2i, inset: float = 0.0) -> Rect2:
	var ts := _tile_size()
	return Rect2(_origin() + Vector2(pos) * ts + Vector2(inset, inset), Vector2(ts - inset * 2.0, ts - inset * 2.0))


func _center(pos: Vector2i) -> Vector2:
	return _rect(pos).get_center()


func _draw() -> void:
	if game == null:
		return
	var s := game.state
	var ts := _tile_size()
	var font := get_theme_default_font()

	_draw_tiles(s, ts, font)
	_draw_slime(s)
	_draw_trail(s, ts)
	_draw_telegraphs(s)
	_draw_reach(s, ts)
	_draw_previews(ts)
	_draw_ground_ammo(s, ts, font)
	_draw_units(s, ts, font)
	_draw_flashes()
	draw_rect(Rect2(_origin(), Vector2(s.width, s.height) * ts), Color.BLACK, false, 2.0)
	_draw_phase_banner(s, ts, font)
	_draw_end_banner(s, font)


func _draw_phase_banner(s: GameState, ts: float, font: Font) -> void:
	if phase_banner == "" or s.status != GameState.Status.PLAYING:
		return
	var board := Rect2(_origin(), Vector2(s.width, s.height) * ts)
	draw_rect(board, Color(0.6, 0.0, 0.08), false, 5.0)
	var band := Rect2(board.position, Vector2(board.size.x, 34))
	draw_rect(band, Color(0.45, 0.0, 0.06, 0.85))
	DrawUtil.text_centered(self, font, band, phase_banner, 20, Color.WHITE)


func _draw_tiles(s: GameState, ts: float, font: Font) -> void:
	for y in s.height:
		for x in s.width:
			var pos := Vector2i(x, y)
			var rect := _rect(pos)
			var tile := s.tile_at(pos)
			if s.is_visible(pos):
				draw_rect(rect, tile.color)
				_draw_tile_label(tile, rect, ts, font, 0.75)
			elif s.is_seen(pos):
				draw_rect(rect, tile.color.lerp(DIM, 0.55))
				_draw_tile_label(tile, rect, ts, font, 0.4)
			else:
				draw_rect(rect, FOG)
			draw_rect(rect, GRID_LINE, false, 1.0)


func _draw_tile_label(tile: TileDef, rect: Rect2, ts: float, font: Font, alpha: float) -> void:
	if tile.label != "":
		var font_size := int(ts * (0.5 if tile.label.length() <= 1 else 0.3))
		DrawUtil.text_centered(self, font, rect, tile.label, font_size, Color(0, 0, 0, alpha))


## The snail trail: a green tint on every trail tile in sight.
func _draw_slime(s: GameState) -> void:
	for pos: Vector2i in s.slime_trail:
		if s.is_visible(pos):
			draw_rect(_rect(pos, 2.0), SLIME)


func _draw_trail(s: GameState, ts: float) -> void:
	var count := mini(TRAIL_LENGTH, s.trail.size() - 1)
	for i in count:
		var index := s.trail.size() - count + i
		var from := s.trail[index - 1]
		var to := s.trail[index]
		if from == to:
			continue # stood still
		var alpha := 0.15 + 0.45 * float(i + 1) / count
		var color := Color(s.player_color, alpha)
		DrawUtil.arrow(self, _center(from), _center(to), color, maxf(2.0, ts * 0.08), ts * 0.22)


func _draw_telegraphs(s: GameState) -> void:
	for enemy in s.enemies:
		for pos in enemy.telegraph:
			if not s.is_visible(pos):
				continue
			var rect := _rect(pos, 2.0)
			draw_rect(rect, Color(1, 0, 0, 0.28))
			draw_rect(rect, Color(0.85, 0, 0), false, 3.0)
			draw_line(rect.position, rect.end, Color(0.85, 0, 0, 0.7), 2.0)
			draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), Color(0.85, 0, 0, 0.7), 2.0)


## Where the player's moves lead: a dot on every tile a move other than the
## plain step reaches, and a frame on the reachable tile under the mouse.
## A tile the player cannot see is marked as if it were free, so the marks
## give away nothing the fog hides.
func _draw_reach(s: GameState, ts: float) -> void:
	for preview: Dictionary in previews:
		var target: Vector2i = preview.target
		if not s.in_bounds(target) or not (preview.valid or not s.is_visible(target)):
			continue
		var offset: Vector2i = preview.offset
		var plain_step := absi(offset.x) + absi(offset.y) == 1
		if not plain_step and offset != Vector2i.ZERO:
			draw_circle(_center(target), ts * 0.09, Color(s.player_color, 0.45))
		if target == _hover:
			draw_rect(_rect(target, 2.0), Color(s.player_color, 0.9), false, 3.0)


## For every move that would fire something: an arrow on the tile the player
## would move to (a frame around the player for standing still), and outlines
## on the tiles that would be hit. Each hit uses the ability's colour and its
## own inset so overlaps stay readable.
func _draw_previews(ts: float) -> void:
	var slot := 0
	for preview in previews:
		if not preview.valid or preview.hits.is_empty():
			continue
		for hit in preview.hits:
			var color: Color = hit.ability.color
			var inset := 2.0 + 3.0 * (slot % 5)
			for pos in hit.tiles:
				draw_rect(_rect(pos, inset), color, false, 2.0)
			slot += 1
		var first_color: Color = preview.hits[0].ability.color
		if preview.offset == Vector2i.ZERO:
			draw_rect(_rect(preview.target, ts * 0.06), first_color, false, maxf(3.0, ts * 0.08))
		else:
			DrawUtil.move_glyph(self, _center(preview.target), preview.offset, ts * 0.5, first_color, maxf(3.0, ts * 0.1))


func _draw_units(s: GameState, ts: float, font: Font) -> void:
	var font_size := int(ts * 0.38)
	for enemy in s.enemies:
		if not s.is_visible(enemy.pos):
			continue
		var rect := _rect(enemy.pos, ts * 0.16)
		var color := enemy.def.color
		if not enemy.active:
			color = color.lerp(Color(0.75, 0.75, 0.75), 0.55)
		draw_rect(rect, color)
		draw_rect(rect, Color.BLACK, false, 1.5)
		if enemy.stun > 0:
			draw_rect(rect.grow(3.0), Color(1.0, 0.85, 0.0), false, 3.0)
		DrawUtil.text_centered(self, font, rect, str(enemy.hp), font_size, Color.WHITE)
		_draw_stuck(enemy, rect, ts, font)

	for p in s.projectiles:
		if not s.is_visible(p.pos):
			continue
		var c := _center(p.pos)
		draw_circle(c, ts * 0.17, Color(0.85, 0.1, 0.1))
		draw_arc(c, ts * 0.17, 0.0, TAU, 20, Color.BLACK, 1.5, true)
		DrawUtil.dir_arrow(self, c + Vector2(Grid.vec(p.dir)) * ts * 0.3, p.dir, ts * 0.3, Color.BLACK, 2.0)

	var player_rect := _rect(s.player.pos, ts * 0.16)
	draw_rect(player_rect, s.player_color)
	draw_rect(player_rect, Color.BLACK, false, 1.5)
	DrawUtil.text_centered(self, font, player_rect, str(maxi(s.player.hp, 0)), font_size, Color.WHITE)


## Knives stuck in an enemy: a small knife on its right edge, half in the
## square, with the count just above it.
func _draw_stuck(enemy: Unit, rect: Rect2, ts: float, font: Font) -> void:
	var total := 0
	for weapon_id in enemy.stuck:
		total += int(enemy.stuck[weapon_id])
	if total <= 0:
		return
	var knife_height := ts * 0.56
	var center := Vector2(rect.end.x, rect.get_center().y + ts * 0.06)
	DrawUtil.knife(self, center, knife_height)
	var cell := _rect(enemy.pos)
	var label_rect := Rect2(rect.end.x - ts * 0.02, cell.position.y, cell.end.x - rect.end.x + ts * 0.02, rect.position.y - cell.position.y + ts * 0.2)
	DrawUtil.text_centered(self, font, label_rect, str(total), int(ts * 0.3), DrawUtil.INK)


## Knives lying on the ground: a small knife, with the count if more than one.
## Shown on every tile the player has seen; they only move when the player
## acts, so the player knows where they are.
func _draw_ground_ammo(s: GameState, ts: float, font: Font) -> void:
	for pos: Vector2i in s.ground:
		if not s.is_seen(pos):
			continue
		var total := 0
		for weapon_id in s.ground[pos]:
			total += int(s.ground[pos][weapon_id])
		if total <= 0:
			continue
		var rect := _rect(pos)
		var alpha := 1.0 if s.is_visible(pos) else 0.5
		DrawUtil.knife(self, rect.get_center() - Vector2(ts * 0.12 if total > 1 else 0.0, 0), ts * 0.62, alpha)
		if total > 1:
			var label_rect := Rect2(rect.get_center().x, rect.position.y, rect.size.x * 0.5, rect.size.y)
			DrawUtil.text_centered(self, font, label_rect, str(total), int(ts * 0.34), Color(DrawUtil.INK, alpha))


func _draw_flashes() -> void:
	for f in _flashes:
		var strength: float = f.time / FLASH_TIME
		var color: Color = f.color
		for pos in f.tiles:
			draw_rect(_rect(pos), Color(color, 0.7 * strength))
			draw_rect(_rect(pos, 1.5), Color(color, strength), false, 3.0)


func _draw_end_banner(s: GameState, font: Font) -> void:
	if s.status == GameState.Status.PLAYING:
		return
	var won := s.status == GameState.Status.WON
	var band := Rect2(Vector2(0, size.y * 0.5 - 60), Vector2(size.x, 120))
	draw_rect(band, Color(0, 0, 0, 0.82))
	var title := "DEFEATED"
	var hint := "press R for a new run"
	if game.is_run_complete():
		title = "RUN COMPLETE"
	elif won:
		title = "ROOM CLEARED"
		hint = "press Enter for the next room"
	var title_color := Color(0.4, 1.0, 0.6) if won else Color(1.0, 0.4, 0.4)
	DrawUtil.text_centered(self, font, Rect2(band.position, Vector2(band.size.x, 70)), title, 40, title_color)
	DrawUtil.text_centered(self, font, Rect2(band.position + Vector2(0, 62), Vector2(band.size.x, 40)),
			"%s  -  %s" % [s.end_reason, hint], 18, Color.WHITE)

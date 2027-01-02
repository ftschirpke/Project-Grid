class_name BoardView
extends Control
## Draws the room. Reads GameState only; never changes it.

const FOG := Color(0.2, 0.2, 0.24)
const DIM := Color(0.24, 0.24, 0.3)
const GRID_LINE := Color(0, 0, 0, 0.6)
const GRID_LINE_ON_ART := Color(0, 0, 0, 0.15)
const DIM_SHARE := 0.55
const FLASH_TIME := 0.5
const TRAIL_LENGTH := 6
## Hit feedback: an attacker's lunge, a damage number rising, the board
## shaking and its edge glowing red when the player is hit.
const LUNGE_TIME := 0.26
const LUNGE_REACH := 0.32
const FLOAT_TIME := 0.9
const FLOAT_RISE := 0.8
const SHAKE_TIME := 0.26
const SHAKE_STRENGTH := 7.0
const EDGE_TIME := 0.6
const HIT_RED := Color(0.86, 0.08, 0.12)
const BLOCK_BLUE := Color(0.3, 0.55, 0.9)
const SHIELD_GOLD := Color(0.95, 0.72, 0.2)
const SHIELD_BLUE := Color(0.3, 0.62, 1.0)
const SLAM_RED := Color(0.9, 0.1, 0.12)
const SLIDE_TIME := 0.32
const WAVE_TIME := 0.55
const WAVE_REACH := 2.6
const BUBBLE_PULSE_MS := 1100.0
const SEALED_LINE := Color(0.02, 0.3, 0.32)
const PLANK_LINE := Color(0.42, 0.3, 0.16)
const CAGE_BACK := Color(0.12, 0.14, 0.1)
const CAGE_BARS := Color(0.62, 0.64, 0.6)
const SEARCHING_YELLOW := Color(1.0, 0.85, 0.0)
const AWARENESS_SIGN_SHARE := 0.45
const AWARENESS_FONT_SHARE := 0.9
const AWARENESS_BORDER := 1.0
const UNAWARE_TINT := Color(0.6, 0.6, 0.6)
const HEALTH_SIGN_SHARE := 0.4
const HEALTH_BACKGROUND := Color(0, 0, 0, 0.7)
const TILE_SIZE := 32.0

## A tile was clicked that one of the player's moves leads to.
signal move_requested(offset: Vector2i)

var game: Game
## Results of Game.preview_offset() for every move the player could make.
var previews: Array = []
## Text shown across the top of the board, e.g. during the enemy phase.
var phase_banner := ""
## Draw the pictures of Art instead of plain shapes, where there are any.
var art := false:
	set(value):
		art = value
		texture_filter = TEXTURE_FILTER_NEAREST if value else TEXTURE_FILTER_PARENT_NODE
		queue_redraw()
var _flashes: Array = [] # { tiles, color, time }
var _lunges: Dictionary = {} # Unit -> { dir: Vector2, time }
var _floats: Array = [] # { pos: Vector2i, text, color, time }
var _shake := 0.0
var _shake_strength := SHAKE_STRENGTH
## Units thrown back: Unit -> {from: Vector2i, to: Vector2i, time}.
var _slides: Dictionary = {}
## Shock rings spreading from a tile: [{pos, color, time}].
var _waves: Array = []
## A shielded boss is on the board: keep redrawing for its pulse.
var _bubble_on := false
var _edge := 0.0
var _hover := GameState.NO_TILE
## Mini bosses the player has seen in this room: their health bar stays.
var _seen_bosses: Dictionary = {}


func _init() -> void:
	mouse_exited.connect(func() -> void:
		_hover = GameState.NO_TILE
		queue_redraw())


func bind(new_game: Game) -> void:
	game = new_game
	_seen_bosses.clear()
	_flashes.clear()
	_lunges.clear()
	_floats.clear()
	_shake = 0.0
	_slides.clear()
	_waves.clear()
	_edge = 0.0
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


## The attacker jumps a little towards the tiles it strikes. An attack on
## its own surroundings makes it hop up instead.
func lunge(unit: Unit, tiles: Array) -> void:
	if tiles.is_empty():
		return
	var target := Vector2.ZERO
	for pos: Vector2i in tiles:
		target += Vector2(pos)
	var dir := target / tiles.size() - Vector2(unit.pos)
	_lunges[unit] = {"dir": dir.normalized() if dir.length() > 0.5 else Vector2.UP, "time": LUNGE_TIME}
	_animate()


## A number (or word) rising from a tile and fading out.
func float_text(pos: Vector2i, text: String, color: Color) -> void:
	_floats.append({"pos": pos, "text": text, "color": color, "time": FLOAT_TIME})
	_animate()


## The player was hit: shake the board and let its edge glow red.
## `strength` scales the shake (a slam into a pillar shakes harder).
func shake(strength := 1.0) -> void:
	_shake = SHAKE_TIME
	_shake_strength = SHAKE_STRENGTH * strength
	_edge = EDGE_TIME
	_animate()


## A unit was thrown from one tile to another: it slides there, leaving dust.
func slide(unit: Unit, from: Vector2i, to: Vector2i) -> void:
	_slides[unit] = {"from": from, "to": to, "time": SLIDE_TIME}
	_animate()


## A shock ring spreads from the tile (a shield swallowing a hit).
func wave(pos: Vector2i, color: Color) -> void:
	_waves.append({"pos": pos, "color": color, "time": WAVE_TIME})
	_animate()


## Drawing offset of a unit that is still sliding to its tile.
func _slide_offset(unit: Unit, ts: float) -> Vector2:
	if not _slides.has(unit):
		return Vector2.ZERO
	var slide: Dictionary = _slides[unit]
	var p: float = 1.0 - slide.time / SLIDE_TIME
	var eased := 1.0 - pow(1.0 - p, 3.0)
	return Vector2(slide.from - slide.to) * ts * (1.0 - eased)


func _animate() -> void:
	set_process(true)
	queue_redraw()


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	for f in _flashes:
		f.time -= delta
	_flashes = _flashes.filter(func(f: Dictionary) -> bool: return f.time > 0.0)
	for unit: Unit in _lunges.keys():
		_lunges[unit].time -= delta
		if _lunges[unit].time <= 0.0:
			_lunges.erase(unit)
	for f in _floats:
		f.time -= delta
	_floats = _floats.filter(func(f: Dictionary) -> bool: return f.time > 0.0)
	for unit: Unit in _slides.keys():
		_slides[unit].time -= delta
		if _slides[unit].time <= 0.0:
			_slides.erase(unit)
	for w in _waves:
		w.time -= delta
	_waves = _waves.filter(func(w: Dictionary) -> bool: return w.time > 0.0)
	_shake = maxf(0.0, _shake - delta)
	_edge = maxf(0.0, _edge - delta)
	var idle := _flashes.is_empty() and _lunges.is_empty() and _floats.is_empty() and _slides.is_empty() and _waves.is_empty()
	if idle and _shake <= 0.0 and _edge <= 0.0 and not _bubble_on:
		set_process(false)
	queue_redraw()


func _tile_size() -> float:
	var s := game.state
	var fitting := floorf(minf(size.x / s.width, size.y / s.height))
	return minf(TILE_SIZE, fitting)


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

	_bubble_on = false
	if _shake > 0.0:
		var strength := _shake_strength * _shake / SHAKE_TIME
		draw_set_transform(Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength)
	_draw_tiles(s, ts, font)
	_draw_trail(s, ts)
	_draw_telegraphs(s)
	_draw_reach(s, ts)
	_draw_previews(ts)
	_draw_push_previews(s, ts, font)
	_draw_weak_pillars(s, ts)
	_draw_units(s, ts, font)
	_draw_waves(ts)
	_draw_flashes()
	_draw_attackers_of_hover(s, ts, font)
	_draw_sigil_hover(s, ts, font)
	_draw_floats(ts, font)
	draw_rect(Rect2(_origin(), Vector2(s.width, s.height) * ts), Color.BLACK, false, 2.0)
	draw_set_transform(Vector2.ZERO)
	_draw_red_edge(s, ts)
	_draw_phase_banner(s, ts, font)
	_draw_exploring_banner(s, ts, font)
	_draw_end_banner(s, font)


func _draw_phase_banner(s: GameState, ts: float, font: Font) -> void:
	if phase_banner == "" or s.status != GameState.Status.PLAYING:
		return
	var board := Rect2(_origin(), Vector2(s.width, s.height) * ts)
	draw_rect(board, Color(0.6, 0.0, 0.08), false, 5.0)
	var band := Rect2(board.position, Vector2(board.size.x, 34))
	draw_rect(band, Color(0.45, 0.0, 0.06, 0.85))
	DrawUtil.text_centered(self, font, band, phase_banner, 20, Color.WHITE)


## A quiet strip at the bottom of the board while a won room is explored,
## so the way on stays known.
func _draw_exploring_banner(s: GameState, ts: float, font: Font) -> void:
	if not s.exploring or s.status != GameState.Status.PLAYING:
		return
	var board := Rect2(_origin(), Vector2(s.width, s.height) * ts)
	var band := Rect2(Vector2(board.position.x, board.end.y - 28), Vector2(board.size.x, 28))
	draw_rect(band, Color(0, 0, 0, 0.6))
	var way_on := "the exit ends the run" if game.run.is_last_room() else "Enter or the exit: next room"
	DrawUtil.text_centered(self, font, band, "Exploring  -  %s" % way_on, 15, Color(0.4, 1.0, 0.6))


func _draw_tiles(s: GameState, ts: float, font: Font) -> void:
	for y in s.height:
		for x in s.width:
			var pos := Vector2i(x, y)
			var rect := _rect(pos)
			var tile := s.tile_at(pos)
			if s.is_visible(pos):
				_draw_tile(s, pos, rect)
				_draw_tile_label(tile, rect, ts, font, 0.75)
				_draw_tile_pattern(s, tile, pos, rect, 1.0)
			elif s.is_seen(pos):
				_draw_tile(s, pos, rect)
				draw_rect(rect, Color(DIM, DIM_SHARE))
				_draw_tile_label(tile, rect, ts, font, 0.4)
				_draw_tile_pattern(s, tile, pos, rect, 0.5)
			elif art and Art.FOG != null:
				draw_texture_rect(Art.FOG, rect, false)
			else:
				draw_rect(rect, FOG)
			if tile.is_exit() and (s.is_visible(pos) or s.is_seen(pos)):
				_draw_exit_marks(s, rect, ts)
			if s.tile_hits.has(pos) and (s.is_visible(pos) or s.is_seen(pos)):
				_draw_cracks(rect)
			draw_rect(rect, GRID_LINE_ON_ART if art else GRID_LINE, false, 1.0)


func _draw_tile(s: GameState, pos: Vector2i, rect: Rect2) -> void:
	var tile := s.tile_at(pos)
	if not art:
		draw_rect(rect, tile.color)
		return
	var is_open_side := func(side: Vector2i) -> bool: return not s.in_bounds(pos + side) or s.tile_at(pos + side) != tile
	Art.draw_tile(self, tile, rect, Grid.VECTORS.filter(is_open_side))


## Drawn patterns of tile types (TileDef.pattern). Planks: a bridge, with
## cross planks and rails along the sides it does not continue to.
func _draw_tile_pattern(s: GameState, tile: TileDef, pos: Vector2i, rect: Rect2, alpha: float) -> void:
	if tile.pattern != &"planks":
		return
	var line := Color(PLANK_LINE, alpha)
	var vertical := _same_tile(s, pos + Vector2i.UP, tile) or _same_tile(s, pos + Vector2i.DOWN, tile)
	var width := maxf(1.5, rect.size.x * 0.05)
	for i in range(1, 4):
		var t := rect.size.x * i / 4.0
		if vertical:
			draw_line(rect.position + Vector2(0, t), rect.position + Vector2(rect.size.x, t), line, width)
		else:
			draw_line(rect.position + Vector2(t, 0), rect.position + Vector2(t, rect.size.y), line, width)
	var rail := maxf(2.5, rect.size.x * 0.12)
	if vertical:
		draw_rect(Rect2(rect.position, Vector2(rail, rect.size.y)), line)
		draw_rect(Rect2(rect.position + Vector2(rect.size.x - rail, 0), Vector2(rail, rect.size.y)), line)
	else:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, rail)), line)
		draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - rail), Vector2(rect.size.x, rail)), line)


static func _same_tile(s: GameState, pos: Vector2i, tile: TileDef) -> bool:
	return s.in_bounds(pos) and s.tile_at(pos) == tile


## The board's rectangle in this control.
func board_rect() -> Rect2:
	return Rect2(_origin(), Vector2(game.state.width, game.state.height) * _tile_size())


## The boss whose health bar shows: a main boss from the start, a mini boss
## once the player has seen it in this room. Null for none.
func bar_boss() -> Unit:
	var s := game.state
	var boss := s.main_boss()
	if boss != null:
		return boss
	for e in s.enemies:
		if e.is_alive() and e.def != null and e.def.is_boss():
			if s.is_visible(e.pos):
				_seen_bosses[e] = true
			if _seen_bosses.has(e):
				return e
	return null


static func has_phase_two(def: EnemyDef) -> bool:
	var parts := def.behavior as BossBehavior
	if parts == null:
		return false
	return parts.attacks.any(func(a: BossAttack) -> bool: return a != null and (a.below_health_percent < 100 or a is ShieldRingAttack))


## A tile an attack has hit but not broken yet (a pillar) shows cracks.
func _draw_cracks(rect: Rect2) -> void:
	var p := func(x: float, y: float) -> Vector2: return rect.position + Vector2(x, y) * rect.size
	var crack := PackedVector2Array([p.call(0.3, 0.1), p.call(0.5, 0.42), p.call(0.38, 0.62), p.call(0.62, 0.9)])
	draw_polyline(crack, SHIELD_GOLD, maxf(1.5, rect.size.x * 0.06))
	draw_line(p.call(0.5, 0.42), p.call(0.78, 0.36), SHIELD_GOLD, maxf(1.0, rect.size.x * 0.04))


## A sealed exit (main boss alive) is crossed out; the exit before a main
## boss's chamber carries the boss's symbol on its usual colour.
func _draw_exit_marks(s: GameState, rect: Rect2, ts: float) -> void:
	if s.exit_sealed():
		var inset := rect.grow(-ts * 0.18)
		draw_line(inset.position, inset.end, SEALED_LINE, maxf(2.0, ts * 0.08))
		draw_line(Vector2(inset.end.x, inset.position.y), Vector2(inset.position.x, inset.end.y), SEALED_LINE, maxf(2.0, ts * 0.08))
		return
	var boss := game.upcoming_main_boss()
	if boss != null:
		DrawUtil.boss_sigil(self, rect.grow(-ts * 0.1), boss.sigil, boss.color)


## Hovering an exit that carries a boss symbol names the boss behind it.
func _draw_sigil_hover(s: GameState, ts: float, font: Font) -> void:
	if _hover == GameState.NO_TILE or not s.in_bounds(_hover) or not (s.is_visible(_hover) or s.is_seen(_hover)) or not s.tile_at(_hover).is_exit():
		return
	var boss := game.upcoming_main_boss()
	if boss == null:
		return
	var text := "%s  -  main boss, next room" % boss.display_name
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0
	var tile := _rect(_hover)
	var board := Rect2(_origin(), Vector2(s.width, s.height) * ts)
	var box := Rect2(Vector2(tile.get_center().x - width * 0.5, tile.position.y - 28.0), Vector2(width, 24))
	box.position.x = clampf(box.position.x, board.position.x, board.end.x - width)
	if box.position.y < board.position.y:
		box.position.y = tile.end.y + 4.0
	draw_rect(box, Color(0.1, 0.1, 0.12, 0.94))
	draw_rect(box, boss.color, false, 2.0)
	DrawUtil.text_centered(self, font, box, text, 14, Color.WHITE)


func _draw_tile_label(tile: TileDef, rect: Rect2, ts: float, font: Font, alpha: float) -> void:
	var picture_says_it := art and Art.has_tile(tile)
	if tile.label != "" and not picture_says_it:
		var font_size := int(ts * (0.5 if tile.label.length() <= 1 else 0.3))
		DrawUtil.text_centered(self, font, rect, tile.label, font_size, Color(0, 0, 0, alpha))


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


## Tiles an enemy will strike on its next action, in that enemy's colour.
## Each enemy gets its own inset so overlapping attacks stay readable, and an
## arrow points from the enemy to its attack unless the attack surrounds it.
func _draw_telegraphs(s: GameState) -> void:
	var ts := _tile_size()
	var slot := 0
	for enemy in s.enemies:
		if enemy.telegraph.is_empty() or not enemy.is_alive():
			continue
		var color := enemy.def.color if enemy.def != null else HIT_RED
		var inset := 2.0 + (slot % 4) * maxf(3.0, ts * 0.08)
		slot += 1
		# A main boss's attack shows on every known tile: in its chamber the
		# player must see the whole danger (and the shadows) to dodge.
		var main_boss := enemy.def != null and enemy.def.is_main_boss()
		for pos in enemy.telegraph:
			if not s.is_visible(pos) and not (main_boss and s.is_seen(pos)):
				continue
			var rect := _rect(pos, inset)
			# Still winding up: fainter; the action before it strikes: full.
			var charging := enemy.telegraph_wait > 0
			draw_rect(rect, Color(color, 0.1 if charging else 0.2))
			draw_rect(rect, Color(color, 0.45 if charging else 1.0), false, 2.0 if charging else 3.0)
		if _surrounds(enemy.telegraph, enemy.pos) or not s.is_visible(enemy.pos):
			continue
		var nearest := enemy.telegraph[0]
		for pos in enemy.telegraph:
			if Vector2(pos - enemy.pos).length() < Vector2(nearest - enemy.pos).length():
				nearest = pos
		DrawUtil.arrow(self, _center(enemy.pos), _center(nearest), Color(color, 0.85), maxf(2.0, ts * 0.06), ts * 0.2)


## `pos` lies inside the box around `tiles`.
static func _surrounds(tiles: Array[Vector2i], pos: Vector2i) -> bool:
	var box := Rect2i(tiles[0], Vector2i.ONE)
	for tile in tiles:
		box = box.expand(tile).expand(tile + Vector2i.ONE)
	return box.has_point(pos)


## With the mouse over a tile that will be struck: arrows from every
## attacker, their frames, and the damage they deal there added up.
func _draw_attackers_of_hover(s: GameState, ts: float, font: Font) -> void:
	if _hover == GameState.NO_TILE or not s.is_visible(_hover):
		return
	var attackers := s.attackers_of(_hover)
	if attackers.is_empty():
		return
	var parts: PackedStringArray = []
	for enemy in attackers:
		var color := enemy.def.color if enemy.def != null else HIT_RED
		draw_rect(_rect(enemy.pos, 1.0), color, false, maxf(3.0, ts * 0.08))
		if enemy.pos != _hover:
			DrawUtil.arrow(self, _center(enemy.pos), _center(_hover), color, maxf(2.5, ts * 0.08), ts * 0.24)
		parts.append("%s %d" % [enemy.display_name(), enemy.telegraph_damage])
	var text := " + ".join(parts)
	if attackers.size() > 1:
		text += " = %d" % s.threat_at(_hover)
	text += " damage"
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0
	var tile := _rect(_hover)
	var box := Rect2(Vector2(tile.get_center().x - width * 0.5, tile.position.y - 26.0), Vector2(width, 22))
	var board := Rect2(_origin(), Vector2(s.width, s.height) * ts)
	box.position.x = clampf(box.position.x, board.position.x, board.end.x - width)
	if box.position.y < board.position.y:
		box.position.y = tile.end.y + 4.0
	draw_rect(box, Color(0.1, 0.1, 0.12, 0.92))
	DrawUtil.text_centered(self, font, box, text, 13, Color.WHITE)


func _draw_floats(ts: float, font: Font) -> void:
	var size_px := int(maxf(20.0, ts * 0.6))
	for f in _floats:
		var p: float = 1.0 - f.time / FLOAT_TIME
		var center := _center(f.pos) - Vector2(0, ts * (0.2 + FLOAT_RISE * p))
		var alpha := 1.0 - p * p
		var rect := Rect2(center - Vector2(ts, size_px * 0.5), Vector2(ts * 2.0, size_px))
		var color: Color = f.color
		draw_string_outline(font, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + size_px * 0.36), f.text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size_px, 5, Color(1, 1, 1, alpha))
		DrawUtil.text_centered(self, font, rect, f.text, size_px, Color(color, alpha))


## Red glow along the inside of the board's edge after the player is hit.
func _draw_red_edge(s: GameState, ts: float) -> void:
	if _edge <= 0.0:
		return
	var board := Rect2(_origin(), Vector2(s.width, s.height) * ts)
	var strength := _edge / EDGE_TIME
	var bands := 8
	for i in bands:
		var alpha := 0.5 * strength * (1.0 - float(i) / bands)
		draw_rect(board.grow(-i * 4.0 - 2.0), Color(HIT_RED, alpha), false, 4.0)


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
		# A main boss is always shown; so are fixed objects (a cage) once their
		# tile is known.
		var fixed_object := enemy.def.look != &"" and s.is_seen(enemy.pos)
		if not s.is_visible(enemy.pos) and not enemy.def.is_main_boss() and not fixed_object:
			continue
		if enemy.def.look == &"cage":
			_draw_cage(enemy, _rect(enemy.pos, ts * 0.08), font, font_size)
			continue
		var rect := _rect(enemy.pos, ts * 0.16)
		rect.position += _slide_offset(enemy, ts)
		if _lunges.has(enemy):
			var lunge: Dictionary = _lunges[enemy]
			var p: float = 1.0 - lunge.time / LUNGE_TIME
			rect.position += lunge.dir * sin(PI * p) * LUNGE_REACH * ts
		var picture: Texture2D = Art.ENEMIES.get(enemy.def.id) if art else null
		if picture != null:
			_draw_picture(picture, rect, enemy.hp, font, Color.WHITE if enemy.alerted else UNAWARE_TINT)
		else:
			var color := enemy.def.color
			if not enemy.alerted:
				color = color.lerp(Color(0.75, 0.75, 0.75), 0.55)
			draw_rect(rect, color)
			draw_rect(rect, Color.BLACK, false, 1.5)
			DrawUtil.text_centered(self, font, rect, str(enemy.hp), font_size, Color.WHITE)
		var parts := enemy.def.behavior as BossBehavior
		var dazed := parts != null and parts.weak_pillar and parts.is_dazed(enemy)
		if enemy.stun > 0 or dazed:
			draw_rect(rect.grow(3.0), Color(1.0, 0.85, 0.0), false, 3.0)
		_draw_awareness(enemy, rect, font)
		_draw_boss_shield(s, enemy, rect)

	for p in s.projectiles:
		if not s.is_visible(p.pos):
			continue
		if art and Art.PROJECTILE != null:
			Art.draw_projectile(self, _rect(p.pos), p.dir)
			continue
		var c := _center(p.pos)
		draw_circle(c, ts * 0.17, Color(0.85, 0.1, 0.1))
		draw_arc(c, ts * 0.17, 0.0, TAU, 20, Color.BLACK, 1.5, true)
		DrawUtil.dir_arrow(self, c + Vector2(Grid.vec(p.dir)) * ts * 0.3, p.dir, ts * 0.3, Color.BLACK, 2.0)

	var player_rect := _rect(s.player.pos, ts * 0.16)
	var thrown := _slide_offset(s.player, ts)
	if thrown != Vector2.ZERO:
		# Dust along the way the player is thrown.
		for i in 4:
			var t := (i + 1) / 5.0
			draw_circle(player_rect.get_center() + thrown * (0.3 + t), ts * 0.1 * (1.0 - t * 0.6), Color(0.55, 0.5, 0.44, 0.45 * (1.0 - t)))
		player_rect.position += thrown
	if art and Art.PLAYER != null:
		_draw_picture(Art.PLAYER, player_rect, maxi(s.player.hp, 0), font)
		return
	draw_rect(player_rect, s.player_color)
	draw_rect(player_rect, Color.BLACK, false, 1.5)
	DrawUtil.text_centered(self, font, player_rect, str(maxi(s.player.hp, 0)), font_size, Color.WHITE)


## A cage: dark inside, bars, and something small behind them; its health
## in the corner.
func _draw_cage(enemy: Unit, rect: Rect2, font: Font, font_size: int) -> void:
	draw_rect(rect, CAGE_BACK)
	var inside := rect.get_center() + Vector2(0, rect.size.y * 0.08)
	draw_circle(inside, rect.size.x * 0.18, enemy.def.color.lightened(0.35))
	var bar := maxf(1.5, rect.size.x * 0.07)
	for i in range(0, 5):
		var x := rect.position.x + rect.size.x * i / 4.0
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), CAGE_BARS, bar)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, bar * 1.6)), CAGE_BARS)
	draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - bar * 1.6), Vector2(rect.size.x, bar * 1.6)), CAGE_BARS)
	draw_rect(rect, Color.BLACK, false, 1.5)
	var corner := Rect2(rect.end - Vector2(rect.size.x * 0.42, rect.size.y * 0.42), Vector2(rect.size.x * 0.42, rect.size.y * 0.42))
	draw_rect(corner, Color(0, 0, 0, 0.75))
	DrawUtil.text_centered(self, font, corner, str(enemy.hp), int(font_size * 0.75), Color.WHITE)


## A boss shield: a pulsing blue bubble while hits bounce off,
## otherwise one dot per player move until it is back.
func _draw_boss_shield(s: GameState, enemy: Unit, rect: Rect2) -> void:
	var shield := enemy.def.boss_shield()
	if is_guarded(enemy, s):
		# A pulsing blue bubble: hits bounce off right now.
		_bubble_on = true
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / BUBBLE_PULSE_MS * TAU)
		var c := rect.get_center()
		var r := rect.size.x * (1.05 + 0.08 * pulse)
		draw_circle(c, r, Color(SHIELD_BLUE, 0.16 + 0.1 * pulse))
		draw_arc(c, r, 0.0, TAU, 32, Color(SHIELD_BLUE, 0.75 + 0.25 * pulse), maxf(2.5, rect.size.x * 0.11), true)
		draw_rect(rect.grow(1.5), SHIELD_BLUE, false, 2.5)
		return
	if shield == null:
		return
	# Broken: one dot per player move until the shield is back.
	var left := shield.moves_until_back(enemy, s)
	var dot := rect.size.x * 0.1
	for i in shield.recharge_moves:
		var pos := Vector2(rect.get_center().x + (i - (shield.recharge_moves - 1) * 0.5) * dot * 2.4, rect.end.y + dot * 1.4)
		draw_circle(pos, dot, SHIELD_BLUE if i < left else Color(0.3, 0.3, 0.34))
		draw_arc(pos, dot, 0.0, TAU, 12, Color.BLACK, 1.0)


## True while hits bounce off the boss: its shield holds, or it is closed up
## (see BossBehavior.exposed_moves).
static func is_guarded(enemy: Unit, s: GameState) -> bool:
	if enemy.def == null:
		return false
	var parts := enemy.def.behavior as BossBehavior
	if parts != null and not parts.is_exposed(enemy, s):
		return true
	var shield := enemy.def.boss_shield()
	return shield != null and shield.moves_until_back(enemy, s) == 0


## The pillar a boss has marked as its weak point (BossBehavior.weak_pillar):
## a pulsing frame in the boss's colour with its symbol on it.
func _draw_weak_pillars(s: GameState, ts: float) -> void:
	for enemy in s.enemies:
		var parts := enemy.def.behavior as BossBehavior if enemy.is_alive() and enemy.def != null else null
		if parts == null or not parts.weak_pillar:
			continue
		var pos := parts.marked_pillar(enemy)
		if pos == GameState.NO_TILE or not (s.is_visible(pos) or s.is_seen(pos)):
			continue
		_bubble_on = true
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / BUBBLE_PULSE_MS * TAU)
		var rect := _rect(pos)
		draw_rect(rect.grow(2.0 + 2.0 * pulse), Color(enemy.def.color.lightened(0.3), 0.6 + 0.4 * pulse), false, maxf(3.0, ts * 0.12))
		DrawUtil.boss_sigil(self, rect.grow(-ts * 0.2), enemy.def.sigil, enemy.def.color)


## Shock rings spreading out and fading.
func _draw_waves(ts: float) -> void:
	for w in _waves:
		var p: float = 1.0 - w.time / WAVE_TIME
		var color: Color = w.color
		for ring in 2:
			var q := clampf(p - ring * 0.18, 0.0, 1.0)
			if q <= 0.0:
				continue
			draw_arc(_center(w.pos), ts * (0.4 + WAVE_REACH * q), 0.0, TAU, 40, Color(color, (1.0 - q) * 0.9), maxf(3.0, ts * 0.14) * (1.0 - q * 0.6), true)


## Where a telegraphed push would throw the player if they stay: a dashed
## arrow to the landing tile, and the slam damage on the wall it would hit.
func _draw_push_previews(s: GameState, ts: float, font: Font) -> void:
	for enemy in s.enemies:
		if enemy.telegraph_push <= 0 or not enemy.telegraph.has(s.player.pos):
			continue
		var dir := enemy.telegraph_push_dir
		if dir == Vector2i.ZERO:
			dir = GameState.push_direction(enemy.pos, s.player.pos)
		var preview := s.push_preview(s.player.pos, dir, enemy.telegraph_push)
		var passed: Array = preview.tiles
		var end: Vector2i = passed[-1] if not passed.is_empty() else s.player.pos
		if end != s.player.pos:
			var from := _center(s.player.pos)
			var to := _center(end)
			var length := from.distance_to(to)
			var dash := ts * 0.22
			var d := 0.0
			while d < length - dash:
				draw_line(from.lerp(to, d / length), from.lerp(to, minf(d + dash, length) / length), SLAM_RED, maxf(2.5, ts * 0.08))
				d += dash * 2.0
			DrawUtil.arrow(self, to - (to - from).normalized() * ts * 0.3, to, SLAM_RED, maxf(2.5, ts * 0.08), ts * 0.24)
			draw_rect(_rect(end, ts * 0.1), SLAM_RED, false, 2.0)
		var hit: Vector2i = preview.slams if preview.slams != GameState.NO_TILE else preview.falls
		var hit_damage: int = enemy.telegraph_impact if preview.slams != GameState.NO_TILE else (s.tile_at(preview.falls).fall_damage if s.in_bounds(preview.falls) else 0)
		if hit != GameState.NO_TILE and hit_damage > 0:
			var mark := _rect(hit) if s.in_bounds(hit) else _rect(end).grow(-ts * 0.2)
			if s.in_bounds(hit):
				draw_rect(mark.grow(-ts * 0.08), Color(SLAM_RED, 0.35))
				draw_rect(mark.grow(-ts * 0.08), SLAM_RED, false, 2.5)
			DrawUtil.text_centered(self, font, mark, "+%d" % hit_damage, int(ts * 0.42), Color.WHITE)
## A unit's picture fills its tile; the health goes into the lower corner of
## `box`, where the plain look has its square.
func _draw_picture(picture: Texture2D, box: Rect2, hp: int, font: Font, tint := Color.WHITE) -> void:
	var tile := Rect2(box.get_center() - Vector2.ONE * _tile_size() * 0.5, Vector2.ONE * _tile_size())
	draw_texture_rect(picture, tile, false, tint)
	var corner_size := tile.size * HEALTH_SIGN_SHARE
	var corner := Rect2(tile.end - corner_size, corner_size)
	draw_rect(corner, HEALTH_BACKGROUND)
	DrawUtil.text_centered(self, font, corner, str(hp), int(corner_size.y * AWARENESS_FONT_SHARE), Color.WHITE)


## "!" on red in the corner of an enemy that sees the player, "?" on yellow
## while it searches for them; an unaware enemy has no sign and a greyed box.
func _draw_awareness(enemy: Unit, rect: Rect2, font: Font) -> void:
	if not enemy.alerted:
		return
	var searching := enemy.unseen_steps > 0
	var corner_size := rect.size * AWARENESS_SIGN_SHARE
	var corner := Rect2(rect.position + Vector2(rect.size.x - corner_size.x, 0.0), corner_size)
	var font_size := int(corner_size.y * AWARENESS_FONT_SHARE)
	draw_rect(corner, SEARCHING_YELLOW if searching else HIT_RED)
	draw_rect(corner, Color.BLACK, false, AWARENESS_BORDER)
	DrawUtil.text_centered(self, font, corner, "?" if searching else "!", font_size, Color.BLACK if searching else Color.WHITE)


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
		hint = "R: new run  ·  X: keep exploring"
	elif won:
		title = "ROOM CLEARED"
		hint = "Enter: next room  ·  X: keep exploring"
	var title_color := Color(0.4, 1.0, 0.6) if won else Color(1.0, 0.4, 0.4)
	DrawUtil.text_centered(self, font, Rect2(band.position, Vector2(band.size.x, 70)), title, 40, title_color)
	DrawUtil.text_centered(self, font, Rect2(band.position + Vector2(0, 62), Vector2(band.size.x, 40)),
			"%s  -  %s" % [s.end_reason, hint], 18, Color.WHITE)

class_name SidePanel
extends Control
## Status column: health, recent moves, what each next move would trigger,
## a legend generated from the tile and enemy data, and a short event log.

const LEGEND_COLUMN := 140.0
const HISTORY_SHOWN := 8
## Four lines, as for the four steps: the column is laid out for that height.
const MAX_PREVIEW_LINES := 4
const SHIELD_COLOR := Color(0.55, 0.75, 0.95)
const THREAT_COLOR := Color(0.92, 0.15, 0.2)
## One on-off cycle of the threatened health pips.
const BLINK_MS := 900
const ROOM_FONT_SIZE := 14
const SEED_FONT_SIZE := 11
const SEED_LINE_DROP := 15.0
const SEED_SEPARATOR := "  ·  "

var game: Game
## Results of Game.preview_offset() for every move the player could make.
var previews: Array = []
## The keys that move, e.g. "Arrows / WASD: step    Space: stay".
var move_hint := "Arrows / WASD: move"
var log_lines: Array[String] = []
var show_enemy_phase := true
var art := false
## State of the sandbox, e.g. "edited design, fog off".
var sandbox_note := ""
var room_kind := ""


func bind(new_game: Game) -> void:
	game = new_game
	queue_redraw()


func _process(_delta: float) -> void:
	# Only the blinking health needs redrawing on its own.
	if game != null and game.state.threatened_health() > 0:
		queue_redraw()


func _draw() -> void:
	if game == null:
		return
	var s := game.state
	var font := get_theme_default_font()
	var y := 22.0

	var run := game.run
	var room := "Room %d" % run.room_number
	if run.rooms_per_run > 0:
		room += " of %d" % run.rooms_per_run
	_draw_right_aligned(font, y, room, ROOM_FONT_SIZE)
	var seed_note := "seed %d" % run.seed
	if room_kind != "":
		seed_note = room_kind + SEED_SEPARATOR + seed_note
	_draw_right_aligned(font, y + SEED_LINE_DROP, seed_note, SEED_FONT_SIZE)
	DrawUtil.text(self, font, Vector2(0, y), "Health", 18)
	# Health the telegraphed attacks would take if you stay blinks red.
	var threatened := s.threatened_health()
	var blink_on := Time.get_ticks_msec() % BLINK_MS < BLINK_MS / 2
	for i in s.player.max_hp:
		var pip := Rect2(74 + i * 24, y - 15, 18, 18)
		if i < s.player.hp:
			var at_risk := i >= s.player.hp - threatened
			draw_rect(pip, THREAT_COLOR if at_risk and blink_on else s.player_color)
			if at_risk:
				draw_rect(pip.grow(2.0), THREAT_COLOR, false, 2.0)
		draw_rect(pip, Color.BLACK, false, 1.5)
	# Shield points follow the health pips, as outlined diamonds.
	for i in s.player.shield:
		var center := Vector2(74 + (s.player.max_hp + i) * 24 + 9, y - 6)
		var diamond := PackedVector2Array([center + Vector2(0, -10), center + Vector2(9, 0), center + Vector2(0, 10), center + Vector2(-9, 0)])
		draw_colored_polygon(diamond, SHIELD_COLOR)
		draw_polyline(diamond + PackedVector2Array([diamond[0]]), Color.BLACK, 1.5)
	y += 30
	var phase := "enemy turn" if game.is_enemy_phase_pending() else "move %d/%d" % [s.history.turn_step + 1, game.state.history.turn_length()]
	DrawUtil.text(self, font, Vector2(0, y), "Turn %d, %s      Enemies left: %d" % [s.history.turn_count + 1, phase, s.enemies.size()], 14)

	y += 32
	DrawUtil.text(self, font, Vector2(0, y), "Last moves", 16)
	y += 10
	var shown := mini(HISTORY_SHOWN, s.history.moves.size())
	for i in shown:
		var made := s.history.moves[s.history.moves.size() - shown + i]
		var newest := i == shown - 1
		var color := DrawUtil.INK if newest else DrawUtil.MUTED
		DrawUtil.move_glyph(self, Vector2(12 + i * 28, y + 14), made, 20, color, 3.0 if newest else 2.0)
	if shown == 0:
		DrawUtil.text(self, font, Vector2(0, y + 18), "none yet", 13, DrawUtil.MUTED)

	y += 54
	DrawUtil.text(self, font, Vector2(0, y), "Next move", 16)
	y += 8
	# With only a few moves every one gets a line; with many, only those that
	# would fire something (the board shows where each one leads).
	# The block keeps its height while the list changes, so nothing below jumps.
	var block_top := y
	var reserved := clampi(s.move_offsets().size(), 1, MAX_PREVIEW_LINES)
	var listed: Array = previews
	if previews.size() > MAX_PREVIEW_LINES:
		listed = previews.filter(func(p: Dictionary) -> bool: return p.valid and not p.hits.is_empty())
	for i in mini(listed.size(), MAX_PREVIEW_LINES):
		y += 22
		DrawUtil.move_glyph(self, Vector2(10, y - 5), listed[i].offset, 16, DrawUtil.INK, 2.0)
		_draw_preview_line(listed[i], Vector2(28, y), font)
	if listed.is_empty():
		y += 22
		DrawUtil.text(self, font, Vector2(0, y), "-" if previews.is_empty() else "no move fires an ability", 13, DrawUtil.MUTED)
	elif listed.size() > MAX_PREVIEW_LINES:
		# Beside the heading, so the block keeps its height.
		DrawUtil.text(self, font, Vector2(96, block_top - 8), "(%d more fire)" % (listed.size() - MAX_PREVIEW_LINES), 12, DrawUtil.MUTED)
	y = block_top + 22.0 * reserved

	y += 34
	DrawUtil.text(self, font, Vector2(0, y), "Legend", 16)
	y += 8
	var column := 0
	# Only what is in this room: with many enemy and tile types the full list
	# would not fit.
	var entries: Array = [[s.player_color, "You (health)", Art.PLAYER]]
	var shown_enemies: Array[EnemyDef] = []
	for unit in s.enemies:
		if unit.is_alive() and unit.def != null and not shown_enemies.has(unit.def):
			shown_enemies.append(unit.def)
	for enemy in game.content.enemies:
		if shown_enemies.has(enemy):
			entries.append([enemy.color, "%s (%d hp)" % [enemy.display_name, enemy.max_health], Art.ENEMIES.get(enemy.id)])
	var shown_tiles := {}
	for tile in s.tiles:
		shown_tiles[tile] = true
	for tile in game.content.tiles:
		if tile.id != &"floor" and shown_tiles.has(tile):
			entries.append([tile.color, tile.display_name, tile])
	for entry in entries:
		# A long name takes a whole row.
		var wide := font.get_string_size(entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > LEGEND_COLUMN - 24.0
		if wide and column == 1:
			column = 0
		var x := column * LEGEND_COLUMN
		if column == 0:
			y += 22
		var swatch := Rect2(x, y - 12, 14, 14)
		if art and entry[2] is TileDef:
			Art.draw_tile(self, entry[2], swatch)
		elif art and entry[2] is Texture2D:
			draw_texture_rect(entry[2], swatch, false)
		else:
			draw_rect(swatch, entry[0])
		draw_rect(swatch, Color.BLACK, false, 1.0)
		DrawUtil.text(self, font, Vector2(x + 20, y), entry[1], 13)
		column = 0 if wide else (column + 1) % 2
	y += 20
	DrawUtil.text(self, font, Vector2(0, y), "Pale enemy = idle.  Yellow frame = stunned.", 11, DrawUtil.MUTED)
	y += 15
	DrawUtil.text(self, font, Vector2(0, y), "Tinted tiles = attack lands next step. Hover: who.", 11, DrawUtil.MUTED)

	y += 32
	DrawUtil.text(self, font, Vector2(0, y), "Log", 16)
	for line in log_lines:
		y += 18
		DrawUtil.text(self, font, Vector2(0, y), line, 12, DrawUtil.MUTED)

	DrawUtil.text(self, font, Vector2(0, size.y - 54), "Ctrl+D: sandbox (%s)" % sandbox_note, 12, DrawUtil.MUTED)
	DrawUtil.text(self, font, Vector2(0, size.y - 38), move_hint, 12, DrawUtil.MUTED)
	DrawUtil.text(self, font, Vector2(0, size.y - 22), "Click a tile: move    F / 1-3: use item    R: new run", 12, DrawUtil.MUTED)
	DrawUtil.text(self, font, Vector2(0, size.y - 6), "P: show enemy phase (%s)    T: art (%s)" % ["on" if show_enemy_phase else "off", "on" if art else "off"], 12, DrawUtil.MUTED)


func _draw_right_aligned(font: Font, baseline: float, string: String, font_size: int) -> void:
	var width := font.get_string_size(string, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	DrawUtil.text(self, font, Vector2(size.x - width, baseline), string, font_size, DrawUtil.MUTED)


func _draw_preview_line(preview: Dictionary, pos: Vector2, font: Font) -> void:
	if not preview.valid:
		DrawUtil.text(self, font, pos, "blocked", 13, DrawUtil.MUTED)
		return
	if preview.hits.is_empty():
		var note := "nothing" if preview.ends_turn else "turn continues"
		DrawUtil.text(self, font, pos, note, 13, DrawUtil.MUTED)
		return
	var x := pos.x
	for hit in preview.hits:
		var ability: AbilityDef = hit.ability
		draw_rect(Rect2(x, pos.y - 11, 12, 12), ability.color)
		DrawUtil.text(self, font, Vector2(x + 16, pos.y), ability.display_name, 14)
		x += 24 + font.get_string_size(ability.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x

class_name SidePanel
extends Control
## Status column: health, recent moves, what each next move would trigger,
## a legend generated from the tile and enemy data, and a short event log.

const HISTORY_SHOWN := 8
## Four lines, as for the four steps: the column is laid out for that height.
const MAX_PREVIEW_LINES := 4
const SHIELD_COLOR := Color(0.55, 0.75, 0.95)

var game: Game
## Results of Game.preview_offset() for every move the player could make.
var previews: Array = []
## The keys that move, e.g. "Arrows / WASD: step    Space: stay".
var move_hint := "Arrows / WASD: move"
var log_lines: Array[String] = []
var show_enemy_phase := true
## State of the sandbox, e.g. "edited design, fog off".
var sandbox_note := ""
## Items drawn last frame: [{rect, item}], for clicks (usable ones) and
## tooltips.
var _item_rects: Array = []

## An active item or consumable was clicked.
signal item_clicked(item: ItemDef)


func bind(new_game: Game) -> void:
	game = new_game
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
		room += "/%d" % run.rooms_per_run
	DrawUtil.text(self, font, Vector2(0, y), "Health", 18)
	for i in s.player.max_hp:
		var pip := Rect2(74 + i * 24, y - 15, 18, 18)
		if i < s.player.hp:
			draw_rect(pip, s.player_color)
		draw_rect(pip, Color.BLACK, false, 1.5)
	# Shield points follow the health pips, as outlined diamonds. When they
	# would run into the room number, one diamond with the count instead.
	var room_left := size.x
	var shield_left := 74.0 + s.player.max_hp * 24
	var shields_shown := s.player.shield
	if shield_left + s.player.shield * 24 > room_left:
		shields_shown = mini(1, s.player.shield)
		DrawUtil.text(self, font, Vector2(shield_left + 22, y), "x%d" % s.player.shield, 15)
	for i in shields_shown:
		var center := Vector2(shield_left + i * 24 + 9, y - 6)
		var diamond := PackedVector2Array([center + Vector2(0, -10), center + Vector2(9, 0), center + Vector2(0, 10), center + Vector2(-9, 0)])
		draw_colored_polygon(diamond, SHIELD_COLOR)
		draw_polyline(diamond + PackedVector2Array([diamond[0]]), Color.BLACK, 1.5)
	y += 24
	_item_rects.clear()
	y = _draw_item_row(Vector2(0, y), "Passive", game.run.items_of(ItemDef.Kind.PASSIVE), false, font) + 20
	y = _draw_item_row(Vector2(0, y), "Active (F)", game.run.items_of(ItemDef.Kind.ACTIVE), false, font) + 20
	y = _draw_item_row(Vector2(0, y), "Use (1-%d)" % maxi(1, s.rules.consumable_slots), game.run.items_of(ItemDef.Kind.CONSUMABLE), true, font) + 26
	for weapon_id in s.ammo_max:
		y = _draw_ammo(s, weapon_id, y, font)
	var per_turn := maxi(1, s.turn_moves)
	var phase := "enemy turn" if game.is_enemy_phase_pending() else "move %d/%d" % [s.turn_step + 1, per_turn]
	DrawUtil.text(self, font, Vector2(0, y), "%s, turn %d, %s    Enemies: %d" % [room, s.turn_count + 1, phase, s.enemies.size()], 14)

	y += 32
	DrawUtil.text(self, font, Vector2(0, y), "Last moves", 16)
	y += 10
	var shown := mini(HISTORY_SHOWN, s.history.size())
	for i in shown:
		var made := s.history[s.history.size() - shown + i]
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
	var entries: Array = [[s.player_color, "You (health)"]]
	for enemy in game.enemy_types:
		entries.append([enemy.color, "%s (%d hp)" % [enemy.display_name, enemy.max_health]])
	for tile in game.tile_types:
		if tile.id != &"floor":
			entries.append([tile.color, tile.display_name])
	for entry in entries:
		var x := column * 140.0
		if column == 0:
			y += 22
		draw_rect(Rect2(x, y - 12, 14, 14), entry[0])
		draw_rect(Rect2(x, y - 12, 14, 14), Color.BLACK, false, 1.0)
		DrawUtil.text(self, font, Vector2(x + 20, y), entry[1], 13)
		column = (column + 1) % 2
	y += 20
	DrawUtil.text(self, font, Vector2(0, y), "Pale enemy = idle.  Yellow frame = stunned.", 11, DrawUtil.MUTED)
	if not s.ammo_max.is_empty():
		y += 15
		DrawUtil.text(self, font, Vector2(0, y), "Small knife = knives stuck in it / on the ground.", 11, DrawUtil.MUTED)
	y += 15
	DrawUtil.text(self, font, Vector2(0, y), "Red crossed tiles = attack lands next step.", 11, DrawUtil.MUTED)

	y += 32
	DrawUtil.text(self, font, Vector2(0, y), "Log", 16)
	# The newest lines that fit above the key hints at the bottom.
	var room_for := maxi(0, floori((size.y - 54 - 14 - y) / 18.0))
	for line in log_lines.slice(maxi(0, log_lines.size() - room_for)):
		y += 18
		DrawUtil.text(self, font, Vector2(0, y), line, 12, DrawUtil.MUTED)

	DrawUtil.text(self, font, Vector2(0, size.y - 54), "Ctrl+D: sandbox (%s)" % sandbox_note, 12, DrawUtil.MUTED)
	DrawUtil.text(self, font, Vector2(0, size.y - 38), move_hint, 12, DrawUtil.MUTED)
	DrawUtil.text(self, font, Vector2(0, size.y - 22), "Click a tile: move    F / 1-3 / click: use item    R: new run", 12, DrawUtil.MUTED)
	DrawUtil.text(self, font, Vector2(0, size.y - 6), "P: show enemy phase (%s)" % ("on" if show_enemy_phase else "off"), 12, DrawUtil.MUTED)


## One knife per unit of the pool; used ones (thrown, stuck in an enemy,
## lying on the ground) are greyed out and fainter.
func _draw_ammo(s: GameState, weapon_id: StringName, y: float, font: Font) -> float:
	DrawUtil.text(self, font, Vector2(0, y), s.ammo_name(weapon_id), 18)
	var total := maxi(int(s.ammo_max[weapon_id]), s.ammo_in_hand(weapon_id))
	var in_hand := s.ammo_in_hand(weapon_id)
	for i in total:
		var available := i < in_hand
		DrawUtil.knife(self, Vector2(84 + i * 20, y - 7), 26.0, 1.0 if available else 0.35, not available)
	return y + 30


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	for entry in _item_rects:
		if entry.rect.has_point(click.position) and entry.item.is_usable():
			item_clicked.emit(entry.item)
			accept_event()
			return


## One line of the inventory: a heading, then each item as a colour box
## framed in its rarity colour and its name. Usable items show whether they
## are ready and can be clicked; `numbered` puts the slot key in front.
## When the names do not fit on the line, only the boxes are drawn (with a
## status such as the Walking Stick's count beside its box), wrapping if
## needed; hovering over an item shows its name and what it does.
## Returns the y of the last line.
func _draw_item_row(pos: Vector2, heading: String, items: Array[ItemDef], numbered: bool, font: Font) -> float:
	DrawUtil.text(self, font, pos, heading + ":", 13)
	var left_edge := pos.x + 84
	var x := left_edge
	if items.is_empty():
		DrawUtil.text(self, font, Vector2(x, pos.y), "none", 13, DrawUtil.MUTED)
		return pos.y
	var labels: Array[String] = []
	var notes: Array[String] = []
	var total := 0.0
	for i in items.size():
		var item := items[i]
		var note := ""
		var left := game.state.cooldown_left(item)
		if left > 0:
			note = str(left)
		for effect in item.effects:
			if effect != null and effect.status_text(game.state, item) != "":
				note = effect.status_text(game.state, item)
		var label := item.display_name
		if numbered:
			label = "%d %s" % [i + 1, label]
		if note != "":
			label += " (%s)" % note
		labels.append(label)
		notes.append(note)
		total += 28 + font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var compact := left_edge + total - 12 > size.x
	for i in items.size():
		var item := items[i]
		var usable := item.is_usable()
		var ink := DrawUtil.INK if (game.can_use_item(item) or not usable) else DrawUtil.MUTED
		var text := labels[i]
		if compact:
			text = notes[i]
			if numbered:
				text = ("%d %s" % [i + 1, text]).strip_edges()
		var width := 18.0
		if text != "":
			width += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12 if compact else 13).x + (10 if compact else 10)
		if x > left_edge and x + width - 8 > size.x:
			x = left_edge
			pos.y += 18
		var start := x
		draw_rect(Rect2(x, pos.y - 11, 12, 12), item.color)
		draw_rect(Rect2(x, pos.y - 11, 12, 12), game.rarity_color(item.rarity), false, 2.0)
		if text != "":
			DrawUtil.text(self, font, Vector2(x + 16, pos.y), text, 12 if compact else 13, ink)
		x += width
		_item_rects.append({"rect": Rect2(start - 2, pos.y - 15, x - start - 4, 20), "item": item})
	return pos.y


## Hovering over an item: its name and what it does.
func _get_tooltip(at_position: Vector2) -> String:
	for entry in _item_rects:
		if entry.rect.has_point(at_position):
			var item: ItemDef = entry.item
			return "%s (%s)\n%s" % [item.display_name, item.tags(), item.describe()]
	return ""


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

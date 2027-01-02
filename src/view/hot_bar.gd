class_name HotBar
extends Control
## Bar under the board with everything the player carries: passive items,
## the active item (F) and the consumables (1-3), each in its own slot, and
## the weapons. Empty slots show how many there are. Hovering a slot shows
## the item's card; clicking an active item or consumable uses it.

const HEIGHT := 92.0
const SLOT := 50.0
const SMALL_SLOT := 36.0
const WEAPON_SLOT := Vector2(112, 44)
const GAP := 8.0
const GROUP_GAP := 22.0
const LABEL_HEIGHT := 18.0
const BACK := Color(0.12, 0.12, 0.15)
const SLOT_FACE := Color(0.2, 0.2, 0.25)
const LABEL := Color(0.63, 0.63, 0.67)
const EMPTY_LINE := Color(0.38, 0.38, 0.44)
const COOLDOWN_SHADE := Color(0.06, 0.06, 0.08, 0.66)

## An active item or consumable was clicked.
signal item_clicked(item: ItemDef)

var game: Game
## Slots drawn last frame: [{rect, item: ItemDef or null, weapon: WeaponDef or null}].
var _slots: Array = []


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	# Any text turns Godot's tooltips on; _get_tooltip decides per slot.
	tooltip_text = " "


func bind(new_game: Game) -> void:
	game = new_game
	queue_redraw()


## The slot rectangle of `item` (the first one), for tests and clicks.
func slot_rect(item: ItemDef) -> Rect2:
	for slot: Dictionary in _slots:
		if slot.item == item:
			return slot.rect
	return Rect2()


func _draw() -> void:
	_slots.clear()
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_line(Vector2(0, 1.5), Vector2(size.x, 1.5), Color.BLACK, 3.0)
	if game == null:
		return
	var s := game.state
	var passives := game.run.items_of(ItemDef.Kind.PASSIVE)
	var actives := game.run.items_of(ItemDef.Kind.ACTIVE)
	var consumables := game.run.items_of(ItemDef.Kind.CONSUMABLE)
	var active_slots := maxi(s.rules.active_item_slots, actives.size())
	var use_slots := maxi(s.rules.consumable_slots, consumables.size())
	var weapon_slots := maxi(maxi(1, s.loadout.max_weapons), s.loadout.weapons.size())

	var passive_width := maxf(SMALL_SLOT, passives.size() * (SMALL_SLOT + GAP) - GAP)
	var use_width := (active_slots + use_slots) * (SLOT + GAP) - GAP + (GAP if active_slots > 0 and use_slots > 0 else 0.0)
	var weapon_width := weapon_slots * (WEAPON_SLOT.x + GAP) - GAP
	var total := passive_width + use_width + weapon_width + GROUP_GAP * 2.0
	var x := maxf(12.0, floorf((size.x - total) * 0.5))
	var font := get_theme_default_font()
	var top := 14.0

	# Passive items: small, one slot each.
	_label(font, Vector2(x, top + 10), "PASSIVE")
	if passives.is_empty():
		_empty(Rect2(x, top + LABEL_HEIGHT + (SLOT - SMALL_SLOT) * 0.5, SMALL_SLOT, SMALL_SLOT), "")
	for i in passives.size():
		_item_slot(Rect2(x + i * (SMALL_SLOT + GAP), top + LABEL_HEIGHT + (SLOT - SMALL_SLOT) * 0.5, SMALL_SLOT, SMALL_SLOT), passives[i], "", font)
	x += passive_width + GROUP_GAP

	# Active item (F) and consumables (1, 2, 3).
	_label(font, Vector2(x, top + 10), "ACTIVE  ·  USE")
	for i in active_slots:
		var rect := Rect2(x, top + LABEL_HEIGHT, SLOT, SLOT)
		var key := "F" if i == 0 else ""
		if i < actives.size():
			_item_slot(rect, actives[i], key, font)
		else:
			_empty(rect, key)
		x += SLOT + GAP
	if active_slots > 0:
		x += GAP
	for i in use_slots:
		var rect := Rect2(x, top + LABEL_HEIGHT, SLOT, SLOT)
		var key := str(i + 1) if i < 9 else ""
		if i < consumables.size():
			_item_slot(rect, consumables[i], key, font)
		else:
			_empty(rect, key)
		x += SLOT + GAP
	x += GROUP_GAP - GAP

	# Weapons, with their moves on hover.
	_label(font, Vector2(x, top + 10), "WEAPONS  %d / %d" % [s.loadout.weapons.size(), maxi(1, s.loadout.max_weapons)])
	for i in weapon_slots:
		var rect := Rect2(Vector2(x, top + LABEL_HEIGHT + (SLOT - WEAPON_SLOT.y) * 0.5), WEAPON_SLOT)
		if i < s.loadout.weapons.size():
			_weapon_slot(rect, s.loadout.weapons[i], font)
		else:
			_empty(rect, "")
		x += WEAPON_SLOT.x + GAP


func _label(font: Font, pos: Vector2, text: String) -> void:
	DrawUtil.text(self, font, pos, text, 11, LABEL)


func _empty(rect: Rect2, key: String) -> void:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], EMPTY_LINE, 2.0, 5.0)
	if key != "":
		_key(rect, key, true)


func _item_slot(rect: Rect2, item: ItemDef, key: String, font: Font) -> void:
	_slots.append({"rect": rect, "item": item, "weapon": null})
	draw_rect(rect, SLOT_FACE)
	var inner := rect.grow(-rect.size.x * 0.2)
	DrawUtil.item_tile(self, inner, item.color, ItemDef.kind_id(item.kind))
	var left := game.state.cooldown_left(item)
	if left > 0 and item.cooldown > 0:
		_cooldown(rect, float(left) / item.cooldown)
		DrawUtil.text_centered(self, font, rect, str(left), 18, Color.WHITE)
	elif item.is_usable() and not game.can_use_item(item):
		draw_rect(rect, Color(BACK, 0.55))
	draw_rect(rect, game.content.rarity_color(item.rarity), false, 2.5)
	if key != "":
		_key(rect, key, false)


func _weapon_slot(rect: Rect2, weapon: WeaponDef, font: Font) -> void:
	_slots.append({"rect": rect, "item": null, "weapon": weapon})
	draw_rect(rect, SLOT_FACE)
	var tile := Rect2(rect.position + Vector2(7, 7), Vector2(rect.size.y - 14, rect.size.y - 14))
	DrawUtil.item_tile(self, tile, weapon.color(), &"weapon")
	var text_x := tile.end.x + 8
	var width := rect.end.x - text_x - 6
	draw_string(font, Vector2(text_x, rect.position.y + 19), weapon.display_name, HORIZONTAL_ALIGNMENT_LEFT, width, 14, Color(0.94, 0.94, 0.96))
	draw_string(font, Vector2(text_x, rect.position.y + 35), "%d moves" % weapon.abilities.size(), HORIZONTAL_ALIGNMENT_LEFT, width, 11, LABEL)
	draw_rect(rect, game.content.rarity_color(weapon.rarity), false, 2.5)


## Shade over the part of the cooldown still to wait, like a clock running
## down from twelve.
func _cooldown(rect: Rect2, fraction: float) -> void:
	var c := rect.get_center()
	var r := rect.size.length() * 0.5
	var points := PackedVector2Array([c])
	var steps := maxi(2, int(32 * fraction))
	for i in steps + 1:
		var angle := -PI * 0.5 + TAU * fraction * i / steps
		var p := c + Vector2(cos(angle), sin(angle)) * r
		points.append(Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y)))
	draw_colored_polygon(points, COOLDOWN_SHADE)


func _key(rect: Rect2, key: String, faded: bool) -> void:
	var badge := Rect2(rect.position - Vector2(7, 7), Vector2(18, 18))
	draw_rect(badge, Color(0.95, 0.95, 0.97, 0.5 if faded else 1.0))
	DrawUtil.text_centered(self, get_theme_default_font(), badge, key, 11, BACK)


func _slot_at(point: Vector2) -> Dictionary:
	for slot: Dictionary in _slots:
		if slot.rect.has_point(point):
			return slot
	return {}


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var slot := _slot_at(click.position)
	if not slot.is_empty() and slot.item != null and slot.item.is_usable():
		item_clicked.emit(slot.item)
		accept_event()


func _get_tooltip(at_position: Vector2) -> String:
	return str(_slots.find(_slot_at(at_position))) if not _slot_at(at_position).is_empty() else ""


func _make_custom_tooltip(for_text: String) -> Object:
	var index := for_text.to_int() if for_text.is_valid_int() else -1
	if index < 0 or index >= _slots.size() or game == null:
		return null
	var slot: Dictionary = _slots[index]
	var card := ItemCard.for_item(slot.item, game) if slot.item != null else ItemCard.for_weapon(slot.weapon, game)
	# The tooltip popup sizes itself to its content.
	var holder := Control.new()
	holder.custom_minimum_size = ItemCard.SIZE
	holder.add_child(card)
	return holder

class_name ItemCard
extends Control
## One reward, item or weapon as a card of fixed size: colour box with a kind
## sign, rarity band, name, kind and description. Long text is cut off; the
## card never grows, so a row of cards stays even. Used by the choice overlay
## and as the tooltip of the hotbar.

const SIZE := Vector2(170, 250)
const ART_HEIGHT := 70.0
const BAND_HEIGHT := 18.0
const PAD := 10.0
const DESCRIPTION_LINES := 4
const FACE := Color(0.985, 0.985, 0.99)
const NO_RARITY := Color(0.55, 0.55, 0.6)
const KIND_TEXT := {
	&"item_passive": "Item · Passive",
	&"item_active": "Item · Active",
	&"item_consumable": "Item · Consumable",
	&"weapon": "Weapon",
	&"ability": "New ability",
	&"upgrade": "Upgrade",
	&"heal": "Heal",
}

signal pressed

var title := ""
var kind: StringName = &"other"
var description := ""
## Display name of the rarity, empty for none.
var rarity_name := ""
var rarity_color := NO_RARITY
var color := Color(0.7, 0.7, 0.72)
## Key shown in the corner, e.g. "1". Empty for none.
var key_text := ""
## Glows (the rarest tier).
var glow := false
## Reacts to the mouse (lifts on hover, emits `pressed`).
var clickable := true
var _hovered := false


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_entered.connect(func() -> void:
		_hovered = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hovered = false
		queue_redraw())


## A card for an option of a choice.
static func for_option(option: ChoiceOption, game: Game, key: String) -> ItemCard:
	var card := ItemCard.new()
	card.title = option.get_label(game.state)
	card.kind = option.get_kind()
	card.description = option.get_description(game.state)
	if card.kind == &"weapon":
		card.description = "Moves: " + card.description
	card.color = option.get_color(game.state)
	card.key_text = key
	card._set_rarity(game, option.get_rarity())
	return card


## A card that only shows an item (tooltip).
static func for_item(item: ItemDef, game: Game) -> ItemCard:
	var card := ItemCard.new()
	card.title = item.display_name
	card.kind = ItemDef.kind_id(item.kind)
	card.description = item.describe()
	card.color = item.color
	card.clickable = false
	card._set_rarity(game, item.rarity)
	return card


static func for_weapon(weapon: WeaponDef, game: Game) -> ItemCard:
	var card := ItemCard.new()
	card.title = weapon.display_name
	card.kind = &"weapon"
	card.description = "Moves: %s" % weapon.describe()
	card.color = weapon.color()
	card.clickable = false
	card._set_rarity(game, weapon.rarity)
	return card


func _set_rarity(game: Game, id: StringName) -> void:
	var rarity := game.rarity_by_id(id) if id != &"" else null
	if rarity == null:
		return
	rarity_name = rarity.display_name
	rarity_color = rarity.color
	glow = not game.rarities.is_empty() and game.rarities[-1] == rarity


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if clickable and click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()


func _draw() -> void:
	var font := get_theme_default_font()
	var lift := Vector2(0, -4) if clickable and _hovered else Vector2.ZERO
	var card := Rect2(lift, SIZE)
	if glow:
		for i in 4:
			draw_rect(card.grow(3.0 + i * 3.0), Color(rarity_color, 0.22 - i * 0.05), false, 3.0)
	draw_rect(card, FACE)
	var art := Rect2(lift, Vector2(SIZE.x, ART_HEIGHT))
	draw_rect(art, rarity_color.lerp(Color.WHITE, 0.78))
	DrawUtil.item_tile(self, Rect2(art.get_center() - Vector2(23, 23), Vector2(46, 46)), color, kind)
	var y := ART_HEIGHT
	if rarity_name != "":
		draw_rect(Rect2(lift + Vector2(0, y), Vector2(SIZE.x, BAND_HEIGHT)), rarity_color)
		DrawUtil.text(self, font, lift + Vector2(PAD, y + 13), rarity_name.to_upper(), 11, DrawUtil.INK)
		y += BAND_HEIGHT
	var width := SIZE.x - PAD * 2.0
	var name_size := 15
	while name_size > 11 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > width:
		name_size -= 1
	draw_string(font, lift + Vector2(PAD, y + 22), title, HORIZONTAL_ALIGNMENT_LEFT, width, name_size, DrawUtil.INK, TextServer.JUSTIFICATION_NONE)
	DrawUtil.text(self, font, lift + Vector2(PAD, y + 38), KIND_TEXT.get(kind, ""), 11, DrawUtil.MUTED)
	var lines := DESCRIPTION_LINES + (0 if rarity_name != "" else 1)
	font.draw_multiline_string(get_canvas_item(), lift + Vector2(PAD, y + 58), description, HORIZONTAL_ALIGNMENT_LEFT, width, 12, lines, DrawUtil.INK)
	if key_text != "":
		var badge := Rect2(lift + SIZE - Vector2(PAD + 22, PAD + 20), Vector2(22, 20))
		draw_rect(badge, DrawUtil.INK)
		DrawUtil.text_centered(self, font, badge, key_text, 12, Color.WHITE)
	draw_rect(card, rarity_color, false, 3.0)

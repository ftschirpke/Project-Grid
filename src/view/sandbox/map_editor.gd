class_name MapEditor
extends HBoxContainer
## Sandbox tab for the room: a palette of every tile type, every enemy type
## and the player start, the room size, and the canvas to paint on.

signal changed

const GENERATED_ROOM_NUMBER := 1

var design: Design
var config: GameConfig
var _canvas: MapCanvas
var _palette: VBoxContainer
var _width: SpinBox
var _height: SpinBox
var _brushes := ButtonGroup.new()
var _generated: CheckBox
var _generate: Button
var _seeds := RandomNumberGenerator.new()


func _init() -> void:
	add_theme_constant_override("separation", 24)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 230
	side.add_theme_constant_override("separation", 8)
	add_child(side)

	side.add_child(Ui.heading("Room size"))
	var size_row := HBoxContainer.new()
	_width = _size_box()
	_height = _size_box()
	size_row.add_child(_width)
	var by := Label.new()
	by.text = "x"
	size_row.add_child(by)
	size_row.add_child(_height)
	side.add_child(size_row)
	side.add_child(Ui.note("Grows and shrinks at the right and bottom edge.", 0))

	_generated = Ui.check("Play generated rooms", false, _on_generated_toggled)
	side.add_child(_generated)
	_generate = Ui.button("Generate", _generate_room)
	side.add_child(_generate)
	side.add_child(Ui.note("Generate fills the canvas with a new room.\nAn edited canvas is played instead of generated rooms.", 0))
	_seeds.randomize()

	side.add_child(Ui.heading("Brush"))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	_palette = VBoxContainer.new()
	_palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_palette)
	side.add_child(Ui.note("Left mouse button paints the brush.\nRight mouse button paints floor.\nPaint a tile over an enemy to remove it.", 0))

	_canvas = MapCanvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.painted.connect(_on_painted)
	add_child(_canvas)


func bind(new_design: Design, base: GameConfig = null) -> void:
	design = new_design
	config = base
	_canvas.design = design
	_show_size()
	var has_source := _has_room_source()
	_generated.disabled = not has_source
	_generate.disabled = not has_source
	_generated.set_pressed_no_signal(has_source and design.generated_rooms)
	_build_palette()
	_canvas.queue_redraw()


func _has_room_source() -> bool:
	return config != null and config.room_source != null


func _show_size() -> void:
	_width.set_value_no_signal(design.width())
	_height.set_value_no_signal(design.height())


func _play_canvas() -> void:
	design.generated_rooms = false
	_generated.set_pressed_no_signal(false)


func _on_generated_toggled(on: bool) -> void:
	design.generated_rooms = on
	changed.emit()


func _on_painted() -> void:
	_play_canvas()
	changed.emit()


func _generate_room() -> void:
	if not _has_room_source():
		return
	var context := RoomContext.new()
	context.run_seed = _seeds.randi()
	context.room_number = GENERATED_ROOM_NUMBER
	context.is_last_room = false
	context.tile_types = design.tiles
	context.enemy_types = design.enemies
	context.config = design.make_config(config)
	var text: String = config.room_source.make_room(context)
	if RoomLoader.parse_rows(text).is_empty() or config.room_source.last_used_fallback:
		push_warning("Sandbox: the room source generated no room from this design")
		return
	design.set_room_text(text)
	_show_size()
	_play_canvas()
	_canvas.queue_redraw()
	changed.emit()


func _build_palette() -> void:
	Ui.clear(_palette)
	var first: Button = null
	for tile in design.tiles:
		var button := _brush_button(tile.symbol, tile.display_name, tile.color)
		if first == null or tile.symbol == _canvas.brush:
			first = button
	_palette.add_child(HSeparator.new())
	for enemy in design.enemies:
		var button := _brush_button(enemy.symbol, enemy.display_name, enemy.color)
		if enemy.symbol == _canvas.brush:
			first = button
	_palette.add_child(HSeparator.new())
	var start := _brush_button(design.player_symbol, "Player start", design.player.color)
	if design.player_symbol == _canvas.brush:
		first = start
	if first != null:
		first.button_pressed = true


func _brush_button(symbol: String, title: String, color: Color) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.button_group = _brushes
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.icon = _swatch(color)
	button.toggled.connect(func(on: bool) -> void:
		if on:
			_canvas.brush = symbol)
	_palette.add_child(button)
	return button


func _swatch(color: Color) -> Texture2D:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.fill_rect(Rect2i(1, 1, 14, 14), color)
	return ImageTexture.create_from_image(image)


func _size_box() -> SpinBox:
	var box := SpinBox.new()
	box.min_value = Design.MIN_SIZE
	box.max_value = Design.MAX_SIZE
	box.value_changed.connect(_on_size_changed)
	return box


func _on_size_changed(_value: float) -> void:
	design.resize(int(_width.value), int(_height.value))
	_play_canvas()
	_canvas.queue_redraw()
	changed.emit()

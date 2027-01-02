extends Control
## Presentation and input. Builds the UI, forwards key presses to the rules
## layer (Game) and redraws from its state. Holds no game rules.

const LOG_LINES := 8
const BACKGROUND := Color(0.95, 0.95, 0.96)
## Enemy phase display: pause after the player's last move, then hold the
## result briefly before input is accepted again.
const ENEMY_PHASE_DELAY := 0.35
const ENEMY_PHASE_HOLD := 0.25
const KEYS_SECTION := "move_keys"
## Choice cards: space between them and how many fit in one row.
const CARD_GAP := 16
const CARDS_PER_ROW := 5
const GENERATED_ROOMS_NOTE := "generated"
const FIXED_ROOM_NOTE := "fixed room"
const FALLBACK_ROOM_NOTE := "fallback room"
## Key (by its position on a US keyboard) -> the move it makes, as a grid
## offset (y down). Every other move is made by clicking its tile on the
## board. Can be replaced in settings.cfg, see _load_settings().
const DEFAULT_MOVE_KEYS := {
	KEY_UP: Vector2i(0, -1), KEY_W: Vector2i(0, -1),
	KEY_RIGHT: Vector2i(1, 0), KEY_D: Vector2i(1, 0),
	KEY_DOWN: Vector2i(0, 1), KEY_S: Vector2i(0, 1),
	KEY_LEFT: Vector2i(-1, 0), KEY_A: Vector2i(-1, 0),
	KEY_SPACE: Vector2i.ZERO,
	KEY_Q: Vector2i(-1, -1), KEY_E: Vector2i(1, -1),
	KEY_Z: Vector2i(-1, 1), KEY_C: Vector2i(1, 1),
}
## The shipped game: the defaults the sandbox starts from and resets to.
@export var config: GameConfig

## Everything the game's own code writes goes into this git-ignored folder
## inside the project. (Godot itself still keeps logs and caches in its user
## data folder.)
var settings_path := "res://local/settings.cfg"
var design_path := "res://local/sandbox_design.tres"

var game: Game
## What is actually played: the defaults, or the sandbox edits saved in
## design_path. Edited in the sandbox layer (Ctrl+D).
var _design: Design
var _sandbox: SandboxLayer
## The saved design differs from the defaults.
var _design_edited := false
## Edits made since the layer was opened: save them, restart the room.
var _design_dirty := false
var _aids_dirty := false
var _move_indicator: MoveIndicator
var _board: BoardView
var _abilities: AbilityPanel
var _side: SidePanel
var _hotbar: HotBar
var _choice_layer: Control
var _choice_title: Label
var _choice_cards: HFlowContainer
var _shown_choice: Choice
var _log: Array[String] = []
## Show the enemy phase as a separate beat (toggle with P).
var _show_enemy_phase := true
## Input is ignored while the enemy phase plays.
var _busy := false
var _move_keys: Dictionary = {}


func _ready() -> void:
	if config == null:
		config = load("res://data/game.tres")
	_build_ui()
	_load_settings()
	_design = Design.load_saved(design_path, config)
	_design_edited = _design != null
	if _design == null:
		_set_aside_unusable_design()
		_design = Design.from_defaults(config)
	_start_game()


## A saved design that could not be loaded is kept under another name, so the
## next save does not destroy it.
func _set_aside_unusable_design() -> void:
	if not FileAccess.file_exists(design_path):
		return
	var kept := "%s.unusable.tres" % design_path.get_basename()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(design_path), ProjectSettings.globalize_path(kept))
	push_warning("Sandbox: the saved design could not be loaded and was kept as %s" % kept)


## Starts the room from the current design with a fresh Game.
func _start_game() -> void:
	var room_text := "" if _plays_generated_rooms() else _design.room_text()
	game = _design.make_game(config, room_text)
	game.pause_before_enemies = _show_enemy_phase
	_log.clear()
	_shown_choice = null
	_bind_state()


func _plays_generated_rooms() -> bool:
	return _design.generated_rooms and config.room_source != null


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := Ui.margin(20)
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)

	_abilities = AbilityPanel.new()
	_abilities.custom_minimum_size = Vector2(250, 0)
	row.add_child(_abilities)

	# The board, with the hotbar of items and weapons under it.
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 10)
	row.add_child(middle)
	_move_indicator = MoveIndicator.new()
	middle.add_child(_move_indicator)
	_board = BoardView.new()
	_move_indicator.board = _board
	_board.resized.connect(_move_indicator.queue_redraw)
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board.move_requested.connect(_move)
	middle.add_child(_board)
	_hotbar = HotBar.new()
	_hotbar.item_clicked.connect(_use_item)
	middle.add_child(_hotbar)

	_side = SidePanel.new()
	_side.custom_minimum_size = Vector2(290, 0)
	row.add_child(_side)

	# Pick-one-of-N overlay.
	_choice_layer = ColorRect.new()
	(_choice_layer as ColorRect).color = Color(0, 0, 0, 0.45)
	_choice_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice_layer.visible = false
	add_child(_choice_layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice_layer.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	_choice_title = Label.new()
	_choice_title.add_theme_font_size_override("font_size", 24)
	_choice_title.add_theme_color_override("font_color", Color.WHITE)
	_choice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_choice_title)
	_choice_cards = HFlowContainer.new()
	_choice_cards.alignment = FlowContainer.ALIGNMENT_CENTER
	_choice_cards.add_theme_constant_override("h_separation", CARD_GAP)
	_choice_cards.add_theme_constant_override("v_separation", CARD_GAP)
	column.add_child(_choice_cards)
	var hint := Label.new()
	hint.text = "Number keys or click to pick"
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	hint.add_theme_font_size_override("font_size", 13)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)

	# Debug and editing layer, above everything else.
	_sandbox = SandboxLayer.new()
	_sandbox.config = config
	_sandbox.design_changed.connect(func() -> void: _design_dirty = true)
	_sandbox.aids_changed.connect(func() -> void: _aids_dirty = true)
	_sandbox.reset_requested.connect(_reset_design)
	_sandbox.close_requested.connect(_close_sandbox)
	add_child(_sandbox)


# --- Sandbox -----------------------------------------------------------------

func _open_sandbox() -> void:
	_design_dirty = false
	_aids_dirty = false
	_sandbox.bind(_design)
	_sandbox.visible = true


## Keeps the edits and returns to the game. The room restarts if the design
## changed; a testing aid alone applies to the room as it stands.
func _close_sandbox() -> void:
	# A number that was typed but not confirmed with Enter still counts.
	_sandbox.commit_fields()
	get_viewport().gui_release_focus()
	_sandbox.visible = false
	_save_design()
	if _design_dirty:
		_start_game()
	elif _aids_dirty:
		_design.apply_testing_aids(game.config.rules, config.rules)
		game.state.update_vision()
		_refresh()
	_design_dirty = false
	_aids_dirty = false


func _save_design() -> void:
	if not (_design_dirty or _aids_dirty):
		return
	if _design.save(design_path) == OK:
		_design_edited = true
	else:
		push_warning("Sandbox: could not save %s" % design_path)


## Throws the saved design away and goes back to the shipped game.
func _reset_design() -> void:
	if FileAccess.file_exists(design_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(design_path))
	_design = Design.from_defaults(config)
	_design_edited = false
	_sandbox.bind(_design)
	_start_game()
	_design_dirty = false
	_aids_dirty = false


func _notification(what: int) -> void:
	# Closing the window with the layer open must not lose the edits.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _sandbox != null and _sandbox.visible:
		_sandbox.commit_fields()
		_save_design()


func _input(event: InputEvent) -> void:
	# Caught before the UI, so the shortcut also works while a field has focus.
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_D and key.ctrl_pressed:
		if _sandbox.visible:
			_close_sandbox()
		else:
			_open_sandbox()
		get_viewport().set_input_as_handled()


func _restart() -> void:
	game.restart()
	_log.clear()
	_bind_state()


## Uses the item in slot `index` (from 0) of the given kind, if any.
func _use_slot(kind: ItemDef.Kind, index: int) -> void:
	var items := game.run.items_of(kind)
	if index < items.size():
		_use_item(items[index])


func _use_item(item: ItemDef) -> void:
	if _busy:
		return
	var before := game.state
	if not game.use_item(item):
		if game.state.status == GameState.Status.PLAYING:
			_add_log("%s can't be used now" % item.display_name)
			_refresh()
		return
	if game.state != before:
		# The room was restarted: a new state to show.
		_shown_choice = null
		_bind_state()
		_add_log("%s: the room starts over" % item.display_name)
		_refresh()
		return
	_refresh()
	if game.is_enemy_phase_pending():
		_play_enemy_phase()


func _next_room() -> void:
	if _busy or not game.next_room():
		return
	_add_log("Entered room %d" % game.run.room_number)
	_shown_choice = null
	_bind_state()


## Goes back into the won room; the exit or Enter moves on later.
func _keep_exploring() -> void:
	if _busy or not game.keep_exploring():
		return
	_add_log("Back into the room")
	_refresh()


## The GameState object is replaced on restart, so (re)connect to it here.
func _bind_state() -> void:
	game.state.event.connect(_on_event)
	_move_indicator.bind(game)
	_board.bind(game)
	_abilities.bind(game)
	_side.bind(game)
	_hotbar.bind(game)
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _sandbox.visible or key.ctrl_pressed:
		return
	# Move keys are matched by their position on the keyboard, so WASD and
	# Q/E/Z/C sit in the same place on every layout.
	var position_code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if key.keycode == KEY_R:
		_restart()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_next_room()
	elif key.keycode == KEY_X and game.can_keep_exploring():
		_keep_exploring()
	elif key.keycode == KEY_P:
		_toggle_enemy_phase()
	elif key.keycode == KEY_T:
		_toggle_art()
	elif key.keycode >= KEY_1 and key.keycode <= KEY_9:
		# Number keys pick in an open choice, and use a consumable otherwise.
		if game.state.current_choice() != null:
			_choose(key.keycode - KEY_1)
		else:
			_use_slot(ItemDef.Kind.CONSUMABLE, key.keycode - KEY_1)
	elif key.keycode == KEY_F:
		_use_slot(ItemDef.Kind.ACTIVE, 0)
	elif _move_keys.has(position_code):
		_move(_move_keys[position_code])
	else:
		return
	get_viewport().set_input_as_handled()


## Makes the move by `offset` (grid space), from a key or a click on the
## board. Does nothing if the player has no such move.
func _move(offset: Vector2i) -> void:
	if _busy:
		return
	game.try_offset(offset)
	_refresh()
	if game.is_enemy_phase_pending():
		_play_enemy_phase()


## Your moves are on the board; announce the enemies, then let them all act
## at once.
func _play_enemy_phase() -> void:
	_busy = true
	_board.phase_banner = "ENEMY TURN"
	_refresh()
	await get_tree().create_timer(ENEMY_PHASE_DELAY).timeout
	# A restart in the meantime drops the pending phase. One move onto very
	# slow terrain can take several turns, each with its own phase.
	while game.is_enemy_phase_pending():
		game.resume_enemy_phase()
		_refresh()
		await get_tree().create_timer(ENEMY_PHASE_HOLD).timeout
	_board.phase_banner = ""
	_busy = false
	_refresh()


func _toggle_enemy_phase() -> void:
	_show_enemy_phase = not _show_enemy_phase
	game.pause_before_enemies = _show_enemy_phase
	_side.show_enemy_phase = _show_enemy_phase
	_add_log("Enemy phase: %s" % ("shown" if _show_enemy_phase else "instant"))
	_save_settings()
	_refresh()


func _toggle_art() -> void:
	_show_art(not _board.art)
	_add_log("Art: %s" % ("on" if _board.art else "off"))
	_save_settings()
	_refresh()


func _show_art(on: bool) -> void:
	_board.art = on
	_side.art = on


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	_move_keys = DEFAULT_MOVE_KEYS.duplicate()
	if cfg.load(settings_path) == OK:
		_show_enemy_phase = cfg.get_value("display", "show_enemy_phase", true)
		_show_art(cfg.get_value("display", "art", false))
		# A [move_keys] section, written by hand, adds to the default keys or
		# changes them: one line per key, the key's name (as on a US keyboard)
		# and the move as an offset, x to the right and y UP. For example
		# K=Vector2i(1, 2)  for one of the knight jumps;  Space=false  frees
		# a key.
		if cfg.has_section(KEYS_SECTION):
			for key_name in cfg.get_section_keys(KEYS_SECTION):
				var code := OS.find_keycode_from_string(key_name)
				var offset: Variant = cfg.get_value(KEYS_SECTION, key_name)
				if code == KEY_NONE:
					push_warning("Settings: unknown key '%s' in [%s]" % [key_name, KEYS_SECTION])
				elif offset is Vector2i:
					_move_keys[code] = Grid.design_to_grid(offset)
				else:
					_move_keys.erase(code)
	_side.show_enemy_phase = _show_enemy_phase


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(settings_path.get_base_dir()))
	cfg.set_value("display", "show_enemy_phase", _show_enemy_phase)
	cfg.set_value("display", "art", _board.art)
	cfg.save(settings_path)


## The keys of the status column, naming only moves the player has.
func _move_hint() -> String:
	var offered := game.state.move_offsets()
	var parts: PackedStringArray = []
	if offered.has(Vector2i(0, -1)):
		parts.append("Arrows / WASD: step")
	if offered.has(Vector2i.ZERO) and _move_keys.get(KEY_SPACE) == Vector2i.ZERO:
		parts.append("Space: stay")
	if offered.has(Vector2i(1, -1)) and _move_keys.get(KEY_E) == Vector2i(1, -1):
		parts.append("Q E Z C: diagonal")
	return "    ".join(parts) if not parts.is_empty() else "No move keys"


func _choose(index: int) -> void:
	if game.choose(index):
		_refresh()


func _refresh() -> void:
	var state := game.state
	var previews: Array = []
	if state.status == GameState.Status.PLAYING and state.current_choice() == null and not _busy:
		for offset in state.move_offsets():
			previews.append(game.preview_offset(offset))
	_board.previews = previews
	_side.previews = previews
	_side.move_hint = _move_hint()
	_side.log_lines = _log
	_side.sandbox_note = _sandbox_note()
	_side.room_kind = _room_kind()
	_move_indicator.enemy_phase_shown = _busy
	_move_indicator.refresh_size()
	_move_indicator.queue_redraw()
	_board.queue_redraw()
	_abilities.queue_redraw()
	_side.queue_redraw()
	_hotbar.queue_redraw()
	_update_choice()


func _room_kind() -> String:
	if not _plays_generated_rooms():
		return FIXED_ROOM_NOTE
	return FALLBACK_ROOM_NOTE if game.room_is_fallback else GENERATED_ROOMS_NOTE


## What the status column says about the sandbox, so nobody mistakes an
## edited room or a testing aid for the shipped game.
func _sandbox_note() -> String:
	var parts: PackedStringArray = ["defaults"]
	if _design_edited:
		parts[0] = "edited design" if _plays_generated_rooms() else "edited room"
	if _design.fog_off:
		parts.append("fog off")
	if _design.invulnerable:
		parts.append("invulnerable")
	return ", ".join(parts)


func _update_choice() -> void:
	var choice := null if game.is_enemy_phase_pending() else game.state.current_choice()
	_choice_layer.visible = choice != null
	if choice == _shown_choice:
		return
	_shown_choice = choice
	Ui.clear(_choice_cards)
	if choice == null:
		return
	_choice_title.text = choice.title
	var per_row := mini(choice.options.size(), CARDS_PER_ROW)
	_choice_cards.custom_minimum_size.x = per_row * ItemCard.SIZE.x + (per_row - 1) * CARD_GAP
	for i in choice.options.size():
		var card := ItemCard.for_option(choice.options[i], game, str(i + 1) if i < 9 else "")
		card.pressed.connect(_choose.bind(i))
		_choice_cards.add_child(card)


func _on_event(type: StringName, data: Dictionary) -> void:
	var state := game.state
	match type:
		&"ability_fired":
			var ability: AbilityDef = data.ability
			_board.flash(data.tiles, ability.color)
			_add_log("%s fired" % ability.display_name)
		&"attack":
			_board.flash(data.tiles.filter(state.is_visible), Color(0.8, 0.0, 0.0))
			var attacker: Unit = data.unit
			if not attacker.is_player and state.is_visible(attacker.pos):
				_board.lunge(attacker, data.tiles)
		&"damaged":
			var unit: Unit = data.unit
			if unit.is_player:
				_board.flash([data.pos], Color(1.0, 0.0, 0.0))
				_board.float_text(data.pos, "-%d" % data.amount, BoardView.HIT_RED)
				_board.shake()
				_add_log("You take %d damage" % data.amount)
			elif state.is_visible(data.pos):
				_board.float_text(data.pos, "-%d" % data.amount, DrawUtil.INK)
				_add_log("%s takes %d damage" % [unit.display_name(), data.amount])
		&"shield_blocked":
			if data.unit.is_player:
				_board.float_text(data.pos, "blocked", BoardView.BLOCK_BLUE)
				_add_log("Your shield blocks %d damage" % data.amount)
			elif state.is_visible(data.pos) or data.unit.def.is_main_boss():
				_board.float_text(data.pos, "KLONG", BoardView.SHIELD_BLUE)
				_board.wave(data.pos, BoardView.SHIELD_BLUE)
				_add_log("%s shrugs off the hit" % data.unit.display_name())
		&"spawned":
			if state.is_visible(data.pos):
				_add_log("%s comes running" % data.unit.display_name())
		&"followers_scattered":
			_add_log("%s falls: the others scatter" % data.unit.display_name())
		&"pillar_marked":
			_board.flash([data.pos], data.unit.def.color)
			_add_log("%s fixes on a pillar: break it" % data.unit.display_name())
		&"dazed":
			_board.float_text(data.pos, "DAZED", Color(1.0, 0.85, 0.0))
			_add_log("%s is dazed: strike now" % data.unit.display_name())
		&"recovered":
			_add_log("%s recovers its guard" % data.unit.display_name())
		&"gaze":
			_board.flash(data.tiles, Color(data.unit.def.color, 0.8))
			_add_log("%s looks around" % data.unit.display_name())
		&"tile_cracked":
			if state.is_visible(data.pos) or state.is_seen(data.pos):
				_board.flash([data.pos], BoardView.SHIELD_GOLD)
				_board.float_text(data.pos, "crack", BoardView.SHIELD_GOLD)
		&"tile_broke":
			if state.is_visible(data.pos):
				_board.float_text(data.pos, "crumbles", BoardView.SHIELD_GOLD)
				_add_log("A pillar crumbles")
		&"tiles_changed":
			_board.flash(data.tiles, Color(0.1, 0.13, 0.25))
			_add_log("The ground gives way")
		&"crashed":
			if state.is_visible(data.pos):
				_board.float_text(data.pos, "crash!", BoardView.SHIELD_GOLD)
				_add_log("%s crashes and is stunned" % data.unit.display_name())
		&"pushed":
			_board.slide(data.unit, data.from, data.to)
			if data.unit.is_player:
				_add_log("You are thrown back")
		&"slammed":
			_board.flash([data.against], BoardView.SLAM_RED)
			_board.float_text(data.pos, "SLAM", BoardView.SLAM_RED)
			if data.unit.is_player:
				_board.shake(2.0)
				_add_log("You slam into the wall: %d damage" % data.amount)
		&"fell":
			if data.unit.is_player:
				_board.shake()
				_add_log("You stagger at the edge of the abyss")
		&"item_gained":
			_add_log("Gained %s" % data.item.display_name)
		&"item_used":
			_add_log("Used %s" % data.item.display_name)
		&"healed":
			_add_log("You heal %d" % data.amount)
		&"area_hit":
			_board.flash(data.tiles, data.color)
		&"teleported":
			_board.flash([data.from, data.to], Color(0.6, 0.4, 0.95))
		&"died":
			_add_log("%s destroyed" % data.unit.display_name())
		&"alerted":
			_add_log("%s noticed you" % data.unit.display_name())
		&"lost_track":
			_add_log("%s lost track of you" % data.unit.display_name())
		&"weapon_equipped":
			_add_log("Now carrying: %s" % data.weapon.display_name)
		&"choice_resolved":
			_add_log("Picked: %s" % data.option.get_label(state))
		&"won":
			_add_log("Room cleared: %s" % data.reason)
		&"lost":
			_add_log("Defeated: %s" % data.reason)


func _add_log(line: String) -> void:
	_log.append(line)
	while _log.size() > LOG_LINES:
		_log.pop_front()

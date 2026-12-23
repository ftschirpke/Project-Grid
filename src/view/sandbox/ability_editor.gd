class_name AbilityEditor
extends HBoxContainer
## Sandbox tab for abilities: the list of every ability in the design on the
## left, the selected one on the right (pattern, switches, effects, areas).

signal changed

## Effect kinds the "add" buttons offer. A new kind is one line here plus its
## script; its exported numbers show up through PropertyForm.
const EFFECT_KINDS := {
	"Damage": preload("res://src/core/abilities/effects/damage_effect.gd"),
	"Stun": preload("res://src/core/abilities/effects/stun_effect.gd"),
	"Knife Stab": preload("res://src/core/abilities/effects/knife_stab_effect.gd"),
	"Knife Throw": preload("res://src/core/abilities/effects/knife_throw_effect.gd"),
	"Knife Pull": preload("res://src/core/abilities/effects/knife_pull_effect.gd"),
}
## Condition kinds the "add" buttons offer, the same way as EFFECT_KINDS.
const CONDITION_KINDS := {
	"Enemy ahead": [preload("res://src/core/abilities/conditions/line_condition.gd"), LineCondition.Mode.ENEMY_REQUIRED],
	"No enemy ahead": [preload("res://src/core/abilities/conditions/line_condition.gd"), LineCondition.Mode.NO_ENEMY],
	"Needs a knife": [preload("res://src/core/abilities/conditions/ammo_condition.gd"), -1],
	"Lead-in move": [preload("res://src/core/abilities/conditions/lead_in_condition.gd"), -1],
}
const NEW_COLORS: Array[Color] = [
	Color(0.85, 0.45, 0.1), Color(0.2, 0.6, 0.25), Color(0.55, 0.3, 0.8),
	Color(0.1, 0.55, 0.75), Color(0.8, 0.25, 0.55), Color(0.6, 0.55, 0.1),
]

var design: Design
var _selected: AbilityDef
## Effect whose own area the grid edits; null for the shared area.
var _area_target: AbilityEffect
var _list: ItemList
var _detail: VBoxContainer
var _pattern_view: PatternView
var _pattern_text: Label
var _picker: OffsetGrid
var _grid: AreaGrid


func _init() -> void:
	add_theme_constant_override("separation", 24)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 250
	add_child(side)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(index: int) -> void: _select(design.abilities[index]))
	side.add_child(_list)
	var buttons := HBoxContainer.new()
	side.add_child(buttons)
	buttons.add_child(Ui.button("New", _new_ability))
	buttons.add_child(Ui.button("Duplicate", _duplicate_ability))
	buttons.add_child(Ui.button("Delete", _delete_ability))
	side.add_child(Ui.note("[x] marks the abilities of the weapons the player carries. The player has no abilities without a weapon. A new ability joins the carried weapons. When one move triggers several, they resolve by priority (P1 first)."))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 10)
	scroll.add_child(_detail)


func bind(new_design: Design) -> void:
	design = new_design
	_select(design.abilities[0] if not design.abilities.is_empty() else null)


# --- List --------------------------------------------------------------------

func _select(ability: AbilityDef) -> void:
	_selected = ability
	_area_target = null
	_refresh_list()
	_rebuild_detail()


func _refresh_list() -> void:
	_list.clear()
	for ability in design.abilities:
		var mark := "[x]" if design.player_has_ability(ability) else "[  ]"
		var index := _list.add_item("%s  P%d  %s" % [mark, ability.priority, ability.display_name])
		_list.set_item_custom_fg_color(index, ability.color.lerp(Color.WHITE, 0.55))
	var selected := design.abilities.find(_selected)
	if selected >= 0:
		_list.select(selected)


func _new_ability() -> void:
	var ability := AbilityDef.new()
	ability.id = design.free_ability_id()
	ability.display_name = "New Ability"
	ability.color = NEW_COLORS[design.abilities.size() % NEW_COLORS.size()]
	ability.area = [Vector2i(0, 1)] as Array[Vector2i]
	ability.effects = [DamageEffect.new()] as Array[AbilityEffect]
	ability.priority = design.next_priority()
	design.add_ability(ability, design.player.weapons)
	_select(ability)
	changed.emit()


func _duplicate_ability() -> void:
	if _selected == null:
		return
	var copy := Design.deep_copy(_selected) as AbilityDef
	copy.id = design.free_ability_id(String(_selected.id))
	copy.display_name = "%s Copy" % _selected.display_name
	copy.priority = design.next_priority()
	design.add_ability(copy, design.weapons_with(_selected))
	_select(copy)
	changed.emit()


func _delete_ability() -> void:
	if _selected == null:
		return
	var index := design.abilities.find(_selected)
	design.remove_ability(_selected)
	var next := mini(index, design.abilities.size() - 1)
	_select(design.abilities[next] if next >= 0 else null)
	changed.emit()


# --- Detail ------------------------------------------------------------------

func _rebuild_detail() -> void:
	Ui.clear(_detail)
	_pattern_view = null
	_grid = null
	if _selected == null:
		_detail.add_child(Ui.note("No ability selected. Create one with New."))
		return
	var ability := _selected
	_build_identity(ability)
	_detail.add_child(HSeparator.new())
	_build_pattern(ability)
	_detail.add_child(HSeparator.new())
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 30)
	_detail.add_child(columns)
	_build_effects(ability, columns)
	_build_area(ability, columns)
	_detail.add_child(HSeparator.new())
	_build_conditions(ability)


func _build_identity(ability: AbilityDef) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_detail.add_child(row)
	var name_edit := LineEdit.new()
	name_edit.text = ability.display_name
	name_edit.custom_minimum_size.x = 220
	name_edit.text_changed.connect(func(text: String) -> void:
		ability.display_name = text
		_refresh_list()
		changed.emit())
	row.add_child(name_edit)
	var color := ColorPickerButton.new()
	color.color = ability.color
	color.custom_minimum_size = Vector2(44, 0)
	color.edit_alpha = false
	color.color_changed.connect(func(value: Color) -> void:
		ability.color = value
		_refresh_list()
		if _grid != null:
			_grid.queue_redraw()
		changed.emit())
	row.add_child(color)
	# On the name row, so the editor stays as tall as without it.
	var priority_label := Label.new()
	priority_label.text = "Priority (1 first)"
	row.add_child(priority_label)
	var priority := SpinBox.new()
	priority.min_value = 1
	priority.max_value = 999
	priority.value = ability.priority
	priority.value_changed.connect(func(value: float) -> void:
		ability.priority = int(value)
		_refresh_list()
		changed.emit())
	row.add_child(priority)

	var owners := HFlowContainer.new()
	owners.add_theme_constant_override("h_separation", 12)
	_detail.add_child(owners)
	var owners_label := Label.new()
	owners_label.text = "Weapons with it:" if not design.weapons.is_empty() else "No weapons exist yet: create one in the Weapons tab."
	owners.add_child(owners_label)
	for weapon in design.weapons:
		var title := "%s (carried)" % weapon.display_name if design.has_weapon(weapon) else weapon.display_name
		owners.add_child(_check(title, weapon.abilities.has(ability), func(on: bool) -> void:
			design.set_weapon_ability(weapon, ability, on)
			_refresh_list()))

	var switches := HBoxContainer.new()
	switches.add_theme_constant_override("separation", 12)
	_detail.add_child(switches)
	switches.add_child(_check("Rotatable (all four directions)", ability.rotatable, func(on: bool) -> void:
		ability.rotatable = on
		_update_pattern_text()))
	switches.add_child(_check("Mirrorable (also the left-right mirror image)", ability.mirrorable, func(on: bool) -> void:
		ability.mirrorable = on
		_update_pattern_text()))
	switches.add_child(_check("Melee", ability.melee, func(on: bool) -> void:
		ability.melee = on))


func _build_pattern(ability: AbilityDef) -> void:
	_detail.add_child(Ui.heading("Pattern"))
	var shown := HBoxContainer.new()
	shown.add_theme_constant_override("separation", 16)
	_detail.add_child(shown)

	# Adding a move: click the tile it leads to. Any move can be part of a
	# pattern; the tinted tiles are the ones the player's moves reach.
	var adding := VBoxContainer.new()
	shown.add_child(adding)
	_picker = OffsetGrid.new(3, 22.0) # as far as the move editor reaches
	_picker.picking = true
	_picker.player_color = design.player.color
	_picker.hinted = design.player_move_offsets()
	_picker.picked.connect(func(offset: Vector2i) -> void:
		ability.sequence.append(offset)
		_pattern_changed())
	adding.add_child(_picker)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	adding.add_child(row)
	row.add_child(Ui.button("Remove last", func() -> void:
		if not ability.sequence.is_empty():
			ability.sequence.pop_back()
			_pattern_changed()))
	row.add_child(Ui.button("Clear", func() -> void:
		if not ability.sequence.is_empty():
			ability.sequence.clear()
			_pattern_changed()))

	_pattern_view = PatternView.new()
	_pattern_view.pattern = ability.sequence
	_pattern_view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shown.add_child(_pattern_view)
	_pattern_text = Ui.note("")
	_pattern_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pattern_text.custom_minimum_size.x = 320
	shown.add_child(_pattern_text)
	_update_pattern_text()


func _pattern_changed() -> void:
	_pattern_view.pattern = _selected.sequence
	_update_pattern_text()
	_grid.queue_redraw()
	changed.emit()


func _update_pattern_text() -> void:
	var lines: PackedStringArray = ["Click a tile on the small grid to add the move that leads there (the square is standing still)."]
	if _selected.sequence.is_empty():
		lines.append("No moves yet: an empty pattern never fires.")
	else:
		lines.append(_selected.sequence_text())
		lines.append("The area faces the way the pattern is drawn here.")
		if not _selected.is_walkable_with(design.player_move_offsets()):
			lines.append("The player has no moves to walk this pattern.")
	_pattern_text.text = "\n".join(lines)


## Shows the selected ability again, after something outside this tab (the
## player's moves) changed.
func refresh() -> void:
	if design != null:
		_refresh_list()
		_rebuild_detail()


func _build_effects(ability: AbilityDef, parent: Control) -> void:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 330
	column.add_theme_constant_override("separation", 8)
	parent.add_child(column)
	column.add_child(Ui.heading("Effects"))
	for effect in ability.effects:
		var panel := PanelContainer.new()
		column.add_child(panel)
		var box := VBoxContainer.new()
		panel.add_child(box)
		var header := HBoxContainer.new()
		box.add_child(header)
		var title := Label.new()
		title.text = _effect_title(ability, effect)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(title)
		header.add_child(Ui.button("Remove", func() -> void:
			ability.effects.erase(effect)
			if _area_target == effect:
				_area_target = null
			_rebuild_detail()
			changed.emit()))
		PropertyForm.add_fields(box, effect, func() -> void:
			changed.emit(), ["area"])
		box.add_child(_check("Own area (otherwise the shared area)", not effect.area.is_empty(), func(on: bool) -> void:
			_set_own_area(ability, effect, on)))
	var add_row := HBoxContainer.new()
	column.add_child(add_row)
	for kind: String in EFFECT_KINDS:
		add_row.add_child(Ui.button("+ %s" % kind, func() -> void:
			ability.effects.append(EFFECT_KINDS[kind].new())
			_rebuild_detail()
			changed.emit()))
	if ability.effects.is_empty():
		column.add_child(Ui.note("Without effects the ability fires but does nothing."))


func _build_conditions(ability: AbilityDef) -> void:
	_detail.add_child(Ui.heading("Conditions"))
	_detail.add_child(Ui.note("Checked on the move that completes the pattern; all must hold. Distances count from the tile where the pattern ends, in the direction it faces. Only enemies the player can see count."))
	for condition in ability.conditions:
		var panel := PanelContainer.new()
		_detail.add_child(panel)
		var box := VBoxContainer.new()
		panel.add_child(box)
		var header := HBoxContainer.new()
		box.add_child(header)
		var title := Label.new()
		title.text = condition.describe().capitalize()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(title)
		header.add_child(Ui.button("Remove", func() -> void:
			ability.conditions.erase(condition)
			_rebuild_detail()
			changed.emit()))
		PropertyForm.add_fields(box, condition, func() -> void:
			title.text = condition.describe().capitalize()
			changed.emit())
	var add_row := HBoxContainer.new()
	_detail.add_child(add_row)
	for kind: String in CONDITION_KINDS:
		add_row.add_child(Ui.button("+ %s" % kind, func() -> void:
			var entry: Array = CONDITION_KINDS[kind]
			var condition: AbilityCondition = entry[0].new()
			if condition is LineCondition:
				(condition as LineCondition).mode = entry[1]
			ability.conditions.append(condition)
			_rebuild_detail()
			changed.emit()))


## An effect has its own area exactly when that area is not empty, so
## switching it on starts from a copy of the shared area.
func _set_own_area(ability: AbilityDef, effect: AbilityEffect, on: bool) -> void:
	if on:
		var own: Array[Vector2i] = ability.area.duplicate()
		if own.is_empty():
			own.append(Vector2i(0, 1))
		effect.area = own
		_area_target = effect
	else:
		var none: Array[Vector2i] = []
		effect.area = none
		if _area_target == effect:
			_area_target = null
	_rebuild_detail()
	changed.emit()


func _build_area(ability: AbilityDef, parent: Control) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	parent.add_child(column)
	column.add_child(Ui.heading("Area"))
	var targets: Array[AbilityEffect] = [null]
	var picker := OptionButton.new()
	picker.add_item("Shared area")
	for effect in ability.effects:
		if not effect.area.is_empty():
			targets.append(effect)
			picker.add_item("Own area of %s" % _effect_title(ability, effect))
	picker.select(maxi(0, targets.find(_area_target)))
	picker.item_selected.connect(func(index: int) -> void:
		_area_target = targets[index]
		_grid.target = _area_target
		_grid.queue_redraw())
	column.add_child(picker)
	_grid = AreaGrid.new()
	_grid.ability = ability
	_grid.target = _area_target
	_grid.player_color = design.player.color
	_grid.edited.connect(_on_area_edited)
	column.add_child(_grid)
	column.add_child(Ui.note("Click tiles to add or remove them. The square is the tile where the pattern ends, the arrow is the last move. Letters show which effects reach a tile. The area turns and mirrors with the pattern."))


func _on_area_edited() -> void:
	# An own area with no tiles left means "use the shared area" again.
	if _area_target != null and _area_target.area.is_empty():
		_area_target = null
		_rebuild_detail()
	changed.emit()


## "Damage", or "Damage 2" when the ability has several effects of a kind.
func _effect_title(ability: AbilityDef, effect: AbilityEffect) -> String:
	var kind := String(effect.kind()).capitalize()
	var same := 0
	var number := 0
	for other in ability.effects:
		if other.kind() == effect.kind():
			same += 1
			if other == effect:
				number = same
	return kind if same <= 1 else "%s %d" % [kind, number]


func _check(text: String, on: bool, toggled: Callable) -> CheckBox:
	return Ui.check(text, on, func(value: bool) -> void:
		toggled.call(value)
		changed.emit())

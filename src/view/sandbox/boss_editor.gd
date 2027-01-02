class_name BossEditor
extends ScrollContainer
## Sandbox tab for bosses: the run's boss plan (which boss waits at the end of
## which room) and, per enemy type, whether it is a boss and which attacks it
## has. Attack numbers come from PropertyForm, so a new kind of attack only
## needs a line in ATTACK_KINDS and its script.

signal changed

## Attack kinds the "add" buttons offer.
const ATTACK_KINDS := {
	"Slam": preload("res://src/core/enemies/attacks/slam_attack.gd"),
	"Line": preload("res://src/core/enemies/attacks/line_attack.gd"),
	"Shield ring": preload("res://src/core/enemies/attacks/shield_ring_attack.gd"),
	"Charge": preload("res://src/core/enemies/attacks/charge_attack.gd"),
	"Summon": preload("res://src/core/enemies/attacks/summon_attack.gd"),
	"Echo": preload("res://src/core/enemies/attacks/echo_attack.gd"),
	"Throw": preload("res://src/core/enemies/attacks/throw_attack.gd"),
	"Leap": preload("res://src/core/enemies/attacks/leap_attack.gd"),
	"Collapse": preload("res://src/core/enemies/attacks/collapse_attack.gd"),
	"Shockwave": preload("res://src/core/enemies/attacks/shockwave_attack.gd"),
	"Gaze": preload("res://src/core/enemies/attacks/gaze_attack.gd"),
	"Pillar crack": preload("res://src/core/enemies/attacks/pillar_crack_attack.gd"),
}
## Labels of EnemyDef.BossKind, in its order.
const KIND_NAMES: Array[String] = ["No boss", "Mini boss", "Main boss"]
const KIND_SHORT: Array[String] = ["", "mini", "main"]
## Rooms shown in the plan of an endless run, or more if the plan is longer.
const ENDLESS_ROOMS_SHOWN := 3

var design: Design
var config: GameConfig
var _body: VBoxContainer


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	add_child(_body)


func bind(new_design: Design, new_config: GameConfig = null) -> void:
	design = new_design
	config = new_config
	refresh()


## Rebuilds the tab from the design.
func refresh() -> void:
	if design == null:
		return
	Ui.clear(_body)
	_add_plan()
	_body.add_child(HSeparator.new())
	_body.add_child(Ui.heading("Boss types"))
	_body.add_child(Ui.note("Make any enemy type a boss. Bosses are never drawn as regular enemies; they come in through the plan above. Attacks are telegraphed one action ahead and tried top to bottom.", 520))
	for enemy in design.enemies:
		_add_enemy(enemy)


## Number of rooms the plan shows: the length of a run, or for an endless run
## a few more than planned.
func room_count() -> int:
	var per_run := config.rules.rooms_per_run if config != null and config.rules != null else 0
	if per_run > 0:
		return per_run
	return maxi(ENDLESS_ROOMS_SHOWN, design.boss_plan.size())


func _add_plan() -> void:
	_body.add_child(Ui.heading("Run plan"))
	_body.add_child(Ui.note("The boss at the end of each room of a generated run. Mini bosses guard a normal room, main bosses belong in the last one. A random entry picks a boss of that kind per run, one the run has not met yet.", 520))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	for number in range(1, room_count() + 1):
		var label := Label.new()
		label.text = "Room %d" % number
		grid.add_child(label)
		grid.add_child(_plan_picker(number))
	_body.add_child(grid)


func _plan_picker(number: int) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = "Room%d" % number
	var entries: Array[StringName] = [&"", RoomContext.RANDOM_MINI, RoomContext.RANDOM_MAIN]
	picker.add_item("None")
	picker.add_item("Random mini boss")
	picker.add_item("Random main boss")
	for boss in design.bosses():
		entries.append(boss.id)
		picker.add_item("%s (%s)" % [boss.display_name, KIND_SHORT[boss.boss]])
	picker.select(maxi(0, entries.find(design.plan_entry(number))))
	picker.item_selected.connect(func(index: int) -> void:
		design.set_plan_entry(number, entries[index])
		changed.emit())
	return picker


func _add_enemy(enemy: EnemyDef) -> void:
	_body.add_child(HSeparator.new())
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var swatch := ColorRect.new()
	swatch.color = enemy.color
	swatch.custom_minimum_size = Vector2(14, 14)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(swatch)
	var title := Label.new()
	title.text = enemy.display_name
	title.add_theme_font_size_override("font_size", 17)
	title.custom_minimum_size.x = 120
	header.add_child(title)
	header.add_child(_kind_picker(enemy))
	_body.add_child(header)
	if not enemy.is_boss():
		return
	var detail := VBoxContainer.new()
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 24)
	indent.add_child(detail)
	_body.add_child(indent)
	PropertyForm.add_fields(detail, enemy, changed.emit)
	var behavior := enemy.behavior as BossBehavior
	if behavior == null:
		return
	if behavior.base != null:
		detail.add_child(_subheading("Between attacks: %s" % PropertyForm.type_title(behavior.base)))
		PropertyForm.add_fields(detail, behavior.base, changed.emit)
	if behavior.shield != null:
		var shield_row := HBoxContainer.new()
		shield_row.add_child(_subheading("Shield"))
		shield_row.add_child(Ui.button("Remove", func() -> void:
			behavior.shield = null
			refresh()
			changed.emit()))
		detail.add_child(shield_row)
		var shield_fields := VBoxContainer.new()
		var shield_indent := MarginContainer.new()
		shield_indent.add_theme_constant_override("margin_left", 18)
		shield_indent.add_child(shield_fields)
		detail.add_child(shield_indent)
		PropertyForm.add_fields(shield_fields, behavior.shield, changed.emit)
	for i in behavior.attacks.size():
		_add_attack(detail, behavior, i)
	# Wraps: there are more kinds of attack than fit in one row.
	var adders := HFlowContainer.new()
	adders.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for kind: String in ATTACK_KINDS:
		adders.add_child(Ui.button("+ %s attack" % kind, func() -> void:
			behavior.attacks.append(ATTACK_KINDS[kind].new())
			refresh()
			changed.emit()))
	if behavior.shield == null:
		adders.add_child(Ui.button("+ Shield", func() -> void:
			behavior.shield = BossShield.new()
			refresh()
			changed.emit()))
	detail.add_child(adders)


func _add_attack(parent: VBoxContainer, behavior: BossBehavior, index: int) -> void:
	var attack := behavior.attacks[index]
	if attack == null:
		return
	var row := HBoxContainer.new()
	row.add_child(_subheading("Attack %d: %s" % [index + 1, PropertyForm.type_title(attack).trim_suffix(" Attack")]))
	row.add_child(Ui.button("Remove", func() -> void:
		behavior.attacks.remove_at(index)
		refresh()
		changed.emit()))
	parent.add_child(row)
	var fields := VBoxContainer.new()
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 18)
	indent.add_child(fields)
	parent.add_child(indent)
	PropertyForm.add_fields(fields, attack, changed.emit, attack.hidden_fields())


func _kind_picker(enemy: EnemyDef) -> OptionButton:
	var picker := OptionButton.new()
	for kind_name in KIND_NAMES:
		picker.add_item(kind_name)
	picker.select(enemy.boss)
	picker.item_selected.connect(func(index: int) -> void:
		set_kind(enemy, index)
		refresh()
		changed.emit())
	return picker


## Makes `enemy` a boss of `kind` (EnemyDef.BossKind) or no boss. A new boss
## keeps its behaviour as what it does between attacks; one that is no boss
## any more leaves the plan.
func set_kind(enemy: EnemyDef, kind: int) -> void:
	enemy.boss = kind as EnemyDef.BossKind
	if enemy.is_boss() and not enemy.behavior is BossBehavior:
		var behavior := BossBehavior.new()
		behavior.base = enemy.behavior
		enemy.behavior = behavior
	if not enemy.is_boss():
		for i in design.boss_plan.size():
			if design.boss_plan[i] == enemy.id:
				design.boss_plan[i] = &""


func _subheading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = Color(1, 1, 1, 0.75)
	return label

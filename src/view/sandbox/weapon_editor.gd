class_name WeaponEditor
extends LoadoutEditor

const WEIGHT_STEP := 0.5
const MAX_WEIGHT := 1000.0

var _chances: Label
var _rolled: Label
var _rng := RandomNumberGenerator.new()


func _noun() -> String:
	return "weapon"


func _entries() -> Array:
	return design.weapons


func _parts() -> Array:
	return design.abilities


func _parts_of(group: Resource) -> Array:
	return (group as WeaponDef).abilities


func _parts_heading() -> String:
	return "Abilities"


func _list_note() -> String:
	return "[x] marks the weapons the player carries. The player has every ability of every weapon they carry."


func _detail_note() -> String:
	return "Abilities are edited in the Abilities tab. When the player can carry no more weapons, taking one drops the first carried (the limit is in Numbers). A roll first picks a rarity by weight, among the rarities that have a weapon the player does not carry and whose patterns their moves can walk, then one of those weapons."


func _add_new(display_name: String) -> Resource:
	var made := WeaponDef.new()
	made.id = design.free_weapon_id()
	made.display_name = display_name
	design.add_weapon(made)
	return made


func _remove(group: Resource) -> void:
	design.remove_weapon(group)


func _is_owned(group: Resource) -> bool:
	return design.has_weapon(group)


func _set_owned(group: Resource, owned: bool) -> void:
	design.set_weapon(group, owned)
	_update_chances()


func _parts_changed() -> void:
	_update_chances()


func _build_aside(columns: HBoxContainer) -> void:
	var aside := VBoxContainer.new()
	columns.add_child(aside)
	aside.add_child(Ui.heading("Rarity"))
	aside.add_child(_rarity_picker(_selected as WeaponDef))
	aside.add_child(Ui.heading("Roll weights"))
	for rarity in design.rarities:
		aside.add_child(_weight_row(rarity))
	aside.add_child(Ui.heading("Chance when a weapon is rolled"))
	_chances = Ui.note("")
	aside.add_child(_chances)
	aside.add_child(Ui.button("Roll and carry", _roll_and_carry))
	_rolled = Ui.note("")
	aside.add_child(_rolled)


func _rarity_picker(weapon: WeaponDef) -> OptionButton:
	var picker := OptionButton.new()
	for rarity in design.rarities:
		picker.add_item(rarity.display_name)
	picker.select(design.rarities.find(design.rarity_by_id(weapon.rarity)))
	picker.item_selected.connect(func(index: int) -> void:
		weapon.rarity = design.rarities[index].id
		_update_chances()
		changed.emit())
	return picker


func _weight_row(rarity: Rarity) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = rarity.display_name
	label.modulate = rarity.color
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var weight := SpinBox.new()
	weight.max_value = MAX_WEIGHT
	weight.step = WEIGHT_STEP
	weight.value = rarity.roll_weight
	weight.value_changed.connect(func(value: float) -> void:
		rarity.roll_weight = value
		_update_chances()
		changed.emit())
	row.add_child(weight)
	return row


func _update_chances() -> void:
	if _chances != null and is_instance_valid(_chances):
		_chances.text = chances_text()


func chances_text() -> String:
	var chances := design.weapon_roll_chances()
	if chances.is_empty():
		return "No weapon can be rolled."
	var lines: PackedStringArray = []
	for rarity in design.rarities:
		var of_rarity := chances.keys().filter(func(weapon: WeaponDef) -> bool: return weapon.rarity == rarity.id)
		if of_rarity.is_empty():
			continue
		var rarity_chance := 0.0
		var names: PackedStringArray = []
		for weapon: WeaponDef in of_rarity:
			rarity_chance += chances[weapon]
			names.append(weapon.display_name)
		lines.append("%s %.0f%%: %s" % [rarity.display_name, rarity_chance * 100.0, ", ".join(names)])
	return "\n".join(lines)


func _roll_and_carry() -> void:
	var rolled := design.roll_weapon(_rng)
	if rolled == null:
		_rolled.text = "No weapon can be rolled."
		return
	design.set_weapon(rolled, true)
	_select(rolled)
	var rarity := design.rarity_by_id(rolled.rarity)
	_rolled.text = "Rolled: %s (%s)" % [rolled.display_name, rarity.display_name]
	changed.emit()


func _set_part(group: Resource, part: Resource, included: bool) -> void:
	design.set_weapon_ability(group, part, included)


func _warning_text() -> String:
	if _selected == null:
		return ""
	var offered := design.player_move_offsets()
	var unwalkable: PackedStringArray = []
	for ability in (_selected as WeaponDef).abilities:
		if not ability.is_walkable_with(offered):
			unwalkable.append(ability.display_name)
	if unwalkable.is_empty():
		return ""
	return "The player's moves cannot walk: %s." % ", ".join(unwalkable)

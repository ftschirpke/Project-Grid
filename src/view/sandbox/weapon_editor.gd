class_name WeaponEditor
extends LoadoutEditor


func _noun() -> String:
	return "weapon"


func _groups() -> Array:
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
	return "Abilities are edited in the Abilities tab. When the player can carry no more weapons, taking one drops the first carried (the limit is in Numbers). A weapon is only offered as a reward if the player's moves can walk all its patterns."


func _create(display_name: String) -> Resource:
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

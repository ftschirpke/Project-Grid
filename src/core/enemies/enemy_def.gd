class_name EnemyDef
extends Resource
## An enemy type: shared stats, a behaviour for fighting and one for idling.
## New enemy types are new .tres files in data/enemies; attack parameters live
## on the behaviour.

## What kind of boss the type is. Bosses stay out of the regular enemy draw of
## generated rooms and come in through the run's boss plan (GameConfig.boss_plan):
## mini bosses at the end of a normal room, main bosses in the last room.
enum BossKind { NONE, MINI, MAIN }

const RENAMED_PROPERTIES := {&"activation_range": &"sight_range"}

@export var id: StringName
@export var display_name := ""
## Character that places this enemy in a room file.
@export var symbol := "e"
@export var color := Color(0.63, 0.0, 0.15)
@export_range(1, 99) var max_health := 1
@export var sight_range := 5.0
@export_range(0, 99) var pursuit_steps := 3
@export var behavior: EnemyBehavior
@export var idle: EnemyBehavior
@export_range(0, 99) var threat := 0
@export var boss := BossKind.NONE
## Main bosses: the room file of their chamber, played instead of a
## generated room when the boss plan puts them into a room.
@export_file("*.txt") var chamber := ""
## Placeholder symbol drawn on the exit of the room before a main boss
## (see DrawUtil.boss_sigil), e.g. &"bell".
@export var sigil := &""
## How the board draws this enemy instead of a plain box (DrawUtil), e.g.
## &"cage"; empty for the box.
@export var look := &""


func is_boss() -> bool:
	return boss != BossKind.NONE


func is_main_boss() -> bool:
	return boss == BossKind.MAIN


## The shield of a boss, or null.
func boss_shield() -> BossShield:
	var parts := behavior as BossBehavior
	return parts.shield if parts != null else null


func decide(unit: Unit, state: GameState) -> UnitAction:
	var has_open_telegraph := not unit.telegraph.is_empty()
	if behavior != null and has_open_telegraph:
		return behavior.decide(unit, state)
	if unit.alerted and behavior != null:
		if state.enemy_sees_player(unit):
			state.alert(unit)
			return behavior.decide(unit, state)
		unit.unseen_steps += 1
		if unit.unseen_steps <= pursuit_steps:
			return behavior.search(unit, state)
		state.lose_track(unit)
	return idle.decide(unit, state) if idle != null else null


# Saved designs from before the rename still store the old property names.
# `boss_room_only` became `boss`: the one boss there was is now a mini boss.
func _set(property: StringName, value: Variant) -> bool:
	if property == &"boss_room_only":
		if value:
			boss = BossKind.MINI
		return true
	if not RENAMED_PROPERTIES.has(property):
		return false
	set(RENAMED_PROPERTIES[property], value)
	return true

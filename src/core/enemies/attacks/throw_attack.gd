class_name ThrowAttack
extends BossAttack
## Throws a `minion` at the player: the tile the player stands on is marked,
## and on the boss's next action whoever is there takes `damage` and the
## minion lands there (or next to it). The minions come out of cages (enemies
## of type `cage_id`): every cage destroyed adds `slowdown_per_cage` actions
## to the interval, and with no cage left the boss throws plain boulders
## (the damage without a minion). Without a cage type (empty id) it always
## throws minions at the plain interval.

## unit.memory key: cages in the room the first time the boss looked.
const CAGES_AT_START := "cages_at_start"

@export var minion: EnemyDef
@export var cage_id := &"gnome_cage"
@export_range(0, 9) var slowdown_per_cage := 1
## Manhattan distance to the player within which it throws.
@export_range(1, 40) var reach := 9


func _init() -> void:
	damage = 1
	interval = 2


func in_reach(unit: Unit, state: GameState) -> bool:
	if cage_id != &"":
		cages_left(unit, state)
	return Grid.manhattan(unit.pos, state.player.pos) <= reach


func interval_for(unit: Unit, state: GameState) -> int:
	if cage_id == &"":
		return interval
	return interval + slowdown_per_cage * (int(unit.memory.get(CAGES_AT_START, 0)) - cages_left(unit, state))


func tiles(_unit: Unit, state: GameState) -> Array[Vector2i]:
	return [state.player.pos] as Array[Vector2i]


func strike(unit: Unit, state: GameState) -> UnitAction:
	var thrown := minion if cage_id == &"" or cages_left(unit, state) > 0 else null
	return UnitActions.Throw.new(unit.telegraph.duplicate(), damage_for(unit), thrown)


func cages_left(unit: Unit, state: GameState) -> int:
	var left := state.enemies.filter(func(e: Unit) -> bool: return e.is_alive() and e.def != null and e.def.id == cage_id).size()
	if not unit.memory.has(CAGES_AT_START):
		unit.memory[CAGES_AT_START] = left
	return left

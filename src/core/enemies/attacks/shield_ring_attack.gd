class_name ShieldRingAttack
extends BossAttack
## Goes with a BossShield: when the shield is about to return, the boss marks
## the square around itself, and as it returns everyone there is pushed
## `push` tiles away. It only hurts (`damage`) once the boss is down to
## `hurts_below_health_percent` of its health; above that it only pushes, so
## the player learns it safely. Not counted down by `interval`.

@export_range(0, 9) var push := 1
## Damage when the push slams someone into a wall or pillar.
@export_range(0, 9) var impact := 0
@export_range(1, 9) var radius := 1
## Health share (in percent of the boss's health) at and below which the
## ring deals its damage.
@export_range(0, 100) var hurts_below_health_percent := 50


func _init() -> void:
	damage = 1


func is_timed() -> bool:
	return false


## Due on the boss's last action before its shield is back: the player's
## moves until then fit into one turn.
func is_due(unit: Unit, state: GameState) -> bool:
	var shield := unit.def.boss_shield() if unit.def != null else null
	if shield == null or shield.charges_left(unit, state) > 0:
		return false
	var left := shield.moves_until_back(unit, state)
	return left > 0 and left <= maxi(1, state.rules.player_moves_per_turn)


func tiles(unit: Unit, state: GameState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var pos := unit.pos + Vector2i(dx, dy)
			if pos != unit.pos and state.in_bounds(pos) and not state.tile_at(pos).blocks_movement:
				out.append(pos)
	return out


func damage_for(unit: Unit) -> int:
	return damage if unit.hp * 100 <= unit.max_hp * hurts_below_health_percent else 0


func push_tiles() -> int:
	return push


func impact_damage() -> int:
	return impact


func hidden_fields() -> Array[StringName]:
	return [&"interval"]

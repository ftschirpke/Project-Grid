class_name BossShield
extends Resource
## A boss part that shrugs off hits: each charge swallows one hit whole, and
## a hit swallowed by a player's attack pushes the player `knockback` tiles
## away from the boss. `recharge_moves` player moves after the last break
## the charges are back. A hit is one damage event, so an attack that hits
## several times breaks the shield with its first hit and lands the rest.

## unit.memory keys.
const USED := "shield_used"
const BROKEN_AT := "shield_broken_at"

@export_range(1, 9) var charges := 1
@export_range(1, 99) var recharge_moves := 3
@export_range(0, 9) var knockback := 1
## Damage when the push slams the player into a wall or pillar.
@export_range(0, 9) var impact_damage := 0


func charges_left(unit: Unit, state: GameState) -> int:
	return charges - _used(unit, state)


## Player moves the player still makes against a broken shield; 0 while
## charges are left or once the next move meets a whole shield again.
func moves_until_back(unit: Unit, state: GameState) -> int:
	if charges_left(unit, state) > 0:
		return 0
	return maxi(0, recharge_moves - (state.step_count - int(unit.memory[BROKEN_AT])))


## Uses a charge for a hit. Returns false if none is left.
func absorb(unit: Unit, state: GameState) -> bool:
	if charges_left(unit, state) <= 0:
		return false
	unit.memory[USED] = _used(unit, state) + 1
	unit.memory[BROKEN_AT] = state.step_count
	return true


func _used(unit: Unit, state: GameState) -> int:
	if not unit.memory.has(USED):
		return 0
	if state.step_count - int(unit.memory[BROKEN_AT]) > recharge_moves:
		unit.memory[USED] = 0
	return int(unit.memory[USED])

class_name AbilityEffect
extends Resource
## Base class for one composable effect of an ability. A new effect kind is
## one new script extending this; every ability can then list it.

## Optional own area for this effect, written like AbilityDef.area (offsets
## from the end tile, canonical orientation, x right, y UP). Leave empty to
## use the ability's area. Lets one ability stun around the player and deal
## damage in front, for example.
@export var area: Array[Vector2i] = []


## Short identifier that upgrades use to find this effect (e.g. &"damage").
func kind() -> StringName:
	return &""


## Board tiles this effect reaches when its ability ends on `anchor`, for
## effects whose reach depends on the board (a thrown knife stops at the first
## enemy or wall). Return null to use the area, as most effects do.
func board_tiles(_state: GameState, _anchor: Vector2i, _rotation: int, _mirrored: bool) -> Variant:
	return null


## Ammo of the weapon `weapon_id` one use of this effect takes from the
## player's hand.
func ammo_use(_weapon_id: StringName) -> int:
	return 0


## Id of the weapon whose ammo pool this effect works with (knives it
## throws, sticks or pulls), or empty. While the player has such an ability,
## the pool is there (GameState.update_ammo_pools).
func ammo_pool() -> StringName:
	return &""


## `tiles` are the board tiles of the ability's area, already rule-filtered.
func apply(_state: GameState, _source: Unit, _tiles: Array[Vector2i]) -> void:
	pass


func describe() -> String:
	return ""

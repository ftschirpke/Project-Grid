class_name AbilityDef
extends Resource
## An ability is data: a movement pattern, an effect area and a list of
## composable effects. New abilities are new .tres files in data/abilities.

@export var id: StringName
@export var display_name := ""
## Used for the panel, the next-move preview and the flash.
@export var color := Color(0.95, 0.3, 0.3)
## Canonical movement pattern: one offset per move, written like `area` (x to
## the right, y UP). (0, 1) is a step up, (0, 0) standing still, (1, 2) a
## knight jump. The ability fires when the most recent moves equal it (or one
## of its rotations or its mirror image, if allowed).
@export var sequence: Array[Vector2i] = []
## Files from before move types stored the pattern as directions (0 = up,
## clockwise). Read from such files and converted; never written again.
@export_storage var pattern: Array[int] = []:
	set(value):
		if sequence.is_empty():
			for dir in value:
				sequence.append(Grid.design_to_grid(Grid.vec(dir)))
## Allow the pattern (and its area) in all four 90 degree rotations.
@export var rotatable := true
## Also allow the left-right mirror image of the pattern. The area flips
## with it. Combines with `rotatable`.
@export var mirrorable := false
## Affected tiles as offsets from the tile where the pattern ENDS, in the
## canonical orientation, written as in DESIGN.md: x to the right, y UP.
## "In front of the player" is the direction of the pattern's last move.
## An effect with its own `area` ignores this one.
@export var area: Array[Vector2i] = []
## Applied in order to the affected tiles.
@export var effects: Array[AbilityEffect] = []


func rotation_count() -> int:
	return 4 if rotatable else 1


## The area one effect uses: its own if it has one, otherwise the ability's.
func effect_area(effect: AbilityEffect) -> Array[Vector2i]:
	if effect != null and not effect.area.is_empty():
		return effect.area
	return area


## Every offset any effect of this ability touches (design convention, y up).
func combined_area() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for effect in effects:
		for offset in effect_area(effect):
			if not out.has(offset):
				out.append(offset)
	return out if not effects.is_empty() else area


## Area offsets in grid space (y down) for the given rotation. With `effect`
## the area of that effect, without it the combined area of all effects.
## `mirrored` flips the area left-right before it is rotated.
func area_offsets(rotation: int, effect: AbilityEffect = null, mirrored := false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for offset in (effect_area(effect) if effect != null else combined_area()):
		out.append(Grid.orient(offset, rotation, mirrored))
	return out


## The pattern as grid offsets (y down) in the canonical orientation.
func sequence_offsets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for offset in sequence:
		out.append(Grid.design_to_grid(offset))
	return out


## True if moves by `move_offsets` (y up) can walk the pattern in at least
## one orientation the ability allows.
func is_walkable_with(move_offsets: Array[Vector2i]) -> bool:
	for mirrored: bool in ([false, true] if mirrorable else [false]):
		for rotation in rotation_count():
			var oriented := func(offset: Vector2i) -> bool:
				return move_offsets.has(Grid.design_to_grid(Grid.orient(offset, rotation, mirrored)))
			if sequence.all(oriented):
				return true
	return false


## The pattern in words: "Up, Up-Right, Stay".
func sequence_text() -> String:
	var names: PackedStringArray = []
	for offset in sequence:
		names.append(Grid.offset_name(offset))
	return ", ".join(names)


func area_tiles(anchor: Vector2i, rotation: int, effect: AbilityEffect = null, mirrored := false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for offset in area_offsets(rotation, effect, mirrored):
		out.append(anchor + offset)
	return out


func describe() -> String:
	var parts: PackedStringArray = []
	for effect in effects:
		if effect != null:
			parts.append(effect.describe())
	return ", ".join(parts)


## Independent runtime copy, so upgrades never touch the data file.
func instantiate() -> AbilityDef:
	var copy: AbilityDef = duplicate()
	var own_effects: Array[AbilityEffect] = []
	for effect in effects:
		if effect != null:
			own_effects.append(effect.duplicate())
	copy.effects = own_effects
	copy.sequence = sequence.duplicate()
	copy.area = area.duplicate()
	return copy

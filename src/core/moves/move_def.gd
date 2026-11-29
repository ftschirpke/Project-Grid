class_name MoveDef
extends Resource
## A kind of move the player can make: the tiles it can take them to. The
## ordinary step, standing still, a diagonal step and a knight jump are all
## data of this type (data/moves). Every move costs one move of the turn.

@export var id: StringName
@export var display_name := ""
## Where the move can take the player, as offsets from their tile, written
## like ability areas: x to the right, y UP. (0, 0) is standing still.
@export var offsets: Array[Vector2i] = []
## Off: the tiles the move passes over must be free (no wall, no enemy).
## On: only the landing tile counts.
@export var jumps := false


## True if this move can take the player by `grid_offset` (y down).
func allows(grid_offset: Vector2i) -> bool:
	return offsets.has(Grid.design_to_grid(grid_offset))


## The offsets in grid space (y down).
func grid_offsets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for offset in offsets:
		out.append(Grid.design_to_grid(offset))
	return out


## The ordinary step in the four directions.
static func step() -> MoveDef:
	var move := MoveDef.new()
	move.id = &"step"
	move.display_name = "Step"
	move.offsets = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)] as Array[Vector2i]
	return move

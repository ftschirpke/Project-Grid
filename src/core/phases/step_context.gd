class_name StepContext
extends RefCounted
## Per-step scratch data handed from phase to phase.

## False for a passed turn (boxed in): no move is made.
var is_move := false
## Grid offset the player moves by; (0, 0) is standing still.
var offset := Vector2i.ZERO
var target := GameState.NO_TILE
## False on the extra steps spent wading into slow terrain.
var completes_move := false
## True on the last step of a turn; `turn_end_only` phases run only then.
var ends_turn := true
## Set by the move phase once the player actually changed tile.
var moved := false

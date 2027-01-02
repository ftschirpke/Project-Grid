class_name PlayerMovePhase
extends StepPhase
## Step 1: the player moves and the move is appended to the history.


func run(state: GameState, ctx: StepContext) -> void:
	if not ctx.is_move or not ctx.completes_move:
		return
	if ctx.offset != Vector2i.ZERO and not state.can_player_enter(ctx.target):
		return
	state.history.moves.append(ctx.offset)
	state.move_player(ctx.target)
	ctx.moved = true

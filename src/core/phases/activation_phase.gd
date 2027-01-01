class_name ActivationPhase
extends StepPhase
## Enemies that see the player become alerted. Runs after vision, at the end
## of the step, so an enemy that has just noticed the player first fights on
## the next step.


func run(state: GameState, _ctx: StepContext) -> void:
	state.update_awareness()

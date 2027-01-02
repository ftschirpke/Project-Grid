class_name Unit
extends RefCounted
## Runtime state of the player or of one enemy.

var is_player := false
var def: EnemyDef ## null for the player
var pos := Vector2i.ZERO
var prev_pos := Vector2i.ZERO ## position at the start of the current step
var hp := 1
var max_hp := 1
## Blocks this many points of damage before health is lost.
var shield := 0
var stun := 0 ## number of actions this unit will skip
var alerted := false
var last_seen := GameState.NO_TILE
var unseen_steps := 0
var post := GameState.NO_TILE
## Free per-unit storage for behaviours (cooldowns, timers).
var memory: Dictionary = {}
## Tiles this unit has marked for an attack on its next action.
var telegraph: Array[Vector2i] = []
## Damage the telegraphed attack will deal (0 if unknown).
var telegraph_damage := 0
## Tiles the telegraphed attack pushes whoever it hits (0: no push), the
## direction (ZERO: away from this unit) and the damage of a slam.
var telegraph_push := 0
var telegraph_push_dir := Vector2i.ZERO
var telegraph_impact := 0
## Actions this unit still waits before its telegraphed attack strikes (0:
## on its next action).
var telegraph_wait := 0
## Progress of a multi-step move into slow terrain.
var wade_target := GameState.NO_TILE
var wade_progress := 0


func is_alive() -> bool:
	return hp > 0


func display_name() -> String:
	if is_player:
		return "Player"
	return def.display_name if def != null else "Enemy"

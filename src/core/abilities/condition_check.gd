class_name ConditionCheck
extends RefCounted
## Everything an AbilityCondition may look at for one possible trigger.
## The tile where the pattern ends.
var anchor := Vector2i.ZERO
## Orientation the pattern matched in.
var rotation := 0
var mirrored := false
## Ammo in the player's hand by weapon id (the preview passes a copy with what
## earlier abilities of the same move would use up).
var ammo: Dictionary = {}
## The move history including the completing move (grid offsets, y down,
## as GameState.history), the history index of the pattern's first move,
## and that of the current turn's first move.
var history: Array[Vector2i] = []
var start_index := 0
var turn_start := 0

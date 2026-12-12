class_name Rarity
extends Resource

@export var id: StringName
@export var display_name := ""
@export_range(0.0, 1000.0, 0.5) var roll_weight := 1.0
@export var color := Color.WHITE

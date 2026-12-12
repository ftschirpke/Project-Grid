class_name PlayerConfig
extends Resource

@export_range(1, 99) var max_health := 3
@export var vision_radius := 6.0
@export var color := Color(0.05, 0.3, 0.9)
@export var weapons: Array[WeaponDef] = []
@export_range(1, 4) var max_weapons := 1
## Only read from designs saved when the player could have abilities without
## a weapon; Design.upgrade() turns it into a weapon and empties it.
@export_storage var starting_abilities: Array[AbilityDef] = []
@export var classes: Array[ClassDef] = []
@export_range(1, 4) var max_classes := 2
## Only read from designs saved before classes existed; Design.upgrade()
## turns it into a class and empties it.
@export_storage var moves: Array[MoveDef] = []


func move_list() -> Array[MoveDef]:
	var out: Array[MoveDef] = []
	for player_class in classes:
		for move in player_class.moves:
			if move != null and not out.has(move):
				out.append(move)
	return out

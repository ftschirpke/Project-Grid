class_name FixedRoomSource
extends RoomSource

@export_file("*.txt") var room_file := ""


func make_room(_context: RoomContext) -> String:
	return FileAccess.get_file_as_string(room_file)

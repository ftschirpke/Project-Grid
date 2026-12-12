class_name Ui
extends RefCounted

const HEADING_FONT_SIZE := 18
const NOTE_FONT_SIZE := 12
const NOTE_TINT := Color(1, 1, 1, 0.6)
const NOTE_MIN_WIDTH := 240.0
const SIDES: Array[String] = ["left", "right", "top", "bottom"]


static func margin(amount: int) -> MarginContainer:
	var container := MarginContainer.new()
	for side in SIDES:
		container.add_theme_constant_override("margin_" + side, amount)
	return container


static func button(text: String, pressed: Callable) -> Button:
	var out := Button.new()
	out.text = text
	out.focus_mode = Control.FOCUS_NONE
	out.pressed.connect(pressed)
	return out


static func check(text: String, on: bool, toggled: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = on
	box.focus_mode = Control.FOCUS_NONE
	box.toggled.connect(toggled)
	return box


static func heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", HEADING_FONT_SIZE)
	return label


static func note(text: String, min_width := NOTE_MIN_WIDTH) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", NOTE_FONT_SIZE)
	label.modulate = NOTE_TINT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = min_width
	return label


static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

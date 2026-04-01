extends Control
class_name Pencil

const status_on = preload("res://assets/On.svg")
const status_off = preload("res://assets/Off.svg")

const font_color_off: LabelSettings = preload("res://font_buttons.tres")
const font_color_on: LabelSettings = preload("res://font_buttons_on.tres") 

var pencil_mode: bool = false

signal pencil_pressed()

func _on_button_toggled(toggled_on: bool) -> void:
	pencil_mode = toggled_on
	$Button/OnOff/Label.text = "ВКЛ" if pencil_mode else "ВЫКЛ"
	if pencil_mode:
		$Button/OnOff.texture = status_on
		$Title.label_settings = font_color_on
	else:
		$Button/OnOff.texture = status_off
		$Title.label_settings = font_color_off
	pencil_pressed.emit()

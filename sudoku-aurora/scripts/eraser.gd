extends Control
class_name Eraser

signal eraser_pressed()

func _on_texture_button_pressed() -> void:
	eraser_pressed.emit()

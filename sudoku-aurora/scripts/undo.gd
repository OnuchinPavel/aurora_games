extends Control
class_name Undo

signal undo_pressed()

func _on_button_pressed() -> void:
	undo_pressed.emit()

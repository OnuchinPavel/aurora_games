extends Node2D

signal restart

func _on_restart_button_pressed():
	restart.emit()

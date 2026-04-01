@tool
extends Node2D

@export var distribute_on_line: bool = false:
	set(value):
		if value and Engine.is_editor_hint():
			_distribute_children()
		distribute_on_line = false

@export_range(0, 10000) var start_x: float = 0.0
@export_range(0, 10000) var end_x: float = 1080.0

func _distribute_children():
	var children_to_distribute = []
	
	# Собираем все дочерние Node2D
	for child in get_children():
		if child is Node2D:
			children_to_distribute.append(child)
	
	var count = children_to_distribute.size()
	if count < 2:
		print("Нужно минимум 2 дочерних объекта")
		return
	
	# Равномерное распределение
	var step = (end_x - start_x) / (count + 1)
	for i in range(count):
		children_to_distribute[i].position.x = start_x + (i + 1) * step
	print("Распределено %d объектов от %.0f до %.0f" % [count, start_x, end_x])

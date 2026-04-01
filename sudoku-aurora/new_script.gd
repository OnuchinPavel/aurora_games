@tool
extends EditorScript

func _run():
	# Получаем выбранные узлы
	var selected_nodes = EditorInterface.get_selection().get_selected_nodes()
	
	
	# Распределяем от 0 до 1080 равномерно
	var start_pos = 0.0
	var end_pos = 1080.0
	var step = (end_pos - start_pos) / (selected_nodes.size() - 1 + 2)
	start_pos += step
	
	for i in range(selected_nodes.size()):
		var node = selected_nodes[i]
		if node is Node2D:
			node.position.x = start_pos + i * step
			print("Объект %s на позиции x = %.1f" % [node.name, node.position.x])
		elif node is Control:
			node.position.x = start_pos + i * step

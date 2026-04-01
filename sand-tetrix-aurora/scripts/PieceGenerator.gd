class_name PieceGenerator

# Пути к сценам фигур
var PIECE_SCENES = [
	"res://pieces/long.tscn",      
	"res://pieces/z_left.tscn",        
	"res://pieces/z_right.tscn",       
	"res://pieces/quad.tscn",          
	"res://pieces/l_left.tscn",        
	"res://pieces/l_right.tscn",       
	"res://pieces/cross.tscn",
]

var EXTRA_PIECE_SCENES = [
	"res://pieces/long2.tscn",      
	"res://pieces/z_left2.tscn",        
	"res://pieces/z_right2.tscn",       
	"res://pieces/quad2.tscn",          
	"res://pieces/l_left2.tscn",        
	"res://pieces/l_right2.tscn",       
	"res://pieces/cross2.tscn",
]

const MAX_COLORS = 3

var use_two_colors = randf() > 0.9

var current_piece_id: int = -1
var current_piece_data: Dictionary = {}
var current_is_extra: bool = false

var next_piece_id: int = -1
var next_piece_data: Dictionary = {}
var next_is_extra: bool = false


func initialize():
	"""Инициализирует генератор с текущей и следующей фигурой"""
	
	# Генерируем текущую фигуру
	var current_piece_info = _generate_random_piece()
	current_piece_id = current_piece_info.piece_id
	current_is_extra = current_piece_info.is_extra
	current_piece_data = current_piece_info.piece_data
	
	# Генерируем следующую фигуру
	var next_piece_info = _generate_random_piece()
	next_piece_id = next_piece_info.piece_id
	next_is_extra = next_piece_info.is_extra
	next_piece_data = next_piece_info.piece_data


func _generate_random_piece() -> Dictionary:
	"""
	Генерирует случайную фигуру (обычную или extra) с учётом количества собранных линий.
	Возвращает словарь с piece_id, is_extra и piece_data
	"""
	var lines = GlobalStats.lines
	var is_extra = false
	var piece_id = -1
	var piece_data = {}
	
	# Получаем шанс выпадения extra фигуры на основе линий
	var extra_chance = _get_extra_piece_chance(lines)
	
	# Решаем, будет ли это extra фигура
	if extra_chance > 0 and randf() * 100.0 < extra_chance:
		is_extra = true
		# Выбираем случайную extra фигуру
		piece_id = randi_range(0, EXTRA_PIECE_SCENES.size() - 1)
		# Extra фигуры всегда имеют 2 цвета
		var colors = _generate_unique_colors(2)
		piece_data = _load_piece(colors, piece_id, true)
	else:
		# Обычная фигура
		is_extra = false
		piece_id = randi_range(0, PIECE_SCENES.size() - 1)
		# Обычные фигуры имеют 1 или 2 цвета (50/50)
		var use_two_colors = randf() > 0.5
		var colors = _generate_unique_colors(2 if use_two_colors else 1)
		piece_data = _load_piece(colors, piece_id, false)
	
	return {
		"piece_id": piece_id,
		"is_extra": is_extra,
		"piece_data": piece_data
	}


func _get_extra_piece_chance(lines: int) -> float:
	"""
	Возвращает шанс выпадения extra фигуры в процентах на основе количества собранных линий.
	Каждая линия = +1% к шансу
	Максимум: 50%
	
	Примеры:
	0 линий: 0%
	10 линий: 10%
	33 линии: 33%
	50 линий: 50%
	69 линий: 50% (максимум)
	"""
	if lines <= 0:
		return 0.0
	
	# 1 линия = 1%, но не больше 50%
	return min(float(lines), 50.0) / 2.0


func _extract_cells_from_tilemap(piece_node: Node) -> Dictionary:
	"""
	Извлекает клетки из всех TileMapLayer'ов в сцене фигуры.
	Поддерживает как одноцветные (1 слой), так и многоцветные фигуры (2+ слоёв).
	"""
	
	# Находим все TileMapLayer'ы
	var tilemaps = []
	_find_tilemaplayers(piece_node, tilemaps)
	
	if tilemaps.is_empty():
		push_error("Не найдено ни одного TileMapLayer в сцене фигуры")
		return {"cells_layers": [], "center": Vector2i.ZERO, "alternatives_layers": []}
	
	
	var cells_layers = []
	var alternatives_layers = []
	
	# Границы для общего bounding box всех слоёв
	var min_x = null
	var max_x = null
	var min_y = null
	var max_y = null
	
	# Извлекаем данные из каждого слоя
	for tilemap in tilemaps:
		var used_cells = tilemap.get_used_cells()
		
		if used_cells.is_empty():
			push_warning("TileMapLayer не содержит ячеек, пропускаем")
			continue
		
		var layer_cells = []
		var layer_alternatives = []
		
		for cell_pos in used_cells:
			var cell_vec = Vector2i(cell_pos.x, cell_pos.y)
			layer_cells.append(cell_vec)
			
			# Обновляем общие границы для всех слоёв
			if min_x == null:
				min_x = cell_vec.x
				max_x = cell_vec.x
				min_y = cell_vec.y
				max_y = cell_vec.y
			else:
				min_x = mini(min_x, cell_vec.x)
				max_x = maxi(max_x, cell_vec.x)
				min_y = mini(min_y, cell_vec.y)
				max_y = maxi(max_y, cell_vec.y)
			
			# Получаем alternative tile
			var alternative_tile = tilemap.get_cell_alternative_tile(cell_pos)
			layer_alternatives.append(alternative_tile)
		
		cells_layers.append(layer_cells)
		alternatives_layers.append(layer_alternatives)
	
	
	# Проверяем, что нашли хотя бы одну клетку
	if min_x == null:
		push_error("Нет клеток во всех слоях")
		return {"cells_layers": [], "center": Vector2i.ZERO, "alternatives_layers": []}
	
	# Вычисляем общий центр по объединённому bounding box
	var center = Vector2i((min_x + max_x) / 2, (min_y + max_y) / 2)
	
	
	return {
		"cells_layers": cells_layers,
		"center": center,
		"alternatives_layers": alternatives_layers
	}

func _find_tilemaplayers(node: Node, result: Array):
	"""Рекурсивно находит все TileMapLayer в узле"""
	if node is TileMapLayer:
		result.append(node)
	
	for child in node.get_children():
		_find_tilemaplayers(child, result)


func _load_piece(color_ids: Array, piece_id: int, is_extra: bool) -> Dictionary:
	"""
	Загружает фигуру с указанными цветами.
	color_ids - массив из 1-2 цветов для слоёв фигуры
	is_extra - флаг, определяющий откуда загружать фигуру (PIECE_SCENES или EXTRA_PIECE_SCENES)
	"""
	var scene_path = ""
	
	if is_extra:
		scene_path = EXTRA_PIECE_SCENES[piece_id]
	else:
		scene_path = PIECE_SCENES[piece_id]
	
	var piece_scene = load(scene_path)
	
	if piece_scene == null:
		push_error("Не удалось загрузить сцену: " + scene_path)
		return {"ids": [], "cells_layers": [], "center": Vector2i.ZERO, "alternatives_layers": []}
	
	var piece_instance = piece_scene.instantiate()
	var cells_data = _extract_cells_from_tilemap(piece_instance)
	piece_instance.queue_free()
	
	# Если слоёв больше чем цветов, используем первый цвет
	# Если цветов больше чем слоёв, используем только нужное количество цветов
	var actual_color_ids = []
	for i in range(cells_data.cells_layers.size()):
		if i < color_ids.size():
			actual_color_ids.append(color_ids[i])
		else:
			actual_color_ids.append(color_ids[0])
	
	return {
		"ids": actual_color_ids,  # Массив цветов
		"cells_layers": cells_data.cells_layers,
		"center": cells_data.center,
		"alternatives_layers": cells_data.alternatives_layers
	}


func _generate_unique_colors(count: int) -> Array:
	"""Генерирует массив уникальных случайных цветов"""
	var colors = []
	var available = range(0, MAX_COLORS + 1)  # 0 до MAX_COLORS включительно
	
	for i in range(count):
		if available.is_empty():
			# Если закончились уникальные цвета, начинаем заново
			available = range(0, MAX_COLORS + 1)
		
		var index = randi_range(0, available.size() - 1)
		var color = available[index]
		colors.append(color)
		available.remove_at(index)
	
	return colors


func get_current_piece() -> Dictionary:
	"""Возвращает данные текущей фигуры"""
	return {
		"ids": current_piece_data.ids.duplicate(),
		"cells_layers": _duplicate_2d_array(current_piece_data.cells_layers),
		"center": current_piece_data.center,
		"alternatives_layers": _duplicate_2d_array(current_piece_data.alternatives_layers)
	}


func get_next_piece() -> Dictionary:
	"""Возвращает данные следующей фигуры"""
	return {
		"ids": next_piece_data.ids.duplicate(),
		"cells_layers": _duplicate_2d_array(next_piece_data.cells_layers),
		"center": next_piece_data.center,
		"alternatives_layers": _duplicate_2d_array(next_piece_data.alternatives_layers)
	}


func _duplicate_2d_array(array: Array) -> Array:
	"""Глубокое копирование двумерного массива"""
	var result = []
	for sub_array in array:
		result.append(sub_array.duplicate())
	return result


func advance_queue():
	"""Продвигает очередь (используется когда фигура упала)"""
	# Сдвигаем: next становится current
	current_piece_id = next_piece_id
	current_piece_data = next_piece_data.duplicate(true)
	current_is_extra = next_is_extra
	
	# Генерируем новую следующую фигуру
	var next_piece_info = _generate_random_piece()
	next_piece_id = next_piece_info.piece_id
	next_is_extra = next_piece_info.is_extra
	next_piece_data = next_piece_info.piece_data

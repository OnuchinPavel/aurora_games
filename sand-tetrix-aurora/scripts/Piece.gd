extends Node2D
class_name Piece

# ============================================
# УПРАВЛЯЕМАЯ ФИГУРА (БЫСТРЫЙ ВИРТУАЛЬНЫЙ СТИК)
# ============================================

var current_cells: Array
var old_cells: Array
var current_position: Vector2i
var old_position: Vector2i

var tile_numbers: Array = []
var cells_layers: Array = []
var old_cells_layers: Array = []
var piece_center: Vector2i = Vector2i.ZERO

# ============================================
# УПРАВЛЕНИЕ С ДИНАМИЧЕСКОЙ ЧУВСТВИТЕЛЬНОСТЬЮ
# ============================================

# Начальная точка касания (anchor для стика)
var touch_anchor: Vector2 = Vector2.ZERO

# Текущая позиция пальца
var touch_current: Vector2 = Vector2.ZERO

# Время начала касания (для детекта тапа)
var touch_start_time: float = 0.0

# Флаг активного касания
var is_touching: bool = false

# Динамически вычисляемая чувствительность
var pixels_per_tile: float = 10.0

# Коэффициент усиления (75% экрана = 100% поля)
# 1.0 / 0.75 = 1.333
var sensitivity_multiplier: float = 1.33

# Константы для свайпа вниз (hard drop)
const base_vertical_threshold: float = 200.0
const max_swipe_duration: float = 0.2

# ============================================
# ВЕРТИКАЛЬНОЕ ДВИЖЕНИЕ (автопадение)
# ============================================

var fall_accumulator: float = 0.0
var fall_speed: float = 2.0
var fast_fall_speed: float = 75.0
var is_hard_dropping: bool = false

signal piece_moved(direction: Vector2i)

# ============================================
# ИНИЦИАЛИЗАЦИЯ
# ============================================

func _ready():
	# Устанавливаем начальную скорость падения
	fall_speed = 6.0 + (1 - GlobalStats.fall_time) * 2
	fall_speed = min(fall_speed, 10.0)
	
	# Вычисляем оптимальную чувствительность на основе размера экрана
	_calculate_sensitivity()

func _calculate_sensitivity():
	"""Вычисляет чувствительность на основе размера экрана и игрового поля"""
	
	# Получаем размер viewport (экрана)
	var screen_width = get_viewport().get_visible_rect().size.x
	
	# Получаем ширину игрового поля в тайлах
	var parent = get_parent()
	var field_width_tiles = 80  # По умолчанию
	
	if parent and parent is SandTetrix:
		# Вычисляем точную ширину поля
		field_width_tiles = parent.UPPER_BOUNDS.x - parent.LOWER_BOUNDS.x + 1
	
	# Расчет: 75% экрана должно соответствовать 100% поля
	# pixels_per_tile = (screen_width * 0.75) / field_width_tiles
	var usable_screen = screen_width * 0.75
	pixels_per_tile = usable_screen / field_width_tiles
	
	# Применяем коэффициент усиления
	pixels_per_tile /= sensitivity_multiplier
	
	# Учитываем масштаб
	pixels_per_tile *= GlobalStats.global_scale
	
	print("Чувствительность: ", pixels_per_tile, " пикселей на тайл")
	print("Ширина экрана: ", screen_width, "px, Ширина поля: ", field_width_tiles, " тайлов")

# ============================================
# ОСНОВНОЙ ЦИКЛ
# ============================================

func _process(delta: float):
	# 1. Обработка автоматического падения
	_process_falling(delta)
	
	# 2. Обработка виртуального стика
	if is_touching:
		_process_virtual_stick()

# ============================================
# ВЕРТИКАЛЬНОЕ ДВИЖЕНИЕ
# ============================================

func _process_falling(delta: float):
	"""Обработка автоматического падения"""
	var current_fall_speed = fast_fall_speed if is_hard_dropping else fall_speed
	
	fall_accumulator += delta * current_fall_speed
	
	while fall_accumulator >= 1.0:
		fall_accumulator -= 1.0
		current_position += Vector2i.DOWN
		emit_signal("piece_moved", Vector2i.DOWN)

# ============================================
# ВИРТУАЛЬНЫЙ СТИК
# ============================================

func _process_virtual_stick():
	"""Обрабатывает движение фигуры на основе отклонения пальца от anchor"""
	
	# Вычисляем отклонение пальца от начальной точки
	var delta_x = touch_current.x - touch_anchor.x
	
	# Проверяем превысили ли порог для движения
	if abs(delta_x) >= pixels_per_tile:
		# Считаем сколько шагов нужно сделать
		var steps = int(abs(delta_x) / pixels_per_tile)
		
		# Ограничиваем максимум шагов за кадр (для безопасности)
		steps = min(steps, 5)
		
		# Двигаем фигуру
		for i in range(steps):
			if delta_x > 0:
				current_position += Vector2i.RIGHT
				emit_signal("piece_moved", Vector2i.RIGHT)
			else:
				current_position += Vector2i.LEFT
				emit_signal("piece_moved", Vector2i.LEFT)
		
		# ВАЖНО: Сдвигаем anchor на количество пройденных шагов
		# Оставляем остаток для следующего кадра
		var moved_distance = steps * pixels_per_tile
		if delta_x > 0:
			touch_anchor.x += moved_distance
		else:
			touch_anchor.x -= moved_distance

# ============================================
# СЕНСОРНОЕ УПРАВЛЕНИЕ
# ============================================

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_handle_touch_start(event.position)
		else:
			if is_touching:
				_handle_touch_release(event.position)
			is_touching = false
	
	elif event is InputEventScreenDrag and is_touching:
		_handle_touch_drag(event.position)

func _handle_touch_start(pos: Vector2):
	"""Начало касания - устанавливаем anchor"""
	touch_anchor = pos
	touch_current = pos
	touch_start_time = Time.get_ticks_msec() / 1000.0
	is_touching = true

func _handle_touch_drag(pos: Vector2):
	"""Обработка перемещения пальца"""
	# Обновляем текущую позицию
	touch_current = pos
	
	# Проверяем быстрый свайп вниз для hard drop
	var delta_y = pos.y - touch_anchor.y
	var vertical_threshold = base_vertical_threshold * GlobalStats.global_scale
	
	var current_time = Time.get_ticks_msec() / 1000.0
	var swipe_duration = current_time - touch_start_time
	
	# Быстрый свайп вниз - hard drop
	if delta_y > vertical_threshold and swipe_duration < max_swipe_duration:
		is_hard_dropping = true
		is_touching = false
		return
	
	# Горизонтальное движение обрабатывается в _process_virtual_stick()

func _handle_touch_release(pos: Vector2):
	"""Обработка отпускания - фигура перестает двигаться"""
	var current_time = Time.get_ticks_msec() / 1000.0
	var tap_duration = current_time - touch_start_time
	
	# Быстрый тап - поворот
	if tap_duration < 0.2:
		var delta = pos - touch_anchor
		# Тап только если палец почти не двигался
		if delta.length() < 50 * GlobalStats.global_scale:
			_rotate_clockwise()

# ============================================
# ПОВОРОТ
# ============================================

func _rotate_clockwise():
	"""Поворачивает фигуру на 90° по часовой стрелке"""
	if cells_layers.is_empty():
		return
	
	# Проверяем, что есть хотя бы одна клетка
	var has_cells = false
	for layer in cells_layers:
		if not layer.is_empty():
			has_cells = true
			break
	
	if not has_cells:
		return
	
	# Вычисляем границы для ВСЕХ слоёв вместе
	var min_x = null
	var max_x = null
	var min_y = null
	var max_y = null
	
	for layer in cells_layers:
		for cell in layer:
			if min_x == null:
				min_x = cell.x
				max_x = cell.x
				min_y = cell.y
				max_y = cell.y
			else:
				min_x = mini(min_x, cell.x)
				max_x = maxi(max_x, cell.x)
				min_y = mini(min_y, cell.y)
				max_y = maxi(max_y, cell.y)
	
	# Центр фигуры по всем слоям
	var center_x = float(min_x + max_x) / 2.0
	var center_y = float(min_y + max_y) / 2.0
	
	# Поворачиваем каждый слой
	var new_layers = []
	for layer in cells_layers:
		var new_layer = []
		for cell in layer:
			# Переносим в локальные координаты
			var local_x = float(cell.x) - center_x
			var local_y = float(cell.y) - center_y
			
			# Поворот на 90° по часовой стрелке: (x, y) -> (y, -x)
			var new_local_x = local_y
			var new_local_y = -local_x
			
			# Возвращаем в мировые координаты
			new_layer.append(Vector2i(roundi(new_local_x + center_x), roundi(new_local_y + center_y)))
		
		new_layers.append(new_layer)
	
	cells_layers = new_layers
	
	# Обновляем current_cells для совместимости
	_update_current_cells_from_layers()
	
	emit_signal("piece_moved", Vector2i.ZERO)

func _update_current_cells_from_layers():
	"""Обновляет current_cells из всех слоев"""
	current_cells.clear()
	for layer in cells_layers:
		for cell in layer:
			if not current_cells.has(cell):
				current_cells.append(cell)

# ============================================
# КЛАВИАТУРНОЕ УПРАВЛЕНИЕ (опционально)
# ============================================

func _input(event: InputEvent):
	"""Клавиатурное управление для тестирования на ПК"""
	if not is_touching:  # Только если не используем сенсорное управление
		if event.is_action_pressed("ui_left"):
			current_position += Vector2i.LEFT
			emit_signal("piece_moved", Vector2i.LEFT)
		elif event.is_action_pressed("ui_right"):
			current_position += Vector2i.RIGHT
			emit_signal("piece_moved", Vector2i.RIGHT)
		elif event.is_action_pressed("ui_up"):
			_rotate_clockwise()
		elif event.is_action_pressed("ui_down"):
			is_hard_dropping = true

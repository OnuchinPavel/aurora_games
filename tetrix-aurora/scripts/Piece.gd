extends Node2D
class_name Piece

const base_horizontal_threshold = 80
const base_vertical_threshold = 400
const base_upward_threshold = 200
const max_swipe_duration = 0.1

var is_hard_dropping: bool = false  # Флаг быстрого падения
var total_drag_distance: float = 0.0  # Общая дистанция движения пальца

var current_cells
var old_cells
var current_position: Vector2i
var old_position: Vector2i
var tile_number: int

var touch_start_pos: Vector2 = Vector2.ZERO
var touch_start_time: float = 0.0
var is_touching: bool = false
var mouse_start_pos: Vector2 = Vector2.ZERO
var is_fast_falling: bool = false
var normal_fall_speed: float = 2.0  # Оригинальная скорость падения
var fall_y: float = 0
var piece_start_y: int = 0  # НОВАЯ: Y позиция фигуры в момент начала касания
var target_y: int = -10  # НОВАЯ: Целевая Y позиция для движения

var soft_drop_cells: int = 0  # Счетчик клеток для soft drop
var hard_drop_cells: int = 0  # Счетчик клеток для hard drop
var drop_start_y: int = 0      # Начальная Y позиция для подсчета drop


signal piece_moved(direction:Vector2i)
signal hold_requested()  # Новый сигнал для запроса hold

func initialize():
	touch_start_pos = Vector2.ZERO
	touch_start_time = 0.0
	is_touching = false
	mouse_start_pos = Vector2.ZERO
	is_hard_dropping = false  # Сбрасываем флаг hard drop
	total_drag_distance = 0.0  # Сбрасываем дистанцию
	soft_drop_cells = 0
	hard_drop_cells = 0
	drop_start_y = current_position.y


func _process(delta):
	var moved = Vector2i(0, 0)
	if Input.is_action_just_pressed("left"):
		moved = Vector2i.LEFT
		$horizontal_timer.start()
	if Input.is_action_just_pressed("right"):
		moved = Vector2i.RIGHT
		$horizontal_timer.start()
	if Input.is_action_just_pressed("down"):
		moved = Vector2i.DOWN
		$vertical_timer.start()
	if Input.is_action_just_pressed("accept"):
		is_hard_dropping = true
		$fall_down_timer.wait_time = 0.01
		$fall_down_timer.start()
	if Input.is_action_just_pressed("up"):
		rotate_clockwise()
	if moved != Vector2i(0,0):
		current_position += moved
		emit_signal("piece_moved", moved)


func _unhandled_input(event: InputEvent):
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_start_pos = event.position
			touch_start_time = Time.get_ticks_msec() / 1000.0
			is_touching = true
			total_drag_distance = 0.0  # Сбрасываем дистанцию
			# Запоминаем Y позицию фигуры в момент начала касания
			piece_start_y = current_position.y
			target_y = current_position.y
		else:
			# Палец отпущен - останавливаем движение вниз
			if is_touching:
				_handle_touch_release()
			is_touching = false
			# Устанавливаем целевую позицию = текущей, чтобы остановить движение
			target_y = current_position.y
	
	# Обработка движения пальца
	if event is InputEventScreenDrag:
		if not is_hard_dropping:  # Блокируем управление при hard drop
			_handle_touch_drag(event.position)
	
	# Обработка мыши
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			mouse_start_pos = event.position
			touch_start_pos = event.position
			touch_start_time = Time.get_ticks_msec() / 1000.0
			is_touching = true
			total_drag_distance = 0.0  # Сбрасываем дистанцию
			# Запоминаем Y позицию фигуры в момент начала касания
			piece_start_y = current_position.y
			target_y = current_position.y
		elif not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if is_touching:
				_handle_touch_release()
			is_touching = false
			# Устанавливаем целевую позицию = текущей, чтобы остановить движение
			target_y = current_position.y
	
	if event is InputEventMouseMotion and is_touching:
		if not is_hard_dropping:  # Блокируем управление при hard drop
			_handle_touch_drag(event.position)

func _handle_touch_drag(current_pos: Vector2):
	# Получаем разницу в движении
	var delta_x = current_pos.x - touch_start_pos.x
	var delta_y = current_pos.y - touch_start_pos.y
	
	# Обновляем общую дистанцию движения пальца
	var current_drag_distance = sqrt(delta_x * delta_x + delta_y * delta_y)
	total_drag_distance = max(total_drag_distance, current_drag_distance)
	
	# Пороги для срабатывания движения (в пикселях)
	var horizontal_threshold = base_horizontal_threshold * GlobalStats.global_scale
	var upward_threshold = base_upward_threshold * GlobalStats.global_scale
	var vertical_threshold = base_vertical_threshold * GlobalStats.global_scale
	
	# Время с начала касания
	var current_time = Time.get_ticks_msec() / 1000.0
	var swipe_duration = current_time - touch_start_time
  # Максимальное время для свайпа (в секундах)
	
	# Свайп вверх для hold (быстрое движение)
	if delta_y < -upward_threshold and swipe_duration < max_swipe_duration:
		emit_signal("hold_requested")
		touch_start_pos = current_pos
		is_touching = false
		return
	
	# Свайп вниз для быстрого падения (hard drop) - только если быстрое движение
	if delta_y > vertical_threshold and swipe_duration < max_swipe_duration:
		is_hard_dropping = true  # Активируем флаг hard drop
		$fall_down_timer.wait_time = 0.01
		$fall_down_timer.start()
		is_touching = false
		return
	
	# Горизонтальное движение (влево/вправо)
	if abs(delta_x) > horizontal_threshold:
		if delta_x > 0:
			current_position += Vector2i.RIGHT
			emit_signal("piece_moved", Vector2i.RIGHT)
		else:
			current_position += Vector2i.LEFT
			emit_signal("piece_moved", Vector2i.LEFT)
		touch_start_pos.x = current_pos.x
	
	# Вертикальное движение вниз
	# Вычисляем сколько клеток вниз провели пальцем
	# 80 - это размер клетки (tile size)
	var tiles_moved_down = int(delta_y / (80 * GlobalStats.global_scale))
	
	# Только если провели хотя бы на 1 клетку вниз
	if tiles_moved_down > 0: 
		# Вычисляем целевую позицию
		target_y = piece_start_y + tiles_moved_down
		# Запускаем таймер если еще не запущен
		if not $vertical_timer.is_stopped():
			return
		$vertical_timer.wait_time = 0.05
		$vertical_timer.start()

func _handle_touch_release():
	# Проверяем прошедшее время
	var current_time = Time.get_ticks_msec() / 1000.0
	var tap_duration = current_time - touch_start_time
	
	# Порог расстояния для определения тапа (в пикселях)
	var tap_distance_threshold = 50 * GlobalStats.global_scale
	
	# Быстрый тап (менее 0.2 секунды) И палец почти не двигался - поворот фигуры
	if tap_duration < 0.2 and total_drag_distance < tap_distance_threshold and not tile_number == 3 and not is_hard_dropping:
		rotate_clockwise()
		

func rotate_clockwise():
	# Сохраняем старое состояние ДО поворота для правильной отрисовки
	old_cells = []
	for cell in current_cells:
		old_cells.append(Vector2i(cell.x, cell.y))
	
	# Выполняем поворот
	for i in current_cells.size():
		var new_x = current_cells[i].y * -1
		current_cells[i].y = current_cells[i].x
		current_cells[i].x = new_x
	
	# Сигнал для проверки валидности с wall kicks
	emit_signal("piece_moved", Vector2i(0, 0))

func _fall_down_timer_timeout():
	if is_hard_dropping:
		hard_drop_cells += 1  # Увеличиваем счетчик hard drop
	current_position += Vector2i.DOWN
	emit_signal("piece_moved", Vector2i.DOWN)

func _on_horizontal_timer_timeout():
	var moved = Vector2i(0, 0)
	if Input.is_action_pressed("left"):
		moved = Vector2i.LEFT
	elif Input.is_action_pressed("right"):
		moved = Vector2i.RIGHT
	else:
		$horizontal_timer.wait_time = .2
		return
	$horizontal_timer.wait_time = .075
	$horizontal_timer.start()
	current_position += moved
	emit_signal("piece_moved", moved)

#func _on_vertical_timer_timeout():
	#if Input.is_action_pressed("down") or fall_y < current_position.y:
			#current_position += Vector2i.DOWN
			#emit_signal("piece_moved", Vector2i.DOWN)
			#$vertical_timer.wait_time = .08
			#$vertical_timer.start()
	#else:
		#$vertical_timer.wait_time = .2

func _on_vertical_timer_timeout():
	# Если есть активное нажатие клавиши вниз - стандартная логика (soft drop)
	if Input.is_action_pressed("down"):
		soft_drop_cells += 1  # Увеличиваем счетчик soft drop
		current_position += Vector2i.DOWN
		emit_signal("piece_moved", Vector2i.DOWN)
		$vertical_timer.wait_time = .08
		$vertical_timer.start()
		return
	
	# Если фигура еще не достигла целевой позиции - двигаем вниз (touch soft drop)
	if current_position.y < target_y:
		soft_drop_cells += 1  # Увеличиваем счетчик soft drop
		current_position += Vector2i.DOWN
		emit_signal("piece_moved", Vector2i.DOWN)
		$vertical_timer.start()
	else:
		# Достигли цели - останавливаем таймер
		$vertical_timer.stop()

func stop_timers():
	$horizontal_timer.stop()
	$vertical_timer.stop()
	$fall_down_timer.stop()

extends Control

const BASE_SCREEN = Vector2(1080, 1920)

# Настройки поля
@export var grid_width: int = 5
@export var grid_height: int = 8
@export var cell_size: int = 80
@export var cell_spacing: int = 4

# Сцена ячейки
var cell_scene: PackedScene = preload("res://scenes/cell.tscn")

# Двумерный массив ячеек
var grid: Array = []

# Выделенные ячейки для соединения
var selected_cells: Array[Cell] = []
var is_dragging: bool = false

# Текущая сумма выделенных ячеек
var current_chain_sum: int = 0
# Базовое значение цепочки (с которого начали)
var base_value: int = 0
# Минимальное значение (после повышения нельзя понижаться)
var min_value: int = 0

@onready var grid_container: Control = $GridContainer
@onready var line_container: Control = $LineContainer
@onready var score_label: Label = $ScoreLabel
@onready var best_score_label: Label = $BestScore
@onready var pause_screen: Control = $Pause
@onready var restart_button: TextureButton = $Pause/RestartButton
@onready var resume_button: TextureButton = $Pause/ResumeButton
@onready var close_button: TextureButton = $Pause/CloseButton
@onready var pause_button: TextureButton = $PauseButton
@onready var camera: Camera2D = $Camera2D

var is_paused: bool = false

# Линии для отрисовки пути
var line_segments: Array[Line2D] = []
var mouse_line: Line2D = null  # Линия от последней клетки до мыши
const LINE_WIDTH: float = 24.0

var score: int = 0
var best_score: int = 0
var is_animating: bool = false

const SAVE_PATH: String = "user://save.json"

# Пул значений для гене	рации новых клеток
var value_pool: Array[int] = [2, 4, 8, 16, 32, 64]
var pool_upgrade_count: int = 0  # Сколько раз пул был обновлён

const FALL_DURATION: float = 0.15  # Время падения на одну клетку
const DISAPPEAR_SCALE_UP: float = 1.2  # Увеличение при исчезновении
const DISAPPEAR_DURATION: float = 0.15  # Длительность анимации исчезновения
const MERGE_SCALE_UP: float = 1.3  # Увеличение при объединении
const MERGE_DURATION: float = 0.2  # Длительность анимации объединения



func _notification(what):
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		PycoLog.log_event_by_type("pause", {})
		Engine.max_fps = 1
		pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		PycoLog.log_event_by_type("resume", {})
		Engine.max_fps = 60
		resume()

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 60
	
	var screen_size = get_viewport().get_visible_rect().size
	var screen_width = screen_size.x
	var screen_height = screen_size.y
	
	# Вычисляем соотношения сторон
	var base_aspect = float(BASE_SCREEN.x) / float(BASE_SCREEN.y)
	var screen_aspect = float(screen_width) / float(screen_height)
	
	# Вычисляем коэффициенты масштабирования
	var width_scale = screen_width / BASE_SCREEN.x
	var height_scale = screen_height / BASE_SCREEN.y
	
	# Выбираем минимальный масштаб, чтобы вся игра поместилась на экране
	var zoom_factor = min(width_scale, height_scale)
	camera.position.x = BASE_SCREEN.x / 2
	camera.position.y = BASE_SCREEN.y / 2
	print(camera.position)
	# Применяем зум к камере
	camera.zoom = Vector2(zoom_factor, zoom_factor)

	_setup_grid()


	PycoLog.log_event_by_type("start", {})
	
	# Пытаемся загрузить сохранённую игру
	if not load_game():
		# Если сохранения нет - начинаем новую игру
		_fill_grid_initial()

	_update_score(0)  # Обновляем отображение (не добавляем очки)
	_update_best_score()
	_update_max_highlight()

	# Настройка паузы
	pause_screen.visible = false
	restart_button.pressed.connect(_on_restart_pressed)
	resume_button.pressed.connect(_on_resume_pressed)
	close_button.pressed.connect(_on_resume_pressed)
	pause_button.pressed.connect(_on_pause_pressed)

func _setup_grid() -> void:
	# Создаём сетку ячеек
	grid.clear()
	
	for y in range(grid_height):
		var row: Array = []
		for x in range(grid_width):
			var cell: Cell = cell_scene.instantiate()
			grid_container.add_child(cell)
			
			# Позиционируем ячейку
			cell.position = Vector2(
				x * (cell_size + cell_spacing),
				y * (cell_size + cell_spacing)
			)
			cell.grid_position = Vector2i(x, y)
			cell.custom_minimum_size = Vector2(cell_size, cell_size)
			cell.size = Vector2(cell_size, cell_size)
			
			# Подключаем сигналы
			cell.cell_pressed.connect(_on_cell_pressed)
			cell.cell_entered.connect(_on_cell_entered)
			
			row.append(cell)
		grid.append(row)

func _fill_grid_initial() -> void:
	# Заполняем поле начальными значениями
	for y in range(grid_height):
		for x in range(grid_width):
			grid[y][x].value = _get_random_value()

func _get_random_value() -> int:
	# Генерируем случайное значение из пула с весами
	# Меньшие значения (в начале пула) более вероятны
	var weights: Array[float] = []
	var total_weight: float = 0.0

	# Веса: первый элемент - 40%, второй - 30%, третий - 15%, остальные делят 15%
	var base_weights = [0.25, 0.25, 0.25]
	for i in range(value_pool.size()):
		var w: float
		if i < base_weights.size():
			w = base_weights[i]
		else:
			# Оставшиеся 15% делим между остальными элементами
			w = 0.15 / max(1, value_pool.size() - 3)
		weights.append(w)
		total_weight += w

	# Выбираем случайное значение по весам
	var rand = randf() * total_weight
	var cumulative: float = 0.0
	for i in range(value_pool.size()):
		cumulative += weights[i]
		if rand <= cumulative:
			return value_pool[i]

	return value_pool[0]  # fallback

func _on_cell_pressed(cell: Cell) -> void:
	if is_animating or is_paused:
		return
	# Начинаем выделение
	is_dragging = true
	_clear_selection()
	_add_to_selection(cell)

func _on_cell_entered(cell: Cell) -> void:
	if not is_dragging:
		return
	
	# Проверяем, можно ли добавить эту ячейку
	if _can_add_to_chain(cell):
		_add_to_selection(cell)
	# Проверяем, не возвращаемся ли мы назад
	elif _is_previous_cell(cell):
		_remove_last_from_selection()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			if is_dragging:
				_finish_selection()
				is_dragging = false

	# Отслеживаем движение мыши для обновления линии
	if event is InputEventMouseMotion and is_dragging:
		_update_mouse_line()

func _can_add_to_chain(cell: Cell) -> bool:
	# Ячейка уже выбрана
	if cell in selected_cells:
		return false
	
	# Первая ячейка - можно выбрать любую
	if selected_cells.is_empty():
		return true
	
	var last_cell: Cell = selected_cells.back()
	
	# Проверяем соседство (включая диагонали)
	if not _is_neighbor(last_cell, cell):
		return false
	
	# Проверяем, можно ли присоединить по значению
	return _can_connect_value(cell)

func _can_connect_value(cell: Cell) -> bool:
	if selected_cells.is_empty():
		return true

	var cell_value = cell.value

	# Нельзя брать значения меньше минимального (после повышения)
	if cell_value < min_value:
		return false

	# Можно добавить клетку с базовым значением (продолжаем собирать)
	if cell_value == base_value:
		return true

	# Можно повыситься только на одну ступень:
	# - клетка должна быть ровно base_value * 2 (следующая степень)
	# - и сумма должна быть >= этому значению
	var next_level = base_value * 2
	if cell_value == next_level and current_chain_sum >= next_level:
		return true

	return false

func _is_neighbor(cell1: Cell, cell2: Cell) -> bool:
	var diff = cell2.grid_position - cell1.grid_position
	# Соседи по горизонтали, вертикали и диагонали
	return abs(diff.x) <= 1 and abs(diff.y) <= 1 and diff != Vector2i.ZERO

func _is_previous_cell(cell: Cell) -> bool:
	# Проверяем, является ли ячейка предпоследней в цепочке
	if selected_cells.size() < 2:
		return false
	return cell == selected_cells[selected_cells.size() - 2]

func _add_to_selection(cell: Cell) -> void:
	selected_cells.append(cell)
	cell.is_selected = true

	if selected_cells.size() == 1:
		# Первая клетка - устанавливаем базовое значение
		current_chain_sum = cell.value
		base_value = cell.value
		min_value = cell.value
	else:
		if cell.value == base_value:
			# Продолжаем собирать клетки с базовым значением
			current_chain_sum += cell.value
		else:
			# Повышение - взяли клетку с большим значением
			current_chain_sum += cell.value
			base_value = cell.value
			min_value = cell.value  # Теперь нельзя брать меньше

	_update_line()

func _remove_last_from_selection() -> void:
	if selected_cells.is_empty():
		return
	
	var removed_cell: Cell = selected_cells.pop_back()
	removed_cell.is_selected = false
	
	# Пересчитываем сумму
	_recalculate_chain()
	_update_line()

func _recalculate_chain() -> void:
	current_chain_sum = 0
	base_value = 0
	min_value = 0

	if selected_cells.is_empty():
		return

	base_value = selected_cells[0].value
	min_value = selected_cells[0].value

	for cell in selected_cells:
		if cell.value == base_value:
			current_chain_sum += cell.value
		else:
			# Повышение
			current_chain_sum += cell.value
			base_value = cell.value
			min_value = cell.value

func _is_power_of_two(n: int) -> bool:
	return n > 0 and (n & (n - 1)) == 0

func _clear_selection() -> void:
	for cell in selected_cells:
		cell.is_selected = false
	selected_cells.clear()
	current_chain_sum = 0
	base_value = 0
	min_value = 0
	_update_line()

func _finish_selection() -> void:
	# Нужно минимум 2 ячейки для объединения
	if selected_cells.size() < 2:
		_clear_selection()
		return

	# Вычисляем итоговую сумму
	var total_sum: int = 0
	for cell in selected_cells:
		total_sum += cell.value

	# Округляем до ближайшей степени 2 (вверх)
	var result_value = _nearest_power_of_two(total_sum)

	# Последняя ячейка получает новое значение
	var target_cell: Cell = selected_cells.back()

	# Собираем клетки для удаления (все кроме последней)
	var cells_to_remove: Array[Cell] = []
	var affected_columns: Dictionary = {}  # col -> Array of empty rows
	for i in range(selected_cells.size() - 1):
		var cell: Cell = selected_cells[i]
		cells_to_remove.append(cell)
		var col = cell.grid_position.x
		var row = cell.grid_position.y
		if not affected_columns.has(col):
			affected_columns[col] = []
		affected_columns[col].append(row)

	# Обновляем счёт
	_update_score(total_sum)

	_clear_selection()

	is_animating = true

	# Фаза 1: Анимация удаления клеток
	await _animate_disappear(cells_to_remove)

	# Помечаем клетки как пустые (после анимации)
	for cell in cells_to_remove:
		cell.value = 0

	# Обновляем значение целевой ячейки
	target_cell.value = result_value

	# Фаза 2: Анимация объединения (пульсация) для результирующей клетки
	_animate_merge(target_cell)

	# Фаза 3: Анимация падения
	await _animate_falling(affected_columns)

	# Проверяем обновление пула значений
	await _check_pool_upgrade(result_value)

	# Обновляем подсветку максимальных клеток
	_update_max_highlight()

	# Проверяем есть ли возможные ходы
	if not _has_valid_moves():
		_on_game_over()

	# Сохраняем игру после каждого хода
	save_game()

	is_animating = false

func _animate_merge(cell: Cell) -> void:
	# Устанавливаем pivot для масштабирования от центра
	cell.pivot_offset = cell.size / 2.0

	var tween = create_tween()
	# Увеличиваем
	tween.tween_property(cell, "scale", Vector2(MERGE_SCALE_UP, MERGE_SCALE_UP), MERGE_DURATION * 0.4) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	# Возвращаем к нормальному размеру
	tween.tween_property(cell, "scale", Vector2.ONE, MERGE_DURATION * 0.6) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)

func _animate_disappear(cells: Array[Cell]) -> void:
	if cells.is_empty():
		return

	var tween = create_tween()
	tween.set_parallel(true)

	for cell in cells:
		# Сохраняем оригинальный pivot для масштабирования от центра
		cell.pivot_offset = cell.size / 2.0

		# Увеличение
		tween.tween_property(cell, "scale", Vector2(DISAPPEAR_SCALE_UP, DISAPPEAR_SCALE_UP), DISAPPEAR_DURATION * 0.4) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

	await tween.finished

	# Уменьшение до нуля
	var tween2 = create_tween()
	tween2.set_parallel(true)

	for cell in cells:
		tween2.tween_property(cell, "scale", Vector2.ZERO, DISAPPEAR_DURATION * 0.6) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

	await tween2.finished

	# Сбрасываем масштаб (клетка будет скрыта через visible = false при value = 0)
	for cell in cells:
		cell.scale = Vector2.ONE

func _nearest_power_of_two(n: int) -> int:
	# Если уже степень 2, возвращаем как есть
	if _is_power_of_two(n):
		return n
	# Иначе округляем ВВЕРХ до ближайшей степени 2
	var power = 1
	while power < n:
		power *= 2
	return power

func _animate_falling(affected_columns: Dictionary) -> void:
	var cell_height = cell_size + cell_spacing

	# Фаза 1: Анимируем падение существующих клеток
	var tween1 = create_tween()
	tween1.set_parallel(true)
	var has_fall_animation = false

	# Сохраняем данные для каждой колонки
	var column_data: Dictionary = {}

	for col in affected_columns.keys():
		var empty_rows: Array = affected_columns[col].duplicate()
		empty_rows.sort()

		# Сохраняем оригинальные позиции Y для этой колонки
		var original_y: Array[float] = []
		for row in range(grid_height):
			original_y.append(grid[row][col].position.y)

		# Собираем непустые значения
		var remaining_values: Array[int] = []
		for row in range(grid_height):
			if grid[row][col].value != 0:
				remaining_values.append(grid[row][col].value)

		var new_count = empty_rows.size()

		column_data[col] = {
			"empty_rows": empty_rows,
			"original_y": original_y,
			"remaining_values": remaining_values,
			"new_count": new_count
		}

		# Для каждой непустой клетки считаем сколько пустых ПОД ней
		for row in range(grid_height):
			var cell: Cell = grid[row][col]
			if cell.value == 0:
				continue  # Пустая клетка, пропускаем

			# Считаем пустые места ниже этой клетки
			var empty_below = 0
			for empty_row in empty_rows:
				if empty_row > row:
					empty_below += 1

			if empty_below > 0:
				# Клетка должна упасть на empty_below позиций
				var target_y = original_y[row + empty_below]
				var duration = FALL_DURATION * empty_below
				tween1.tween_property(cell, "position:y", target_y, duration) \
					.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
				has_fall_animation = true

	if has_fall_animation:
		await tween1.finished

	# Фаза 2: Обновляем значения и сбрасываем позиции
	var new_values_map: Dictionary = {}  # col -> Array of new values

	for col in column_data.keys():
		var data = column_data[col]
		var original_y: Array = data["original_y"]
		var remaining_values: Array = data["remaining_values"]
		var new_count: int = data["new_count"]

		# Генерируем новые значения
		var new_values: Array[int] = []
		for i in range(new_count):
			new_values.append(_get_random_value())
		new_values_map[col] = new_values

		# Финальные значения: новые сверху + оставшиеся
		var final_values = new_values + remaining_values

		# Устанавливаем значения и сбрасываем позиции
		for row in range(grid_height):
			var cell: Cell = grid[row][col]
			cell.value = final_values[row]
			cell.position.y = original_y[row]

	# Фаза 3: Анимируем новые клетки сверху
	var tween2 = create_tween()
	tween2.set_parallel(true)
	var has_new_animation = false

	for col in column_data.keys():
		var data = column_data[col]
		var original_y: Array = data["original_y"]
		var new_count: int = data["new_count"]

		for i in range(new_count):
			var cell: Cell = grid[i][col]
			var fall_distance = new_count - i
			var start_y = original_y[0] - fall_distance * cell_height
			cell.position.y = start_y

			var duration = FALL_DURATION * (i + fall_distance)
			tween2.tween_property(cell, "position:y", original_y[i], duration) \
				.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			has_new_animation = true

	if has_new_animation:
		await tween2.finished
	elif not has_fall_animation:
		await get_tree().create_timer(0.01).timeout

func _update_line() -> void:
	_clear_lines()

	if selected_cells.is_empty():
		return

	# Создаём сегменты линии между клетками
	for i in range(selected_cells.size()):
		var cell: Cell = selected_cells[i]
		var center = cell.position + cell.size / 2.0

		if i > 0:
			# Создаём сегмент от предыдущей клетки к текущей
			var prev_cell: Cell = selected_cells[i - 1]
			var prev_center = prev_cell.position + prev_cell.size / 2.0
			var segment = _create_line_segment(prev_cell.current_color)
			segment.add_point(prev_center)
			segment.add_point(center)

	# Создаём линию для мыши (от последней клетки)
	var last_cell: Cell = selected_cells.back()
	mouse_line = _create_line_segment(last_cell.current_color)
	var last_center = last_cell.position + last_cell.size / 2.0
	mouse_line.add_point(last_center)
	mouse_line.add_point(last_center)  # Начально та же точка, обновится при движении мыши

func _clear_lines() -> void:
	for segment in line_segments:
		segment.queue_free()
	line_segments.clear()
	if mouse_line:
		mouse_line.queue_free()
		mouse_line = null

func _create_line_segment(color: Color) -> Line2D:
	var line = Line2D.new()
	line.width = LINE_WIDTH
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = true
	line_container.add_child(line)
	line_segments.append(line)
	return line

func _update_mouse_line() -> void:
	if mouse_line and mouse_line.get_point_count() >= 2:
		# Получаем мировые координаты мыши (с учётом зума камеры)
		var world_pos = get_global_mouse_position()
		# Конвертируем в локальные координаты line_container
		var local_pos = world_pos - line_container.global_position
		mouse_line.set_point_position(1, local_pos)

func _update_score(added: int) -> void:
	score += added
	score_label.text = "%d" % score
	_update_best_score()

func _update_max_highlight() -> void:
	# Находим максимальное значение на поле
	var max_value = 0
	for y in range(grid_height):
		for x in range(grid_width):
			var cell: Cell = grid[y][x]
			if cell.value > max_value:
				max_value = cell.value

	# Подсвечиваем все клетки с максимальным значением
	for y in range(grid_height):
		for x in range(grid_width):
			var cell: Cell = grid[y][x]
			cell.is_highlighted = (cell.value == max_value and max_value > 0)

func _has_valid_moves() -> bool:
	# Проверяем есть ли хоть одна пара соседних клеток с одинаковым значением
	# Направления: вправо, вниз, вправо-вниз, влево-вниз (достаточно проверить половину)
	var directions = [
		Vector2i(1, 0),   # вправо
		Vector2i(0, 1),   # вниз
		Vector2i(1, 1),   # вправо-вниз (диагональ)
		Vector2i(-1, 1),  # влево-вниз (диагональ)
	]

	for y in range(grid_height):
		for x in range(grid_width):
			var cell: Cell = grid[y][x]
			if cell.value == 0:
				continue

			# Проверяем соседей в указанных направлениях
			for dir in directions:
				var nx = x + dir.x
				var ny = y + dir.y

				# Проверяем границы
				if nx < 0 or nx >= grid_width or ny < 0 or ny >= grid_height:
					continue

				var neighbor: Cell = grid[ny][nx]
				if neighbor.value == cell.value:
					# Нашли пару - ход возможен!
					return true

	# Не нашли ни одной пары
	return false

func _on_game_over() -> void:
	print("=== GAME OVER ===")
	print("Final score: ", score)

func _check_pool_upgrade(result_value: int) -> void:
	# Проверяем, нужно ли обновить пул
	# Изменения происходят при 2048, 8192, 32768... (нечётные степени 2 начиная с 11)
	# 2048 = 2^11, 8192 = 2^13, 32768 = 2^15...

	# Определяем степень двойки
	var power = int(log(result_value) / log(2))

	# Нечётные степени начиная с 11
	if power < 11 or power % 2 == 0:
		return

	# Номер апгрейда: 0 для 2^11, 1 для 2^13, 2 для 2^15...
	var upgrade_num = (power - 11) / 2

	# Если этот апгрейд уже был применён, пропускаем
	if upgrade_num < pool_upgrade_count:
		return

	# Применяем все пропущенные апгрейды (на случай если собрали сразу большое число)
	while pool_upgrade_count <= upgrade_num:
		await _apply_pool_upgrade(pool_upgrade_count)
		pool_upgrade_count += 1

func _apply_pool_upgrade(upgrade_num: int) -> void:
	# Для апгрейда n:
	# - Добавляем 2^(7 + n): 128, 256, 512...
	# - Убираем 2^(1 + n): 2, 4, 8...

	var value_to_add = int(pow(2, 7 + upgrade_num))
	var value_to_remove = int(pow(2, 1 + upgrade_num))

	print("Pool upgrade! Adding: ", value_to_add, ", Removing: ", value_to_remove)

	# Добавляем новое значение в конец пула
	if value_to_add not in value_pool:
		value_pool.append(value_to_add)

	# Убираем старое значение из пула
	var remove_index = value_pool.find(value_to_remove)
	if remove_index >= 0:
		value_pool.remove_at(remove_index)

	# Удаляем все клетки с убранным значением с поля
	await _remove_value_from_board(value_to_remove)

func _remove_value_from_board(value_to_remove: int) -> void:
	# Находим все клетки с данным значением
	var cells_to_remove: Array[Cell] = []
	var affected_columns: Dictionary = {}

	for y in range(grid_height):
		for x in range(grid_width):
			var cell: Cell = grid[y][x]
			if cell.value == value_to_remove:
				cells_to_remove.append(cell)
				if not affected_columns.has(x):
					affected_columns[x] = []
				affected_columns[x].append(y)

	if cells_to_remove.is_empty():
		return

	print("Removing ", cells_to_remove.size(), " cells with value ", value_to_remove)

	# Анимация исчезновения
	await _animate_disappear(cells_to_remove)

	# Помечаем клетки как пустые
	for cell in cells_to_remove:
		cell.value = 0

	# Анимация падения
	await _animate_falling(affected_columns)

	# Обновляем подсветку
	_update_max_highlight()

# === Сохранение и загрузка ===

func save_game() -> void:
	var save_data = {
		"score": score,
		"best_score": best_score,
		"value_pool": value_pool,
		"pool_upgrade_count": pool_upgrade_count,
		"grid": []
	}

	# Сохраняем значения всех клеток
	for y in range(grid_height):
		var row: Array = []
		for x in range(grid_width):
			row.append(grid[y][x].value)
		save_data["grid"].append(row)

	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(save_data))
		file.close()

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false

	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return false

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	var parse_result = json.parse(json_string)
	if parse_result != OK:
		return false

	var save_data = json.get_data()

	# Загружаем данные
	score = int(save_data.get("score", 0))
	best_score = int(save_data.get("best_score", 0))
	pool_upgrade_count = int(save_data.get("pool_upgrade_count", 0))

	# Загружаем пул значений
	var loaded_pool = save_data.get("value_pool", [])
	if loaded_pool.size() > 0:
		value_pool.clear()
		for val in loaded_pool:
			value_pool.append(int(val))

	# Загружаем значения клеток
	var saved_grid = save_data.get("grid", [])
	if saved_grid.size() == grid_height:
		for y in range(grid_height):
			if saved_grid[y].size() == grid_width:
				for x in range(grid_width):
					grid[y][x].value = int(saved_grid[y][x])
	PycoLog.log_event_by_type("load_game", {
		"score": score,
		"best_score": best_score,
	})
	return true

func _update_best_score() -> void:
	if score > best_score:
		best_score = score
	best_score_label.text = str(best_score)

func reset_game() -> void:
	PycoLog.log_event_by_type("restart", {})
	# Сбрасываем состояние игры
	score = 0
	value_pool = [2, 4, 8, 16, 32, 64]
	pool_upgrade_count = 0
	_fill_grid_initial()
	_update_score(0)
	_update_best_score()
	_update_max_highlight()
	save_game()

# === Пауза ===

func pause() -> void:
	is_paused = true
	pause_screen.visible = true

func resume() -> void:
	is_paused = false
	pause_screen.visible = false

func _on_restart_pressed() -> void:
	resume()
	reset_game()

func _on_resume_pressed() -> void:
	resume()

func _on_pause_pressed() -> void:
	pause()

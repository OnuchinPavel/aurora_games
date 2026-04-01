extends Node2D

const BASE_SCREEN = Vector2(1080, 1920)

@export var grid_sprite: Sprite2D
@export var select_node: Node2D
@export var time_label: Label
@export var pencil: Pencil
@export var eraser: Eraser
@export var undo: Undo
@export var errors_label: Label
@export var difficult_label: Label
@export var pause_node: Node2D
@export var camera: Camera2D
@export var pause_button: TextureButton
@export var result_screen: Node2D
@export var result_result: Label
@export var result_difficult: Label
@export var result_time: Label

@onready var pause_sprite = preload("res://assets/Pause.svg")
@onready var play_sprite = preload("res://assets/Play.svg")

var rng: RandomNumberGenerator  # Генератор случайных чисел с сидом
var current_seed: int = 0  # Текущий сид игры

var errors_count = 0

var render_grid = [] # Двумерный массив для хранения Cell из сцены
var puzzle = [] # Holds the puzzle
var solution_grid = [] # Holds the answer to the puzzle
var solution_count = 0 # No. of valid solution to a solution grid, used only for generating valid grid

var selected_button: Vector2i = Vector2(-1, -1)
var select_button_answer = 0

const GRID_SIZE = 9

var elapsed_time: float = 0.0
var game_started: bool = false

var number_buttons = {} # Словарь для быстрого доступа к Number по цифре

var undo_history = []  # История всех действий для отмены

var current_difficulty: float = 3  # Текущая сложность игры

func _notification(what):
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		PycoLog.log_event_by_type("pause", {})
		Engine.max_fps = 1
		pause_game()
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		PycoLog.log_event_by_type("resume", {})
		Engine.max_fps = 60
		

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 60
	
	rng = RandomNumberGenerator.new()
	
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
	
	# Применяем зум к камере
	camera.zoom = Vector2(zoom_factor, zoom_factor)
	
	_init_render_grid()
	bind_number_buttons()
	
	current_difficulty = Settings.difficulty
	difficult_label.text = Settings.DIFFICULTS.get(int(current_difficulty), "Неизвестно")
	result_screen.visible = false
	
	pencil.pencil_pressed.connect(_on_pencil_pressed)
	eraser.eraser_pressed.connect(_on_eraser_pressed)
	undo.undo_pressed.connect(_on_undo_pressed)

	_deferred_game_init()

# Новая функция для отложенной инициализации игры
func _deferred_game_init():
	# Ждём один кадр, чтобы сцена успела отрисоваться
	await get_tree().process_frame
	
	# Теперь загружаем или генерируем игру
	if Settings.has_save():
		if load_game():
			print("Loaded saved game")
		else:
			print("Failed to load, starting new game")
			init_game()
	else:
		print("No save found, starting new game")
		init_game()
	
	current_difficulty = Settings.difficulty
	difficult_label.text = Settings.DIFFICULTS.get(int(current_difficulty), "Неизвестно")
	
	game_started = true
	_update_number_counts()
	_update_errors_count()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	if game_started:
		elapsed_time += delta
		_update_time_label()

func _update_errors_count():
	if Settings.max_errors <= 0:
		errors_label.hide()
	else:
		errors_label.text = "Ошибки: %d / %d" % [errors_count, Settings.max_errors]

func add_error():
	if Settings.max_errors <= 0:
		return
	errors_count += 1
	if errors_count >= Settings.max_errors:
		errors_count = Settings.max_errors
		_show_result_screen(false)  # false = проигрыш
	_update_errors_count()

func _check_win() -> bool:
	save_game()
	# Проверяем заполнены ли все клетки
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			if puzzle[i][j] == 0:
				return false  # Есть пустые клетки
			
			# Проверяем что все числа правильные
			if puzzle[i][j] != solution_grid[i][j]:
				return false  # Есть ошибки
	
	return true  # Все правильно!

func _update_time_label():
	var total_seconds = int(elapsed_time)
	var minutes = total_seconds / 60
	var seconds = total_seconds % 60
	
	# Форматируем в MM:SS
	time_label.text = "%02d:%02d" % [minutes, seconds]

func pause_game():
	save_game()
	get_tree().paused = true
	game_started = false
	pause_node.visible = true
	pause_button.texture_normal = play_sprite

func resume_game():
	get_tree().paused = false
	game_started = true
	pause_node.visible = false
	pause_button.texture_normal = pause_sprite

func reset_timer():
	elapsed_time = 0.0
	_update_time_label()

# Добавь эту функцию где-то в game.gd
func prepare_save_data() -> Dictionary:
	# Создаём массив player_numbers - какие клетки заполнил игрок
	var player_numbers = []
	# Создаём массив для карандашных заметок
	var pencil_marks = []
	
	for i in range(GRID_SIZE):
		var row = []
		var pencil_row = []
		
		for j in range(GRID_SIZE):
			var cell = render_grid[i][j]
			
			# Сохраняем числа игрока
			if cell.is_editable and cell.number > 0:
				row.append(cell.number)
			else:
				row.append(0)  # 0 = не заполнено игроком
			
			# Сохраняем карандашные заметки для этой клетки
			var cell_pencil_marks = []
			for k in range(1, 10):
				var pencil_label = cell.pencil.get_node(str(k)) as Label
				cell_pencil_marks.append(pencil_label.visible)
			pencil_row.append(cell_pencil_marks)
		
		player_numbers.append(row)
		pencil_marks.append(pencil_row)
	
	return {
		"puzzle": puzzle,
		"solution_grid": solution_grid,
		"player_numbers": player_numbers,
		"pencil_marks": pencil_marks,
		"undo_history": [],
		"errors_count": errors_count,
		"max_errors": Settings.max_errors,
		"elapsed_time": elapsed_time,
		"difficulty": current_difficulty,
		"seed": current_seed
	}

# Функция для сохранения
func save_game():
	var game_data = prepare_save_data()
	Settings.save_game(game_data)

func load_game() -> bool:
	var save_data = Settings.load_game()
	
	if save_data.is_empty():
		return false
	
	# Восстанавливаем данные
	puzzle = save_data.get("puzzle", [])
	solution_grid = save_data.get("solution_grid", [])
	undo_history = [] #save_data.get("undo_history", [])
	errors_count = save_data.get("errors_count", 0)
	elapsed_time = save_data.get("elapsed_time", 0.0)
	Settings.max_errors = save_data.get("max_errors", 3)
	Settings.difficulty = save_data.get("difficulty", 3)
	Settings.seed = save_data.get("seed", 0)
	Settings.is_daily = save_data.get("is_daily", false)

	# Восстанавливаем player_numbers и pencil_marks
	var player_numbers = save_data.get("player_numbers", [])
	var pencil_marks = save_data.get("pencil_marks", [])
	
	# Заполняем render_grid
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			var cell = render_grid[i][j]
			
			if puzzle[i][j] == 0:
				cell.set_number(-1)
				cell.is_editable = true
				# Восстанавливаем карандашные заметки ТОЛЬКО для пустых клеток
				if not pencil_marks.is_empty() and i < pencil_marks.size() and j < pencil_marks[i].size():
					var cell_pencil_marks = pencil_marks[i][j]
					for k in range(1, 10):
						if k - 1 < cell_pencil_marks.size():
							var pencil_label = cell.pencil.get_node(str(k)) as Label
							pencil_label.visible = cell_pencil_marks[k - 1]
							
			else:
				cell.set_number(puzzle[i][j])
				
				# Определяем кто поставил число
				if player_numbers[i][j] > 0:
					# Это число игрока - клетка редактируема
					cell.is_editable = true
					
					# Проверяем правильность и ставим цвет
					if puzzle[i][j] == solution_grid[i][j]:
						cell.set_right_style()  # Синий - правильно
					else:
						cell.set_error_style()  # Красный - ошибка
				else:
					# Это изначальное число паззла - не редактируется
					cell.is_editable = false
					cell.set_normal_style()  # Нормальный цвет (чёрный)
	
	# Обновляем UI
	_update_number_counts()
	_update_errors_count()
	_update_time_label()
	
	print("Game loaded successfully!")
	return true

func init_game():
	if Settings.seed <= 0:
		Settings.seed = Time.get_ticks_msec()
		rng.seed = Settings.seed
	else:
		rng.seed = Settings.seed
	
	Stats.on_game_start(Settings.difficulty)
	
	
	PycoLog.log_event_by_type("new_game", {
		"difficulty": Settings.difficulty,
		"selected_max_errors": Settings.max_errors,
		"seed": Settings.seed,
		"is_daily": Settings.is_daily
	})
	
	print("Starting new game with seed: ", current_seed)
	
	_create_empty_grid()
	_fill_grid(solution_grid) # We will get the solution grid
	_create_puzzle(Settings.difficulty)
	
	_populate_render_grid() # Заполняем render_grid значениями из puzzle

func _init_render_grid():
	# Создаём пустой двумерный массив 9x9
	render_grid = []
	for i in range(GRID_SIZE):
		var row = []
		for j in range(GRID_SIZE):
			row.append(null)
		render_grid.append(row)
	
	# Проходимся по всем 9 регионам
	for subgrid_idx in range(1, 10):  # От SubGrid_1 до SubGrid_9
		var subgrid_node = grid_sprite.get_node("SubGrid_" + str(subgrid_idx))
		
		# Вычисляем позицию региона в сетке 3x3 регионов
		var region_row = (subgrid_idx - 1) / 3  # 0, 1 или 2
		var region_col = (subgrid_idx - 1) % 3  # 0, 1 или 2
		
		# Проходимся по всем 9 клеткам в регионе
		for cell_idx in range(1, 10):  # От "1" до "9"
			var cell_node = subgrid_node.get_node(str(cell_idx)) as Cell
			
			# Вычисляем локальную позицию клетки внутри региона 3x3
			var cell_row = (cell_idx - 1) / 3  # 0, 1 или 2
			var cell_col = (cell_idx - 1) % 3  # 0, 1 или 2
			
			# Вычисляем глобальную позицию в сетке 9x9
			var global_row = region_row * 3 + cell_row
			var global_col = region_col * 3 + cell_col
			
			# Устанавливаем позицию клетке
			cell_node.pos = Vector2i(global_row, global_col)
			
			# Подключаем сигнал клетки
			cell_node.cell_pressed.connect(_on_cell_pressed)
			
			# Добавляем клетку в render_grid
			render_grid[global_row][global_col] = cell_node
			

func bind_number_buttons():
	# Проходимся по всем Number объектам в Select
	for child in select_node.get_children():
		# Сохраняем ссылку на Number для быстрого доступа
		if child.has_method("set_count"):
			number_buttons[child.number] = child
		
		child.number_pressed.connect(_on_number_pressed)
	
	# Обновляем счетчики после инициализации
	_update_number_counts()

func _populate_render_grid():
	# Проходимся по всему массиву render_grid и устанавливаем значения
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			var cell = render_grid[i][j] as Cell
			if cell:
				if puzzle[i][j] == 0:
					cell.set_number(-1)  # Пустая клетка
					cell.is_editable = true  # Можно редактировать
				else:
					cell.set_number(puzzle[i][j])  # Заполненная клетка
					cell.is_editable = false
	

func _on_cell_pressed(pos: Vector2i):
	var cell = render_grid[pos.x][pos.y]
	
	selected_button = pos
	select_button_answer = solution_grid[pos.x][pos.y]
	
	# Передаем номер клетки для подсветки одинаковых
	_highlight_selected_cell(pos, cell.number)

func _on_number_pressed(number: int):
	
	# Проверяем что клетка выбрана
	if selected_button == Vector2i(-1, -1):
		print("No cell selected!")
		return
	
	var row = selected_button.x
	var col = selected_button.y
	var cell: Cell = render_grid[row][col]
	
	# Проверяем можно ли редактировать эту клетку
	if not cell.is_editable:
		print("This cell is locked!")
		return
	
	if pencil.pencil_mode:
		if cell.number < 0:
			# Сохраняем действие в историю - переключение карандаша
			_add_to_history("TOGGLE_PENCIL", Vector2i(row, col), -1, number, null)
			
			# Режим карандаша - переключаем маленькие цифры
			cell.set_pencil(number)
	else:
		# Сохраняем старое значение и состояние карандаша
		var old_number = cell.number
		var old_pencil_state = _get_pencil_state(cell) if old_number < 0 else null
		
		# Добавляем в историю
		_add_to_history("SET_NUMBER", Vector2i(row, col), old_number, number, old_pencil_state)
		
		# Обычный режим - ставим большую цифру
		cell.set_number(number)
		
		# Обновляем puzzle
		puzzle[row][col] = number
		
		# Обновляем счетчики после изменения
		_update_number_counts()
		
		# Проверяем правильность (опционально)
		if number == solution_grid[row][col]:
			cell.set_right_style()
			
			# *** ДОБАВЬТЕ ЭТУ СТРОКУ ***
			_check_and_animate_completions(row, col)
			
		else:
			add_error()
			cell.set_error_style()
			_highlight_selected_cell(Vector2i(row, col), number)
	
	if _check_win():
		_show_result_screen(true)  # true = победа

func _on_pencil_pressed():
	# Получаем текущее состояние режима карандаша
	var is_pencil_mode = pencil.pencil_mode
	
	# Переключаем все Number кнопки в соответствующий режим
	for child in select_node.get_children():
		if child is Number:
			if is_pencil_mode:
				child.pencil_mode()
			else:
				child.normal_mode()
	
func _on_eraser_pressed():
	# Проверяем что клетка выбрана
	if selected_button == Vector2i(-1, -1):
		print("No cell selected!")
		return
	
	var row = selected_button.x
	var col = selected_button.y
	var cell = render_grid[row][col]
	
	# Проверяем можно ли редактировать эту клетку
	if not cell.is_editable:
		print("This cell is locked!")
		return
	
	# Сохраняем старое значение перед удалением
	var old_number = cell.number
	
	# Только записываем в историю если там действительно было число
	if old_number > 0:
		_add_to_history("CLEAR_NUMBER", Vector2i(row, col), old_number, -1, null)
	
	cell.set_number(-1)
	puzzle[row][col] = 0
	_update_number_counts()

func _highlight_selected_cell(pos: Vector2i, selected_number: int):
	# Сбрасываем все клетки в normal состояние
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			render_grid[i][j].normal()
	
	var row = pos.x
	var col = pos.y
	
	# Подсвечиваем всю строку
	for j in range(GRID_SIZE):
		render_grid[row][j].highlight()
	
	# Подсвечиваем весь столбец
	for i in range(GRID_SIZE):
		render_grid[i][col].highlight()
	
	# Подсвечиваем весь регион 3x3
	var region_row = row / 3  # Определяем в каком регионе по вертикали (0, 1 или 2)
	var region_col = col / 3  # Определяем в каком регионе по горизонтали (0, 1 или 2)
	
	var start_row = region_row * 3  # Начало региона по строке
	var start_col = region_col * 3  # Начало региона по столбцу
	
	for i in range(start_row, start_row + 3):
		for j in range(start_col, start_col + 3):
			render_grid[i][j].highlight()
	
	# Подсвечиваем все клетки с таким же числом (если число есть)
	if selected_number > 0:  # Только если в клетке есть число
		for i in range(GRID_SIZE):
			for j in range(GRID_SIZE):
				var cell = render_grid[i][j]
				if cell.number == selected_number:
					cell.pressed()  # Все одинаковые цифры подсвечены сильнее
	
	# Выбранная клетка в состоянии pressed (поверх подсветки)
	render_grid[row][col].pressed()
	
func _update_number_counts():
	# Считаем сколько каждой цифры на поле (от 1 до 9)
	var counts = {}
	for i in range(1, 10):
		counts[i] = 0
	
	# Проходимся по всем клеткам и считаем цифры
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			var cell = render_grid[i][j]
			if cell.number > 0 and cell.number <= 9:
				counts[cell.number] += 1
	
	# Обновляем счетчики у Number кнопок
	# В судоку каждая цифра должна быть 9 раз
	for num in range(1, 10):
		if number_buttons.has(num):
			var remaining = 9 - counts[num]
			number_buttons[num].set_count(remaining)
			
			# Можно отключить кнопку если цифр больше не нужно
			if remaining <= 0:
				# number_buttons[num].set_disabled(true) # Опционально
				pass
	

# Generating Valid Sudoku grid
# Recursively validate a position entry and generates a solution grid
func _fill_grid(grid_obj):
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			if grid_obj[i][j] == 0:
				var numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9]
				# БЫЛО: numbers.shuffle()
				# СТАЛО: используем наш RNG
				for k in range(numbers.size() - 1, 0, -1):
					var swap_idx = rng.randi_range(0, k)
					var temp = numbers[k]
					numbers[k] = numbers[swap_idx]
					numbers[swap_idx] = temp
				
				for num in numbers:
					if is_valid(grid_obj, i, j, num):
						grid_obj[i][j] = num
						if _fill_grid(grid_obj):
							return true
						grid_obj[i][j] = 0
				return false
	return true
			
func _create_empty_grid():
	# Start with an empty solution grid where all cells have 0 entry
	solution_grid = []
	for i in range(GRID_SIZE):
		var row = []
		for j in range(GRID_SIZE):
			row.append(0)
		solution_grid.append(row)

func is_valid(grd, row, col, num):
	# Checks whether the given entry for a number (num)
	# in the grid's [row, col] location is a valid entry.
	# Uses standard Sudoku rules:
	# The numbers from 1-9 should be present in:
	#    1. Row
	#    2. Column
	#    3. Subgrid (3x3)
	return (
		num not in grd[row] and 
		num not in get_column(grd, col) and 
		num not in get_subgrid(grd, row, col)
	)

func get_column(grd, col):
	var col_list = []
	for i in range(GRID_SIZE):
		col_list.append(grd[i][col])
	return col_list

func get_subgrid(grd, row, col):
	var subgrid = []
	var start_row = (row / 3) * 3
	var start_col = (col / 3) * 3
	for r in range(start_row, start_row + 3):
		for c in range(start_col, start_col + 3):
			subgrid.append(grd[r][c])
	return subgrid

# Remove values from the solution grid 
# Inorder to create puzzle from the given solution grid,
# start removing some entries in the cell.
# The difficulty control how many cells have to be removed.
func _create_puzzle(difficulty):
	var start_time := Time.get_ticks_usec()  # время в микросекундах
	_create_puzzle_optimized(difficulty)
	var elapsed := Time.get_ticks_usec() - start_time
	print("Create puzzle executed in: ", elapsed, " µs")
	

func _create_puzzle_old(difficulty):
	puzzle = solution_grid.duplicate(true)
	var target_removals = difficulty  # Целевое количество удалений
	var removals = target_removals
	var attempts = 0
	var max_attempts_per_level = 100  # Максимум попыток на уровень
	
	while removals > 0:
		attempts += 1
		
		# Если превысили лимит попыток для текущего уровня
		if attempts > max_attempts_per_level:
			# Уменьшаем целевое количество удалений на 1
			target_removals -= 1
			removals = target_removals
			attempts = 0
			
			# Если дошли до минимума - прекращаем
			if target_removals <= 0:
				print("Error: Could not create valid puzzle. Using minimal difficulty.")
				break
			
			# Начинаем заново с полной решённой сетки
			puzzle = solution_grid.duplicate(true)
			removals = target_removals
			continue
		
		var row = rng.randi_range(0, 8)
		var col = rng.randi_range(0, 8)
		
		if puzzle[row][col] != 0:
			var temp = puzzle[row][col]
			puzzle[row][col] = 0
			
			if not has_unique_solution(puzzle):
				# Откатываем изменение
				puzzle[row][col] = temp
			else:
				# Успешно удалили ячейку
				removals -= 1
				attempts = 0  # Сбрасываем счётчик при успехе
	
	print("Puzzle created with ", target_removals - removals, " cells removed (target was ", difficulty, ")")

func has_unique_solution(puzzle_grid):
	# Checks whether the given grid puzzle will lead to 1 or more solution
	# We ignore the grids where it leads to more than 1 solution.
	solution_count = 0
	try_to_solve_grid(puzzle_grid)
	return solution_count == 1

func try_to_solve_grid(puzzle_grid):
	# Ранний выход если уже нашли больше одного решения
	if solution_count > 1:
		return
		
	for row in range(GRID_SIZE):
		for col in range(GRID_SIZE):
			if puzzle_grid[row][col] == 0:
				for num in range(1, 10):
					if is_valid(puzzle_grid, row, col, num):
						puzzle_grid[row][col] = num
						try_to_solve_grid(puzzle_grid)
						# Прерываем если уже нашли 2+ решения
						if solution_count > 1:
							puzzle_grid[row][col] = 0
							return
						puzzle_grid[row][col] = 0
				return
	
	solution_count += 1


func _create_puzzle_optimized(difficulty):
	puzzle = solution_grid.duplicate(true)
	
	var target_removals = difficulty
	var removals = 0
	
	# Создаём список всех позиций
	var all_positions = []
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			all_positions.append(Vector2i(i, j))
	
	# Перемешиваем позиции
	_shuffle_array(all_positions)
	
	# Удаляем клетки парами (симметрично) для ускорения
	var i = 0
	while i < all_positions.size() and removals < target_removals:
		var pos = all_positions[i]
		var row = pos.x
		var col = pos.y
		
		if puzzle[row][col] != 0:
			var backup = puzzle[row][col]
			puzzle[row][col] = 0
			
			# Вычисляем симметричную позицию
			var sym_row = 8 - row
			var sym_col = 8 - col
			var sym_backup = puzzle[sym_row][sym_col]
			var can_remove_sym = puzzle[sym_row][sym_col] != 0
			
			if can_remove_sym:
				puzzle[sym_row][sym_col] = 0
			
			# Проверяем уникальность только если удалили обе клетки
			# или если удалили одну, но это центральная клетка
			var is_center = (row == sym_row and col == sym_col)
			var need_check = (removals < 45) or is_center or not can_remove_sym
			
			if need_check and not _has_unique_solution_fast(puzzle):
				# Откатываем
				puzzle[row][col] = backup
				if can_remove_sym:
					puzzle[sym_row][sym_col] = sym_backup
			else:
				# Успешно удалили
				removals += 1
				if can_remove_sym and not is_center:
					removals += 1
		
		i += 1
	
	print("Puzzle created with ", removals, " cells removed (target: ", target_removals, ")")
	return removals

# Быстрая проверка уникальности с ограничением глубины
func _has_unique_solution_fast(puzzle_grid) -> bool:
	var grid_copy = _deep_copy_grid(puzzle_grid)
	solution_count = 0
	_solve_with_limit(grid_copy, 0, 2)  # Ограничение: найти максимум 2 решения
	return solution_count == 1

# Решение с ограничением на количество найденных решений
func _solve_with_limit(grid, depth: int, max_solutions: int):
	if solution_count >= max_solutions:
		return
	
	# Ограничиваем глубину рекурсии для очень сложных случаев
	if depth > 60:
		return
	
	# Находим клетку с минимальным количеством вариантов
	var best_cell = null
	var min_options = 10
	var options_list = []
	
	for row in range(GRID_SIZE):
		for col in range(GRID_SIZE):
			if grid[row][col] == 0:
				var valid_nums = _get_valid_numbers(grid, row, col)
				var num_options = valid_nums.size()
				
				if num_options == 0:
					return  # Тупик
				
				if num_options < min_options:
					min_options = num_options
					best_cell = Vector2i(row, col)
					options_list = valid_nums
					
					# Если нашли клетку с одним вариантом - сразу используем
					if min_options == 1:
						break
		
		if min_options == 1:
			break
	
	# Если все клетки заполнены - нашли решение
	if best_cell == null:
		solution_count += 1
		return
	
	var row = best_cell.x
	var col = best_cell.y
	
	# Пробуем все возможные числа
	for num in options_list:
		grid[row][col] = num
		_solve_with_limit(grid, depth + 1, max_solutions)
		
		if solution_count >= max_solutions:
			grid[row][col] = 0
			return
		
		grid[row][col] = 0

# Получить список валидных чисел для клетки
func _get_valid_numbers(grid, row: int, col: int) -> Array:
	var valid = []
	for num in range(1, 10):
		if is_valid(grid, row, col, num):
			valid.append(num)
	return valid

# Подсчёт валидных вариантов (оставляем для совместимости)
func _count_valid_options(grid, row: int, col: int) -> int:
	return _get_valid_numbers(grid, row, col).size()

func _shuffle_array(arr: Array):
	for i in range(arr.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var temp = arr[i]
		arr[i] = arr[j]
		arr[j] = temp
	
func _deep_copy_grid(grid):
	var copy = []
	for i in range(GRID_SIZE):
		var row = []
		for j in range(GRID_SIZE):
			row.append(grid[i][j])
		copy.append(row)
	return copy

func _add_to_history(action_type: String, pos: Vector2i, old_value, new_value, old_pencil_state = null):
	var action = {
		"type": action_type,
		"pos": pos,
		"old_value": old_value,
		"new_value": new_value,
		"old_pencil_state": old_pencil_state
	}
	undo_history.append(action)
	
func _get_pencil_state(cell: Cell) -> Dictionary:
	# Сохраняет какие карандашные цифры видны
	var state = {}
	for i in range(1, 10):
		var pencil_label = cell.pencil.get_node(str(i)) as Label
		state[i] = pencil_label.visible
	return state

func _restore_pencil_state(cell: Cell, state: Dictionary):
	# Восстанавливает состояние карандашных цифр
	for i in range(1, 10):
		var pencil_label = cell.pencil.get_node(str(i)) as Label
		pencil_label.visible = state.get(i, false)

func _on_undo_pressed():
	if undo_history.is_empty():
		print("Nothing to undo!")
		return
	
	# Берем последнее действие
	var action = undo_history.pop_back()
	var pos = action["pos"]
	var row = pos.x
	var col = pos.y
	var cell: Cell = render_grid[row][col]
	
	match action["type"]:
		"SET_NUMBER":
			# Восстанавливаем старое значение
			var old_val = action["old_value"]
			if old_val < 0:
				# Клетка была пустой
				cell.set_number(-1)
				puzzle[row][col] = 0
			else:
				# Клетка имела другое число
				cell.set_number(old_val)
				puzzle[row][col] = old_val
				
				# Восстанавливаем визуальное состояние
				if old_val == solution_grid[row][col]:
					cell.set_right_style()
				else:
					cell.set_error_style()
			
			# Восстанавливаем состояние карандаша если оно было
			if action["old_pencil_state"] != null:
				_restore_pencil_state(cell, action["old_pencil_state"])
			
		"CLEAR_NUMBER":
			# Восстанавливаем число которое было удалено
			var old_val = action["old_value"]
			cell.set_number(old_val)
			puzzle[row][col] = old_val
			
			# Восстанавливаем визуальное состояние
			if old_val == solution_grid[row][col]:
				cell.set_right_style()
			else:
				cell.set_error_style()
		
		"TOGGLE_PENCIL":
			# Просто переключаем карандашную цифру обратно
			var pencil_num = action["new_value"]
			cell.set_pencil(pencil_num)
	
	# Обновляем счетчики и подсветку
	_update_number_counts()
	
	# Если клетка была выбрана, обновляем подсветку
	if selected_button == pos:
		_highlight_selected_cell(pos, cell.number)


func _on_back_button_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/Menu.tscn")


func _on_resume_button_pressed() -> void:
	resume_game()


func _on_pause_2_pressed() -> void:
	pause_game()


func _show_result_screen(is_win: bool):
	# Останавливаем игру
	game_started = false
	get_tree().paused = true
	
	# Удаляем сохранение
	Settings.delete_save()
	
	if is_win:
		Stats.on_game_win(int(current_difficulty), elapsed_time)
	else:
		Stats.on_game_loss(int(current_difficulty))
	
	# Показываем экран результата
	result_screen.visible = true
	
	# Заполняем текст в зависимости от результата
	if is_win:
		result_result.text = "Поздравляем!"
		
	else:
		result_result.text = "Игра окончена"
	
	PycoLog.log_event_by_type("game_end", {
		"difficulty": Settings.difficulty,
		"selected_max_errors": Settings.max_errors,
		"seed": Settings.seed,
		"is_daily": Settings.is_daily,
		"is_win": is_win,
	})
	
	# Записываем сложность
	var difficulty_name = Settings.DIFFICULTS.get(int(current_difficulty), "Неизвестно")
	result_difficult.text = difficulty_name
	
	# Записываем время
	var total_seconds = int(elapsed_time)
	var minutes = total_seconds / 60
	var seconds = total_seconds % 60
	result_time.text = "%02d:%02d" % [minutes, seconds]
	
func _on_restart_pressed() -> void:
	# Снимаем паузу
	get_tree().paused = false
	
	# Удаляем сохранение
	Settings.delete_save()
	
	# Сбрасываем игровое состояние
	errors_count = 0
	elapsed_time = 0.0
	undo_history.clear()
	selected_button = Vector2(-1, -1)
	
	# Скрываем result_screen
	result_screen.visible = false
	
	# Устанавливаем сложность обратно
	Settings.difficulty = current_difficulty
	
	Stats.on_game_start(int(current_difficulty))
	
	# ВАЖНО: Используем тот же сид для идентичной игры!
	rng.seed = Settings.seed
	
	
	PycoLog.log_event_by_type("game_restart", {
		"difficulty": Settings.difficulty,
		"selected_max_errors": Settings.max_errors,
		"seed": Settings.seed,
		"is_daily": Settings.is_daily,
	})
	
	# Создаём новую игру (с тем же сидом)
	_create_empty_grid()
	_fill_grid(solution_grid)
	_create_puzzle(Settings.difficulty)
	_populate_render_grid()
	
	for i in range(GRID_SIZE):
		for j in range(GRID_SIZE):
			render_grid[i][j].normal()
	
	
	# Запускаем игру
	game_started = true
	_update_number_counts()
	_update_errors_count()
	_update_time_label()
	
	print("Game restarted with difficulty: ", current_difficulty)

func init_game_with_seed(seed_value: int):
	# Создаём игру с конкретным сидом
	current_seed = seed_value
	rng.seed = current_seed
	
	print("Starting game with custom seed: ", current_seed)
	
	_create_empty_grid()
	_fill_grid(solution_grid)
	_create_puzzle(Settings.difficulty)
	_populate_render_grid()


func _on_to_menu_pressed() -> void:
	Settings.delete_save()
	
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/Menu.tscn")


# Измените функцию _check_and_animate_completions
func _check_and_animate_completions(row: int, col: int):
	# Проверяем заполнен ли столбец
	var column_complete = true
	for i in range(GRID_SIZE):
		if puzzle[i][col] == 0:
			column_complete = false
			break
	
	# Проверяем заполнена ли строка
	var row_complete = true
	for j in range(GRID_SIZE):
		if puzzle[row][j] == 0:
			row_complete = false
			break
	
	# Проверяем заполнен ли квадрат 3x3
	var region_row = row / 3  # 0, 1 или 2
	var region_col = col / 3  # 0, 1 или 2
	var region_complete = _check_region_complete(region_row, region_col)
	
	# Запускаем анимации
	if column_complete:
		_animate_column(col)
	
	if row_complete:
		_animate_row(row)
	
	if region_complete:
		_animate_region_spiral(region_row, region_col)

# Проверка заполнен ли регион 3x3
func _check_region_complete(region_row: int, region_col: int) -> bool:
	var start_row = region_row * 3
	var start_col = region_col * 3
	
	for i in range(start_row, start_row + 3):
		for j in range(start_col, start_col + 3):
			if puzzle[i][j] == 0:
				return false
	
	return true

# Анимация региона 3x3 по спирали
func _animate_region_spiral(region_row: int, region_col: int):
	var start_row = region_row * 3
	var start_col = region_col * 3
	
	# Порядок обхода по спирали (координаты относительно региона 3x3)
	# Начинаем с (0,0) - левый верхний угол
	var spiral_order = [
		Vector2i(0, 0),  # 1. Левый верхний
		Vector2i(0, 1),  # 2. Вправо
		Vector2i(0, 2),  # 3. Вправо
		Vector2i(1, 2),  # 4. Вниз
		Vector2i(2, 2),  # 5. Вниз
		Vector2i(2, 1),  # 6. Влево
		Vector2i(2, 0),  # 7. Влево
		Vector2i(1, 0),  # 8. Вверх
		Vector2i(1, 1),  # 9. Центр (вправо)
	]
	
	# Анимируем каждую клетку с задержкой
	for index in range(spiral_order.size()):
		var local_pos = spiral_order[index]
		var global_row = start_row + local_pos.x
		var global_col = start_col + local_pos.y
		
		var cell = render_grid[global_row][global_col]
		var delay = index * 0.05  # Задержка 0.1 сек между клетками
		
		_animate_cell_label(cell, delay)

# Анимация столбца (сверху вниз)
func _animate_column(col: int):
	for i in range(GRID_SIZE):
		var cell = render_grid[i][col]
		var delay = i * 0.05  # Задержка для каждой следующей клетки
		_animate_cell_label(cell, delay)

# Анимация строки (слева направо)
func _animate_row(row: int):
	for j in range(GRID_SIZE):
		var cell = render_grid[row][j]
		var delay = j * 0.05  # Задержка для каждой следующей клетки
		_animate_cell_label(cell, delay)

# Анимация Label в клетке
func _animate_cell_label(cell: Cell, delay: float):
	var label = cell.get_node("Label")
	
	# Создаём tween для анимации
	var tween = create_tween()
	
	# Задержка перед началом анимации
	if delay > 0:
		tween.tween_interval(delay)
	
	# Увеличение до 1.2
	tween.tween_property(label, "scale", Vector2(1.25, 1.25), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	# Уменьшение обратно до 1.0
	tween.tween_property(label, "scale", Vector2(1.0, 1.0), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)

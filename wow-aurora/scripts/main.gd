extends Node2D

const BASE_SCREEN_SIZE: Vector2i = Vector2i(1080, 1920)
const HALF_BASE_SCREEN_SIZE: Vector2i = BASE_SCREEN_SIZE / 2
const CELL_SIZE: Vector2i = Vector2i(134, 132)
const FONT_SETTINGS = preload("res://data/font.tres")
const FONT_END_SETTINGS = preload("res://data/font2.tres")
const TTF_FONT = preload("res://assets/Montserrat-Bold.ttf")
const BACKGROUNDS_DATA = preload("res://data/backgrounds_data.tres")
const LETTER_SCENE = preload("res://scenes/letter.tscn")
const CELL_SCENE = preload("res://scenes/cell.tscn")
const MAX_CROSSWORD_SIZE: float = 1080.0  # Максимальный размер области для кроссворда
const MIN_SCALE: float = 0.5  # Минимальный масштаб (для больших кроссвордов)
const MAX_SCALE: float = 1.25  # Максимальный масштаб (для маленьких кроссвордов)
const OPTIMAL_FILL_RATIO: float = 0.8  # Кроссворд должен занимать 70% от доступной области

# Добавьте переменную для хранения текущего масштаба
var crossword_scale: float = 1.0

@export var level_file_name: String = "level1.json"
@export var level_color: Color
@export var background_texture: Texture


var bonus_words_found: Array = []
var revealed_cells: Array = []
var letter_pool: Array[Letter] = []
var cell_pool: Array[Node2D] = []
var active_tweens: Array[Tween] = []
var shuffle_button_tween: Tween = null
var shuffle_button_hide: bool = false

var crossword_grid: Array = []
var level_letters: Array = []
var level_color_string: String = ""
var level_words: Array = [] 
var letter_nodes: Array = []
var cell_nodes: Array = []
var found_words: Dictionary = {}
var flying_letters: Array = []  
var selected_letters: Array = []
var is_selecting: bool = false
var total_words_to_find: int = 0
var words_found_count: int = 0
signal level_completed  
var active_animations: int = 0 
var screen_size 

# Путь к сценам
const LETTER_SCENE_PATH = "res://scenes/letter.tscn"
const CELL_SCENE_PATH = "res://scenes/cell.tscn"

const LETTER_CIRCLE_RADIUS = 220
const CELL_OFFSET = 8

const LEVEL_COMPLETE_SCENE = preload("res://scenes/level_complete.tscn")

var level_start_time: float = 0.0

@onready var camera: Camera2D = $Camera
@onready var background: Sprite2D = $Background
@onready var rotary: Sprite2D = $Rotary
@onready var crossword_center: Node2D = $CrosswordCenter
@onready var current_line: Line2D = $Rotary/Line
@onready var level_label: Label = $LevelLabel
@onready var shuffle_button = $Rotary/ShuffleButton
@onready var current_word_label: Label = $CurrentWord
@onready var help_button: TextureButton = $HintButton
@onready var hints_count_label: Label = $HintButton/CountLeft
@onready var dict_sprite: Sprite2D = $Dict
@onready var dict_progress: TextureProgressBar = $Dict/DictTextureProgressBar

func _ready():
	rezoom()
	# Подключаем обработчик кнопки подсказки
	if help_button:
		help_button.pressed.connect(_on_help_button_pressed)
		update_hints_display()
	# Определяем какой уровень загружать
	var level_path: String = ""
	
	Engine.max_fps = 120
	
	WordsDictionary.get_instance()
	
	update_bonus_progress_display()
	
	# Если есть текущий уровень в GameManager
	if GameManager.current_level_index >= 0 and GameManager.current_level_index < GameManager.levels_list.size():
		level_path = GameManager.get_level_path_by_index(GameManager.current_level_index)
	elif not level_file_name.is_empty():
		level_path = "res://levels/" + level_file_name + ".json"
	else:
		if GameManager.levels_list.size() > 0:
			level_path = GameManager.get_level_path_by_index(0)
	print(level_path)
	if level_path != "" and FileAccess.file_exists(level_path):
		initialize_level(level_path)
		level_start_time = Time.get_ticks_msec() / 1000.0

	if shuffle_button:
		shuffle_button.shuffle_pressed.connect(_on_shuffle_pressed)

func _input(event):
	"""Обработка ввода пользователя"""
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			start_selection()
		else:
			end_selection()
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if is_selecting:
			update_line_to_cursor(event.position)

func _notification(what):
	"""Обработка системных уведомлений"""
	if what == NOTIFICATION_WM_CLOSE_REQUEST or \
	   what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Сохраняем прогресс при закрытии игры
		PycoLog.log_event_by_type("game_close", 
			{
				"level": str(GameManager.current_level),
			}
		)
		GameManager.save_game()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Engine.max_fps = 5  # Минимальный FPS в паузе
		pause_all_animations()
		GameManager.save_game()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		Engine.max_fps = 120  # Минимальный FPS в паузе
		resume_all_animations()

func rezoom() -> void:
	screen_size = get_viewport().get_visible_rect().size
	
	var base_aspect = float(BASE_SCREEN_SIZE.x) / float(BASE_SCREEN_SIZE.y)
	var screen_aspect = float(screen_size.x) / float(screen_size.y)
	
	var width_scale = screen_size.x / BASE_SCREEN_SIZE.x
	var height_scale = screen_size.y / BASE_SCREEN_SIZE.y
	
	var zoom_factor = min(width_scale, height_scale)
	
	$Camera.zoom = Vector2(zoom_factor, zoom_factor)
	
	PycoLog.log_event_by_type("game_start", 
		{
			"widht": str(screen_size.x),
			"height": str(screen_size.y)
		}
	)
	

func setup_background():
	"""
	Настраивает фоновое изображение с правильным масштабированием
	Масштабирует изображение чтобы покрыть весь экран без искажений (cover mode)
	"""
	if background_texture == null:
		background.texture = null
		return
	
	# Устанавливаем текстуру
	background.texture = background_texture
	
	var screen_size = get_viewport().get_visible_rect().size
	
	# Рассчитываем новый зум на основе ширины экрана
	var zoom_scale = screen_size.x / BASE_SCREEN_SIZE.x
	
	var texture_size = background.texture.get_size()
	var visible_size = screen_size / camera.zoom
	var scale_x = visible_size.x / texture_size.x
	var scale_y = visible_size.y / texture_size.y
	var final_scale = max(scale_x, scale_y)
	
	# Применяем масштаб
	background.scale = Vector2(final_scale, final_scale)
	
	# Центрируем фон
	background.position = Vector2.ZERO

func load_level(file_path: String) -> bool:
	"""
	Загружает уровень из JSON файла
	Ожидаемый формат JSON:
	{
		"crossword": [["A", "B", "C"], ["D", "", "E"], ...],
		"letters": ["A", "B", "C", "D", "E"],
		"color": "#FF5733",
		"background": "res://assets/backgrounds/background1.png"  // опционально
	}
	"""
	if not FileAccess.file_exists(file_path):
		return false
	
	var file = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return false
	
	var json_string = file.get_as_text()
	file.close()
	
	var json = JSON.new()
	var parse_result = json.parse(json_string)
	print(parse_result)
	if parse_result != OK:
		return false
	
	var level_data = json.data
	
	if not level_data.has("crossword") or not level_data.has("letters") or not level_data.has("color"):
		return false
	
	crossword_grid = level_data["crossword"]
	level_letters = level_data["letters"]
	level_color_string = level_data["color"]
	
	if level_data.has("background") and level_data["background"] != "":
		var background_name = level_data["background"]
		
		if BACKGROUNDS_DATA:
			background_texture = BACKGROUNDS_DATA.get_background(background_name)
			if background_texture:
				setup_background()
			else:
				background_texture = null
		else:
			background_texture = null
	else:
		background_texture = BACKGROUNDS_DATA.get_background("default")
		if background_texture:
			setup_background()
	
	scan_crossword_for_words()
	
	# Конвертируем цвет из строки
	level_color = Color(level_color_string)
	
	PycoLog.log_event_by_type("level_start", 
		{
			"level": str(GameManager.current_level),
		}
	)

	return true

func create_letter_circle():
	"""
	Создает буквы по кругу вокруг Rotary с использованием object pooling
	Первая буква всегда располагается сверху (90 градусов)
	"""
	# Очищаем старые буквы
	clear_letters()
	
	if level_letters.is_empty():
		return
	
	var letter_count = level_letters.size()
	
	# Смещение чтобы первая буква была сверху (-PI/2 = -90 градусов)
	var start_angle = -PI / 2
	
	for i in range(letter_count):
		# Вычисляем угол для текущей буквы с учетом смещения
		var angle = start_angle + (2 * PI * i) / letter_count
		
		# Получаем букву из пула или создаем новую
		var letter_instance = get_pooled_letter()
		
		# Вычисляем позицию буквы
		var x = cos(angle) * LETTER_CIRCLE_RADIUS
		var y = sin(angle) * LETTER_CIRCLE_RADIUS
		letter_instance.position = Vector2(x, y)
		
		# Добавляем букву как дочерний элемент Rotary
		rotary.add_child(letter_instance)
		
		# Устанавливаем параметры буквы ПОСЛЕ добавления в сцену
		letter_instance.set_letter(level_letters[i])
		letter_instance.set_level_color(level_color)
		
		# Подключаем сигналы буквы (отключаем сначала на всякий случай)
		if not letter_instance.letter_pressed.is_connected(_on_letter_pressed):
			letter_instance.letter_pressed.connect(_on_letter_pressed)
		if not letter_instance.letter_entered.is_connected(_on_letter_entered):
			letter_instance.letter_entered.connect(_on_letter_entered)
		
		# Сохраняем ссылку на букву
		letter_nodes.append(letter_instance)
	

func get_pooled_letter() -> Letter:
	"""Получает букву из пула или создает новую"""
	if letter_pool.size() > 0:
		var letter = letter_pool.pop_back()
		# Сбрасываем состояние буквы
		letter.deselect_letter()
		letter.visible = true
		letter.set_process_mode(Node.PROCESS_MODE_INHERIT)
		return letter
	else:
		# Если пул пуст, создаем новую букву
		return LETTER_SCENE.instantiate()

func clear_letters():
	"""
	Удаляет все созданные буквы с возвратом в пул
	"""
	for letter in letter_nodes:
		if is_instance_valid(letter):
			# Отключаем сигналы чтобы избежать ошибок
			if letter.letter_pressed.is_connected(_on_letter_pressed):
				letter.letter_pressed.disconnect(_on_letter_pressed)
			if letter.letter_entered.is_connected(_on_letter_entered):
				letter.letter_entered.disconnect(_on_letter_entered)
			
			# Убираем из родителя
			if letter.get_parent():
				letter.get_parent().remove_child(letter)
			
			# Возвращаем в пул
			return_letter_to_pool(letter)
	
	letter_nodes.clear()

func calculate_crossword_scale() -> float:
	"""Вычисляет оптимальный масштаб для кроссворда"""
	if crossword_grid.is_empty():
		return 1.0
	
	var rows = crossword_grid.size()
	var cols = crossword_grid[0].size() if rows > 0 else 0
	
	# Вычисляем базовый размер кроссворда без масштабирования
	var base_width = cols * CELL_SIZE.x + (cols - 1) * CELL_OFFSET
	var base_height = rows * CELL_SIZE.y + (rows - 1) * CELL_OFFSET
	
	# Находим максимальный размер (ширина или высота)
	var max_dimension = max(base_width, base_height)
	
	# Вычисляем необходимый масштаб
	var target_size = MAX_CROSSWORD_SIZE * OPTIMAL_FILL_RATIO
	var scale = target_size / max_dimension
	
	# Ограничиваем масштаб в разумных пределах
	scale = clamp(scale, MIN_SCALE, MAX_SCALE)

	return scale

func return_letter_to_pool(letter: Letter):
	"""Возвращает букву в пул для переиспользования"""
	if not is_instance_valid(letter):
		return
	
	# Сбрасываем состояние
	letter.deselect_letter()
	letter.visible = false
	letter.set_process_mode(Node.PROCESS_MODE_DISABLED)
	
	# Добавляем в пул
	letter_pool.append(letter)

func clear_cells():
	"""
	Удаляет все клетки кроссворда с возвратом в пул
	"""
	for cell in cell_nodes:
		if is_instance_valid(cell):
			# Убираем из родителя
			if cell.get_parent():
				cell.get_parent().remove_child(cell)
			
			# Возвращаем в пул
			return_cell_to_pool(cell)
	
	cell_nodes.clear()

func return_cell_to_pool(cell: Node2D):
	"""Возвращает клетку в пул для переиспользования"""
	if not is_instance_valid(cell):
		return
	
	# Очищаем детские элементы (буквы в клетках)
	for child in cell.get_children():
		if child is Label:
			child.queue_free()
	
	# Сбрасываем состояние
	cell.visible = false
	cell.set_process_mode(Node.PROCESS_MODE_DISABLED)
	
	# Сбрасываем цвет и масштаб клетки
	var sprite = cell.get_node_or_null("Sprite")
	if sprite:
		sprite.modulate = Color.WHITE
	cell.scale = Vector2.ONE
	
	# Добавляем в пул
	cell_pool.append(cell)

func initialize_level(file_path: String):
	"""
	Инициализирует игру загрузкой уровня и созданием букв
	"""
	if load_level(file_path):
		create_letter_circle()
		create_crossword()
		level_label.text = "УРОВЕНЬ %d" % GameManager.current_level

func create_crossword():
	"""
	Создает визуальное представление кроссворда из клеток с использованием пула
	"""
	# Очищаем старые клетки
	clear_cells()
	
	if crossword_grid.is_empty():
		return
	
	var rows = crossword_grid.size()
	var cols = crossword_grid[0].size() if rows > 0 else 0
	
	# Вычисляем общий размер кроссворда с учетом отступов
	var total_width = cols * CELL_SIZE.x + (cols - 1) * CELL_OFFSET
	var total_height = rows * CELL_SIZE.y + (rows - 1) * CELL_OFFSET
	
	# Вычисляем смещение для центрирования
	var start_x = -total_width / 2.0 + CELL_SIZE.x / 2.0
	var start_y = -total_height / 2.0 + CELL_SIZE.y / 2.0

	# Создаем клетки для каждой ячейки с буквой
	for row in range(rows):
		for col in range(cols):
			var cell_value = crossword_grid[row][col]
			
			# Проверяем, нужно ли создавать клетку
			if should_create_cell(cell_value):
				# Получаем клетку из пула
				var cell_instance = get_pooled_cell()
				
				# Вычисляем позицию клетки с учетом отступов
				var x = start_x + col * (CELL_SIZE.x + CELL_OFFSET)
				var y = start_y + row * (CELL_SIZE.y + CELL_OFFSET)
				cell_instance.position = Vector2(x, y)
				
				# Добавляем клетку в CrosswordCenter
				crossword_center.add_child(cell_instance)
				
				# Сохраняем ссылку на клетку
				cell_nodes.append(cell_instance)
	
	crossword_scale = calculate_crossword_scale()
	apply_crossword_scale()

func apply_crossword_scale():
	"""Применяет вычисленный масштаб к кроссворду"""
	if crossword_center:
		crossword_center.scale = Vector2(crossword_scale, crossword_scale)

func get_pooled_cell() -> Node2D:
	"""Получает клетку из пула или создает новую"""
	if cell_pool.size() > 0:
		var cell = cell_pool.pop_back()
		cell.visible = true
		cell.set_process_mode(Node.PROCESS_MODE_INHERIT)
		# Очищаем старые детские элементы (буквы)
		for child in cell.get_children():
			if child is Label:
				child.queue_free()
		return cell
	else:
		# Если пул пуст, создаем новую клетку
		return CELL_SCENE.instantiate()

func should_create_cell(cell_value) -> bool:
	"""
	Определяет, нужно ли создавать клетку для данного значения
	"""
	if cell_value == null:
		return false
	
	var value_str = str(cell_value).strip_edges()
	
	# Не создаем клетку для пустых значений, точек и пробелов
	if value_str == "" or value_str == "." or value_str == " ":
		return false
	
	return true

func start_selection():
	"""Начинает процесс выбора букв"""
	is_selecting = true
	clear_selection()

func end_selection():
	"""Заканчивает процесс выбора букв"""
	if is_selecting:
		is_selecting = false
		process_selected_word()
		clear_selection()
		
		if shuffle_button:
			shuffle_button.show_animated()

func _on_letter_pressed(letter):
	"""Обработка нажатия на букву"""
	if not is_selecting:
		start_selection()
		

	
	# Скрываем кнопку шаффла через компонент
	if shuffle_button:
		shuffle_button.hide_animated()

	add_letter_to_selection(letter)
	current_word_label.text = get_selected_word()

func _on_letter_entered(letter):
	"""Обработка наведения на букву во время выбора"""
	if is_selecting and not letter.is_selected:
		add_letter_to_selection(letter)
		current_word_label.text = get_selected_word()

func add_letter_to_selection(letter):
	"""Добавляет букву к выбранным"""
	if letter.is_selected:
		return  # Буква уже выбрана
	
	letter.select_letter()
	selected_letters.append(letter)
	update_connection_line()

func clear_selection():
	"""Очищает выбор букв"""
	for letter in selected_letters:
		letter.deselect_letter()
	
	current_word_label.text = ""
	
	selected_letters.clear()
	current_line.clear_points()

func get_selected_word() -> String:
	"""Возвращает слово из выбранных букв"""
	var word = ""
	for letter in selected_letters:
		word += letter.letter_text
	return word

func update_connection_line():
	"""Обновляет линию соединения между выбранными буквами"""
	current_line.clear_points()
	
	if selected_letters.size() < 1:
		return
	
	# Устанавливаем цвет линии в цвет уровня
	current_line.default_color = level_color
	
	# Добавляем точки для всех выбранных букв
	for letter in selected_letters:
		var global_pos = letter.get_center_position()
		var local_pos = current_line.to_local(global_pos)
		current_line.add_point(local_pos)

func update_line_to_cursor(cursor_pos: Vector2):
	"""Обновляет линию до текущей позиции курсора"""
	if selected_letters.size() > 0:
		# Обновляем основную линию
		update_connection_line()
		
		# Преобразуем экранные координаты в мировые с учетом камеры
		var world_pos = get_global_mouse_position()
		
		# Преобразуем мировые координаты в локальные координаты Line2D
		var line_local_pos = current_line.to_local(world_pos)
		
		# Добавляем точку к линии
		current_line.add_point(line_local_pos)

func get_world_position_from_screen(screen_pos: Vector2) -> Vector2:
	"""Преобразует экранные координаты в мировые с учетом камеры и zoom"""
	var viewport = get_viewport()
	var camera = $Camera
	
	if camera == null:
		return screen_pos
	
	# Получаем размер viewport
	var viewport_size = viewport.get_visible_rect().size
	
	# Преобразуем экранные координаты в координаты viewport (центрированные)
	var viewport_pos = screen_pos - viewport_size / 2
	
	# Применяем обратный zoom камеры
	var world_pos = viewport_pos / camera.zoom
	
	# Добавляем позицию камеры
	world_pos += camera.global_position
	
	return world_pos


func process_selected_word():
	"""Обрабатывает выбранное слово (заглушка)"""
	var word = get_selected_word()
	if word.length() > 0:
		check_word(word)

func check_word(word: String):
	"""Проверяет правильность слова"""
	if word.length() < 2:
		return
	
	var word_upper = word.to_upper()
	
	# Сначала проверяем в кроссворде
	var is_crossword_word = word_upper in level_words
	
	if is_crossword_word:
		var found_position = find_word_in_crossword(word_upper)
		if found_position != null and not found_position.is_empty():
			if not is_word_already_found(word_upper, found_position):
				create_flying_letters(word_upper, found_position)
	else:
		# Проверяем в глобальном словаре для бонусных слов
		if WordsDictionary.check_word(word_upper):
			# Проверяем, не нашли ли мы уже это слово на этом уровне
			if not word_upper in bonus_words_found:
				bonus_words_found.append(word_upper)
				process_bonus_word(word_upper)

func find_word_in_crossword(word: String) -> Dictionary:
	var horizontal_result = find_horizontal_word(word)
	if not horizontal_result.is_empty():
		return horizontal_result
	
	var vertical_result = find_vertical_word(word)
	if not vertical_result.is_empty():
		return vertical_result
	
	return {}

func find_horizontal_word(word: String) -> Dictionary:
	var rows = crossword_grid.size()
	if rows == 0:
		return {}
	
	var cols = crossword_grid[0].size()
	
	for row in range(rows):
		for col in range(cols - word.length() + 1):
			var can_place = true
			var found_word = ""
			
			if col > 0:
				var before_cell = crossword_grid[row][col - 1]
				if should_create_cell(before_cell):
					continue
			
			if col + word.length() < cols:
				var after_cell = crossword_grid[row][col + word.length()]
				if should_create_cell(after_cell):
					continue
			
			for i in range(word.length()):
				var cell_value = crossword_grid[row][col + i]
				
				if cell_value != "" and cell_value != " " and cell_value != ".":
					found_word += str(cell_value).to_upper()
				else:
					can_place = false
					break

			if can_place and found_word == word:
				return {
					"row": row,
					"col": col,
					"direction": "горизонтально",
					"word": word
				}
	return {}

func find_vertical_word(word: String) -> Dictionary:
	var rows = crossword_grid.size()
	if rows == 0:
		return {}
	
	var cols = crossword_grid[0].size()
	
	for col in range(cols):
		for row in range(rows - word.length() + 1):
			var can_place = true
			var found_word = ""
			
			# Проверяем что ПЕРЕД словом нет буквы (если это не начало столбца)
			if row > 0:
				var before_cell = crossword_grid[row - 1][col]
				if should_create_cell(before_cell):
					# Перед словом есть буква - это не отдельное слово
					continue
			
			# Проверяем что ПОСЛЕ слова нет буквы (если это не конец столбца)
			if row + word.length() < rows:
				var after_cell = crossword_grid[row + word.length()][col]
				if should_create_cell(after_cell):
					# После слова есть буква - это не отдельное слово
					continue
			
			# Проверяем само слово
			for i in range(word.length()):
				var cell_value = crossword_grid[row + i][col]
				
				# Отладочный вывод
				if cell_value != "" and cell_value != " " and cell_value != ".":
					found_word += str(cell_value).to_upper()
				else:
					can_place = false
					break

			if can_place and found_word == word:
				return {
					"row": row,
					"col": col,
					"direction": "вертикально",
					"word": word
				}
	
	return {}

func scan_crossword_for_words():
	"""
	Автоматически находит все слова в кроссворде
	"""
	level_words.clear()
	
	# Ищем горизонтальные слова
	var horizontal_words = find_all_horizontal_words()
	
	# Ищем вертикальные слова  
	var vertical_words = find_all_vertical_words()
	
	# Объединяем все слова и убираем дубликаты
	var all_words = []
	all_words.append_array(horizontal_words)
	all_words.append_array(vertical_words)
	
	# Убираем дубликаты и сортируем
	for word in all_words:
		if word not in level_words:
			level_words.append(word)
	
	level_words.sort()
	
	total_words_to_find = level_words.size()
	words_found_count = 0
	

func find_all_horizontal_words() -> Array:
	"""Находит все горизонтальные слова в кроссворде"""
	var words = []
	var rows = crossword_grid.size()
	if rows == 0:
		return words
	
	var cols = crossword_grid[0].size()
	
	for row in range(rows):
		var current_word = ""
		var word_start_col = -1
		
		for col in range(cols + 1):  # +1 чтобы обработать последнее слово
			var has_letter = false
			var cell_value = ""
			
			if col < cols:
				cell_value = crossword_grid[row][col]
				has_letter = should_create_cell(cell_value)
			
			if has_letter:
				# Начинаем или продолжаем слово
				if current_word == "":
					word_start_col = col
				current_word += str(cell_value).to_upper()
			else:
				# Заканчиваем слово если оно есть
				if current_word.length() >= 2:  # Минимум 2 буквы
					words.append(current_word)
				current_word = ""
				word_start_col = -1
	
	return words

func find_all_vertical_words() -> Array:
	"""Находит все вертикальные слова в кроссворде"""
	var words = []
	var rows = crossword_grid.size()
	if rows == 0:
		return words
	
	var cols = crossword_grid[0].size()
	
	for col in range(cols):
		var current_word = ""
		var word_start_row = -1
		
		for row in range(rows + 1):  # +1 чтобы обработать последнее слово
			var has_letter = false
			var cell_value = ""
			
			if row < rows:
				cell_value = crossword_grid[row][col]
				has_letter = should_create_cell(cell_value)
			
			if has_letter:
				# Начинаем или продолжаем слово
				if current_word == "":
					word_start_row = row
				current_word += str(cell_value).to_upper()
			else:
				# Заканчиваем слово если оно есть
				if current_word.length() >= 2:  # Минимум 2 буквы
					words.append(current_word)
				current_word = ""
				word_start_row = -1
	
	return words


func create_flying_letters(word: String, word_position: Dictionary):
	"""Создает летящие буквы для найденного слова"""
	var letters_to_fly = []
	
	# Создаем копии букв для анимации
	for i in range(selected_letters.size()):
		var original_letter = selected_letters[i]
		
		# Создаем новый Label для летящей буквы
		var flying_label = Label.new()
		flying_label.text = original_letter.letter_text
		
		# Создаем LabelSettings с тенью
		var label_settings = LabelSettings.new()
		
		# Настраиваем шрифт
		label_settings.font = TTF_FONT
		label_settings.font_size = 132
		
		# Настраиваем основной цвет текста
		label_settings.font_color = Color.WHITE
		
		# Настраиваем тень
		label_settings.shadow_color = Color(0, 0, 0, 0.6)  # Черная тень с прозрачностью
		label_settings.shadow_offset = Vector2(2, 2)        # Смещение тени вправо и вниз
		label_settings.shadow_size = 4                    # Размытие тени
		
		# Применяем настройки к Label
		flying_label.label_settings = label_settings
		
		# Центрируем текст
		flying_label.size = Vector2(200, 200)
		flying_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		flying_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		flying_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		
		# Устанавливаем начальную позицию (где буква в круге)
		var start_pos = original_letter.global_position
		flying_label.global_position = start_pos - Vector2(100, 100)
		
		# Добавляем в сцену на верхний уровень
		flying_label.z_index = 200
		add_child(flying_label)
		
		letters_to_fly.append({
			"label": flying_label,
			"letter": original_letter.letter_text,
			"index": i
		})
	
	flying_letters = letters_to_fly
	
	# Увеличиваем счетчик найденных слов
	words_found_count += 1
	
	# Запускаем анимацию полета
	animate_letters_to_crossword(word, word_position)

func animate_letters_to_crossword(word: String, word_position: Dictionary):
	"""Анимирует полет букв в кроссворд"""
	var row = word_position.row
	var col = word_position.col
	var direction = word_position.direction
	
	# Вычисляем размер кроссворда для правильного позиционирования
	var rows = crossword_grid.size()
	var cols = crossword_grid[0].size() if rows > 0 else 0
	var total_width = cols * CELL_SIZE.x + (cols - 1) * CELL_OFFSET
	var total_height = rows * CELL_SIZE.y + (rows - 1) * CELL_OFFSET
	var start_x = -total_width / 2.0 + CELL_SIZE.x / 2.0
	var start_y = -total_height / 2.0 + CELL_SIZE.y / 2.0
	
	# Считаем количество анимаций
	active_animations = max(0, flying_letters.size())
	
	# Анимируем каждую букву
	for i in range(flying_letters.size()):
		var flying_data = flying_letters[i]
		var flying_label: Label = flying_data.label
		
		# Вычисляем целевую позицию в кроссворде
		var target_row = row
		var target_col = col
		
		if direction == "горизонтально":
			target_col = col + i
		else:  # вертикально
			target_row = row + i
		
		# Находим целевую клетку
		var target_cell = get_cell_at_position(target_row, target_col)
		if target_cell == null:
			active_animations -= 1
			continue
		
		var cell_global_pos = crossword_center.global_position + (target_cell.position * crossword_scale)
		var target_pos = cell_global_pos + Vector2(-67 * crossword_scale, -68 * crossword_scale)
		
		var tween = get_tree().create_tween()
		tween.set_parallel(true)
		tween.set_ease(Tween.EASE_IN_OUT)
		tween.set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(flying_label, "global_position", target_pos, 0.8)
		
		var target_font_size = int(104*crossword_scale)
		tween.tween_method(func(size): 
			flying_label.label_settings.font_size = int(size), #flying_label.add_theme_font_size_override("font_size", int(size)), 
			132, target_font_size, 0.8)
		
		
		#tween.tween_property(flying_label, "scale", Vector2(crossword_scale, crossword_scale), 0.8)
		var target_label_size = Vector2(134 * crossword_scale, 132 * crossword_scale)
		tween.tween_property(flying_label, "size", target_label_size, 0.8)
		
		# Небольшая задержка между буквами для красивого эффекта
		await get_tree().create_timer(0.05).timeout
		#var timer = get_tree().create_timer(0.05)
		#timer.process_callback = Timer.TIMER_PROCESS_PHYSICS  # Будет останавливаться при паузе
		#await timer.timeout
		
		# После завершения анимации
		tween.finished.connect(func(): 
			place_letter_in_cell(flying_label, target_cell, flying_data.letter))
	
	# Помечаем слово как найденное
	mark_word_as_found(word, word_position)
	
	
func place_letter_in_cell(flying_label: Label, cell: Node2D, letter_text: String):
	"""Размещает букву в клетке после анимации"""
	# Удаляем временную летящую букву
	flying_label.queue_free()
	
	var cell_coords = get_cell_coordinates(cell)
	if cell_coords != null:
		var cell_key = str(cell_coords.row) + "_" + str(cell_coords.col)
		if not cell_key in revealed_cells:
			revealed_cells.append(cell_key)
			
	# Создаем постоянную букву в клетке
	var permanent_label = Label.new()
	permanent_label.text = letter_text
	
	var scaled_font_size = int(104 * crossword_scale)
	permanent_label.add_theme_font_size_override("font_size", scaled_font_size)
	permanent_label.label_settings = FONT_END_SETTINGS.duplicate()
	
	permanent_label.add_theme_font_override("font", TTF_FONT)
	
	# Настраиваем позицию и размер
	permanent_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	permanent_label.size = Vector2(134, 132)
	permanent_label.position = Vector2(-67, -68)
	
	# Центрируем текст
	permanent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	permanent_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
	# Добавляем как дочерний элемент клетки
	cell.add_child(permanent_label)
	
	# Анимация пульсации клетки
	animate_cell_pulse(cell)
	
	# Уменьшаем счетчик активных анимаций
	active_animations = max(0, active_animations - 1)
	
	# Если все анимации завершены, проверяем завершение уровня
	if active_animations == 0:
		check_level_completion()
		
func animate_cell_pulse(cell: Node2D):
	"""Анимирует пульсацию клетки и меняет ее цвет"""
	# Находим спрайт клетки
	var cell_sprite = cell.get_node("Sprite")
	if cell_sprite == null:
		return
	
	# Меняем цвет клетки на цвет уровня
	cell_sprite.modulate = level_color
	
	# Создаем анимацию пульсации
	var tween = get_tree().create_tween()
	tween.set_trans(Tween.TRANS_ELASTIC)
	tween.set_ease(Tween.EASE_OUT)
	
	# Сохраняем оригинальный масштаб
	var original_scale = cell.scale
	var pulse_scale = original_scale * 1.2  # Увеличиваем на 20%
	
	# Анимация: увеличение и возврат к исходному размеру
	tween.tween_property(cell, "scale", pulse_scale, 0.2)
	tween.tween_property(cell, "scale", original_scale, 0.3)

func check_level_completion():
	"""Проверяет, все ли слова найдены"""
	
	if words_found_count >= total_words_to_find:
		await get_tree().create_timer(0.5).timeout
		on_level_complete()
	
func on_level_complete():
	"""Вызывается при завершении уровня"""
	# Вычисляем время прохождения
	var time_spent = (Time.get_ticks_msec() / 1000.0) - level_start_time
	
	# Сохраняем прогресс
	GameManager.complete_level(
		GameManager.current_level,
		words_found_count,
		time_spent
	)
	
	PycoLog.log_event_by_type("level_complete", 
		{
			"level": str(GameManager.current_level),
			"time_spent": str(time_spent)
		}
	)
	
	# Показываем экран победы
	show_level_complete_screen()

func show_level_complete_screen():
	for child in get_children():
		if child.name == "LevelComplete":
			return
	
	var complete_screen = LEVEL_COMPLETE_SCENE.instantiate()
	
	add_child(complete_screen)
	
	complete_screen.position = Vector2.ZERO
	complete_screen.z_index = 1000
	
	if complete_screen.has_signal("next_level_requested"):
		complete_screen.next_level_requested.connect(_on_next_level_requested)

func _on_next_level_requested():
	var next_level_path = GameManager.get_next_level_path()

	load_next_level(next_level_path)

func load_next_level(level_path: String):
	"""Загружает следующий уровень без перезагрузки всей сцены"""
	clear_current_level()
	
	if FileAccess.file_exists(level_path):
		initialize_level(level_path)
		level_start_time = Time.get_ticks_msec() / 1000.0
		words_found_count = 0
		found_words.clear()
		update_hints_display()
		update_bonus_progress_display()  # ДОБАВИТЬ
	
func clear_current_level():
	"""Полностью очищает текущий уровень"""
	cleanup_animations()
	clear_letters()
	clear_cells()
	clear_selection()
	revealed_cells.clear()
	bonus_words_found.clear() 
	
	for flying_data in flying_letters:
		if is_instance_valid(flying_data.label):
			flying_data.label.queue_free()
	flying_letters.clear()
	
	for child in get_children():
		if child.name == "LevelComplete" or child.has_method("_on_next_level_pressed"):
			child.visible = false
			child.set_process_mode(Node.PROCESS_MODE_DISABLED)
			child.queue_free()
	
	crossword_grid.clear()
	level_letters.clear()
	level_words.clear()
	found_words.clear()
	
	if background:
		background.texture = null
	
	crossword_scale = 1.0
	if crossword_center:
		crossword_center.scale = Vector2.ONE

func get_cell_at_position(row: int, col: int) -> Node2D:
	"""Находит клетку по координатам в сетке"""
	var cols_count = crossword_grid[0].size() if crossword_grid.size() > 0 else 0
	
	var cell_index = 0
	for r in range(crossword_grid.size()):
		for c in range(cols_count):
			if should_create_cell(crossword_grid[r][c]):
				if r == row and c == col:
					if cell_index < cell_nodes.size():
						return cell_nodes[cell_index]
				cell_index += 1
	
	return null

func mark_word_as_found(word: String, position: Dictionary):
	"""Помечает слово как найденное"""
	var word_key = word + "_" + str(position.row) + "_" + str(position.col)
	found_words[word_key] = position

func is_word_already_found(word: String, position: Dictionary) -> bool:
	"""Проверяет, было ли слово уже найдено"""
	var word_key = word + "_" + str(position.row) + "_" + str(position.col)
	return word_key in found_words


func cleanup_animations():
	"""Очищает все активные анимации чтобы избежать утечек памяти"""
	for tween in active_tweens:
		if is_instance_valid(tween) and tween.is_valid():
			tween.kill()
	active_tweens.clear()

func register_tween(tween: Tween):
	"""Регистрирует tween для последующей очистки"""
	active_tweens.append(tween)
	
	# Автоматически удаляем из списка когда анимация заканчивается
	tween.finished.connect(func(): 
		if tween in active_tweens:
			active_tweens.erase(tween)
	)
	
func _on_shuffle_pressed():
	"""Обработчик нажатия кнопки шаффла"""
	shuffle_letters()

func shuffle_letters():
	"""Перемешивает буквы в круге"""
	if letter_nodes.is_empty() or level_letters.is_empty():
		return
	
	var shuffled_letters = level_letters.duplicate()
	shuffled_letters.shuffle()

	var attempts = 0
	while arrays_equal(shuffled_letters, level_letters) and attempts < 10:
		shuffled_letters.shuffle()
		attempts += 1

	level_letters = shuffled_letters

	animate_shuffle()

func arrays_equal(arr1: Array, arr2: Array) -> bool:
	"""Проверяет равенство двух массивов"""
	if arr1.size() != arr2.size():
		return false
	
	for i in range(arr1.size()):
		if arr1[i] != arr2[i]:
			return false
	
	return true

func animate_shuffle():
	"""Анимирует процесс шаффла с вращением круга"""
	# Блокируем взаимодействие на время анимации
	set_letters_interaction(false)
	
	if shuffle_button:
		shuffle_button.set_enabled(false)
	
	# Создаем анимацию вращения
	var tween = get_tree().create_tween()
	tween.set_parallel(true)
	
	# Вращаем весь круг с буквами
	var original_rotation = rotary.rotation
	tween.tween_property(rotary, "rotation", original_rotation + PI * 2, 0.05)
	#tween.tween_property(rotary, "scale", Vector2(0.8, 0.8), 0.3)
	#tween.tween_property(rotary, "scale", Vector2(1.0, 1.0), 0.3).set_delay(0.3)
	
	# В середине анимации обновляем текст букв
	tween.tween_callback(update_letter_texts)#.set_delay(0.3)
	
	# По завершении включаем обратно взаимодействие
	tween.finished.connect(func():
		set_letters_interaction(true)
		if shuffle_button:
			shuffle_button.set_enabled(true)
	)
	
	# Регистрируем tween для очистки
	register_tween(tween)

func update_letter_texts():
	"""Обновляет текст у всех букв согласно новому порядку"""
	for i in range(min(letter_nodes.size(), level_letters.size())):
		var letter = letter_nodes[i]
		letter.set_letter(level_letters[i])

func set_letters_interaction(enabled: bool):
	"""Включает/выключает взаимодействие с буквами"""
	for letter in letter_nodes:
		if letter and letter.has_method("set_process_mode"):
			if enabled:
				letter.set_process_mode(Node.PROCESS_MODE_INHERIT)
			else:
				letter.set_process_mode(Node.PROCESS_MODE_DISABLED)
		
		# Также отключаем Area2D
		var area = letter.get_node_or_null("Area2D")
		if area:
			area.set_process_mode(Node.PROCESS_MODE_DISABLED if not enabled else Node.PROCESS_MODE_INHERIT)


func update_hints_display():
	"""Обновляет отображение количества подсказок"""
	if hints_count_label:
		hints_count_label.text = str(GameManager.get_hints_count())
		
		# Если подсказок нет, делаем кнопку неактивной визуально
		if GameManager.get_hints_count() <= 0:
			help_button.modulate = Color(0.5, 0.5, 0.5, 0.8)
			help_button.disabled = true
		else:
			help_button.modulate = Color.WHITE
			help_button.disabled = false

func _on_help_button_pressed():
	"""Обработчик нажатия кнопки подсказки"""
	# Проверяем, есть ли подсказки
	if GameManager.get_hints_count() <= 0:
		return
	
	# Получаем случайную неоткрытую букву
	var unrevealed_position = get_random_unrevealed_letter()
	if unrevealed_position == null:
		return
	
	# Используем подсказку
	if not GameManager.use_hint():
		return
	
	# Обновляем отображение количества подсказок
	update_hints_display()
	
	# Открываем букву с анимацией
	reveal_letter_with_animation(unrevealed_position)

func get_random_unrevealed_letter():
	"""Возвращает позицию случайной неоткрытой буквы"""
	var unrevealed_positions = []
	
	# Проходим по всем словам в кроссворде
	for word in level_words:
		var position = find_word_in_crossword(word)
		if position == null or position.is_empty():
			continue
		
		# ВАЖНО: Проверяем, не найдено ли уже это слово целиком
		if is_word_already_found(word, position):
			continue  # Пропускаем уже найденные слова
		
		# Добавляем все позиции букв этого слова
		var row = position.row
		var col = position.col
		var direction = position.direction
		
		for i in range(word.length()):
			var letter_row = row
			var letter_col = col
			
			if direction == "горизонтально":
				letter_col = col + i
			else:  # вертикально
				letter_row = row + i
			
			# Проверяем, не открыта ли уже эта ячейка
			var cell = get_cell_at_position(letter_row, letter_col)
			if cell:
				var has_letter = false
				for child in cell.get_children():
					if child is Label:
						has_letter = true
						break
				
				# Добавляем только если буква еще не открыта
				if not has_letter:
					var cell_key = str(letter_row) + "_" + str(letter_col)
					if not cell_key in revealed_cells:
						unrevealed_positions.append({
							"row": letter_row,
							"col": letter_col,
							"letter": word[i],
							"word": word,
							"word_position": position
						})
	
	# Возвращаем случайную позицию
	if unrevealed_positions.size() > 0:
		return unrevealed_positions[randi() % unrevealed_positions.size()]
	
	return null

func reveal_letter_with_animation(position: Dictionary):
	"""Открывает букву с анимацией"""
	var row = position.row
	var col = position.col
	var letter = position.letter
	
	# Помечаем ячейку как открытую
	var cell_key = str(row) + "_" + str(col)
	revealed_cells.append(cell_key)
	
	# Находим ячейку
	var target_cell = get_cell_at_position(row, col)
	if target_cell == null:
		return
	
	# Создаем букву в ячейке
	var permanent_label = Label.new()
	permanent_label.text = letter
	
	var scaled_font_size = int(104 * crossword_scale)
	permanent_label.add_theme_font_size_override("font_size", scaled_font_size)
	permanent_label.label_settings = FONT_END_SETTINGS.duplicate()
	permanent_label.add_theme_font_override("font", TTF_FONT)
	
	# Настраиваем позицию и размер
	permanent_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	permanent_label.size = Vector2(134, 132)
	permanent_label.position = Vector2(-67, -68)
	
	# Центрируем текст
	permanent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	permanent_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
	# Добавляем с прозрачностью для анимации появления
	permanent_label.modulate = Color(1, 1, 1, 0)
	target_cell.add_child(permanent_label)
	
	# Анимация появления буквы с эффектом "вспышки"
	var tween = get_tree().create_tween()
	
	# Плавное появление буквы
	tween.tween_property(permanent_label, "modulate:a", 1.0, 0.3)
	
	# Пульсация ячейки с цветом уровня
	animate_hint_cell_pulse(target_cell)
	
	# Проверяем, не открылось ли полное слово
	check_if_word_completed(position.word, position.word_position)
	
func animate_hint_cell_pulse(cell: Node2D):
	"""Анимация пульсации для подсказки (использует цвет уровня)"""
	var cell_sprite = cell.get_node("Sprite")
	if cell_sprite == null:
		return
	
	# Используем цвет уровня вместо золотистого
	cell_sprite.modulate = level_color
	
	# Создаем анимацию пульсации
	var tween = get_tree().create_tween()
	tween.set_trans(Tween.TRANS_ELASTIC)
	tween.set_ease(Tween.EASE_OUT)
	
	# Сохраняем оригинальный масштаб
	var original_scale = cell.scale
	var pulse_scale = original_scale * 1.35  # Более заметная пульсация для подсказки
	
	# Анимация масштаба - увеличение и возврат
	tween.tween_property(cell, "scale", pulse_scale, 0.2)
	tween.tween_property(cell, "scale", original_scale, 0.3)
	
	# Дополнительная небольшая пульсация для привлечения внимания
	tween.tween_property(cell, "scale", original_scale * 1.1, 0.15)
	tween.tween_property(cell, "scale", original_scale, 0.15)


func check_if_word_completed(word: String, word_position: Dictionary):
	"""Проверяет, все ли буквы слова открыты через подсказки"""
	var row = word_position.row
	var col = word_position.col
	var direction = word_position.direction
	
	var all_revealed = true
	
	for i in range(word.length()):
		var letter_row = row
		var letter_col = col
		
		if direction == "горизонтально":
			letter_col = col + i
		else:  # вертикально
			letter_row = row + i
		
		var cell_key = str(letter_row) + "_" + str(letter_col)
		
		# Проверяем, открыта ли эта ячейка
		if not cell_key in revealed_cells:
			# Также проверяем, есть ли буква в ячейке (может быть открыта обычным способом)
			var cell = get_cell_at_position(letter_row, letter_col)
			if cell:
				var has_letter = false
				for child in cell.get_children():
					if child is Label:
						has_letter = true
						break
				if not has_letter:
					all_revealed = false
					break
	
	# Если все буквы открыты, помечаем слово как найденное
	if all_revealed:
		mark_word_as_found(word, word_position)
		words_found_count += 1
		check_level_completion()
		
func get_cell_coordinates(cell: Node2D):
	"""Получает координаты ячейки в сетке кроссворда"""
	var cols_count = crossword_grid[0].size() if crossword_grid.size() > 0 else 0
	
	var cell_index = 0
	for r in range(crossword_grid.size()):
		for c in range(cols_count):
			if should_create_cell(crossword_grid[r][c]):
				if cell_index < cell_nodes.size() and cell_nodes[cell_index] == cell:
					return {"row": r, "col": c}
				cell_index += 1
	
	return null

func process_bonus_word(word: String):
	"""Обрабатывает найденное бонусное слово"""
	# Анимация полета букв к словарю
	animate_letters_to_dictionary(word)
	
	# Добавляем прогресс
	var hint_received = GameManager.add_bonus_word_progress()
	
	# Обновляем отображение
	update_bonus_progress_display()
	
	if hint_received:
		# Показываем анимацию получения подсказки
		show_hint_received_animation()
		update_hints_display()

func animate_letters_to_dictionary(word: String):
	"""Анимирует полет букв к иконке словаря"""
	var letters_to_fly = []
	
	# Создаем копии букв для анимации
	for i in range(selected_letters.size()):
		var original_letter = selected_letters[i]
		
		# Создаем летящую букву
		var flying_label = Label.new()
		flying_label.text = original_letter.letter_text
		
		var label_settings = LabelSettings.new()
		label_settings.font = TTF_FONT
		label_settings.font_size = 132
		label_settings.font_color = Color.WHITE
		label_settings.shadow_color = Color(0, 0, 0, 0.6)
		label_settings.shadow_offset = Vector2(2, 2)
		label_settings.shadow_size = 4
		
		flying_label.label_settings = label_settings
		flying_label.size = Vector2(200, 200)
		flying_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		flying_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		flying_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		
		# Устанавливаем начальную позицию
		var start_pos = original_letter.global_position
		flying_label.global_position = start_pos - Vector2(100, 100)
		flying_label.z_index = 200
		
		add_child(flying_label)
		letters_to_fly.append(flying_label)
	
	# Целевая позиция - иконка словаря
	var target_pos = dict_sprite.global_position
	
	# Анимируем каждую букву
	for i in range(letters_to_fly.size()):
		var flying_label = letters_to_fly[i]
		
		var tween = get_tree().create_tween()
		tween.set_parallel(true)
		tween.set_ease(Tween.EASE_IN)
		tween.set_trans(Tween.TRANS_QUAD)
		
		# Летим к словарю
		tween.tween_property(flying_label, "global_position", 
			target_pos - Vector2(50, 50), 0.6)
		
		# Уменьшаем размер
		tween.tween_property(flying_label, "scale", Vector2(0.3, 0.3), 0.6)
		
		# Исчезаем
		tween.tween_property(flying_label, "modulate:a", 0.0, 0.6)
		
		# Удаляем после анимации
		tween.finished.connect(func(): 
			flying_label.queue_free()
			if i == letters_to_fly.size() - 1:
				animate_dictionary_pulse()
		)
		
		# Небольшая задержка между буквами
		await get_tree().create_timer(0.05).timeout
		#var timer = get_tree().create_timer(0.05)
		#timer.process_callback = Timer.TIMER_PROCESS_PHYSICS  # Будет останавливаться при паузе
		#await timer.timeout

func animate_dictionary_pulse():
	"""Анимация пульсации словаря при получении слова"""
	var tween = get_tree().create_tween()
	tween.set_trans(Tween.TRANS_ELASTIC)
	tween.set_ease(Tween.EASE_OUT)
	
	var original_scale = dict_sprite.scale
	var pulse_scale = original_scale * 1.3
	
	tween.tween_property(dict_sprite, "scale", pulse_scale, 0.2)
	tween.tween_property(dict_sprite, "scale", original_scale, 0.3)

func update_bonus_progress_display():
	"""Обновляет отображение прогресса бонусных слов"""
	if dict_progress:
		var progress = GameManager.get_bonus_progress_percent()
		dict_progress.value = progress
		
		# Если достигнут максимум подсказок, меняем цвет
		if GameManager.get_hints_count() >= GameManager.MAX_HINTS:
			dict_progress.modulate = Color(0.7, 0.7, 0.7, 1.0)
		else:
			dict_progress.modulate = Color.WHITE

func show_hint_received_animation():
	"""Показывает анимацию получения подсказки"""
	# Создаем временный текст "+1"
	var plus_label = Label.new()
	plus_label.text = "+1"
	plus_label.add_theme_font_size_override("font_size", 60)
	plus_label.modulate = level_color
	
	# Позиция рядом с кнопкой подсказок
	plus_label.global_position = help_button.global_position + Vector2(50, -30)
	plus_label.z_index = 300
	
	add_child(plus_label)
	
	# Анимация подъема и исчезновения
	var tween = get_tree().create_tween()
	tween.set_parallel(true)
	
	tween.tween_property(plus_label, "position:y", 
		plus_label.position.y - 50, 1.0)
	tween.tween_property(plus_label, "modulate:a", 0.0, 1.0)
	
	tween.finished.connect(func(): plus_label.queue_free())


func pause_all_animations():
	"""Приостанавливает все анимации"""
	# Останавливаем все твины
	for tween in active_tweens:
		if is_instance_valid(tween) and tween.is_valid():
			tween.pause()
	
	# Останавливаем анимации кнопки shuffle
	if shuffle_button:
		shuffle_button.pause_animations()
	
	# Отключаем таймеры и процессы
	set_process(false)
	set_physics_process(false)

func resume_all_animations():
	"""Возобновляет все анимации"""
	# Возобновляем твины
	for tween in active_tweens:
		if is_instance_valid(tween) and tween.is_valid():
			tween.play()
	
	if shuffle_button:
		shuffle_button.resume_animations()
	
	set_process(true)
	set_physics_process(true)

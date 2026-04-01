extends Node2D
class_name Game

# Обычные фигуры для нормальной игры
var shapes = [
		# Квадрат 1x1
		[[1]],
		# Квадрат 2x2
		[
			[1,1],
			[1,1]
		],
		# Квадрат 3x3
		[
			[1,1,1],
			[1,1,1],
			[1,1,1]
		],
		# Прямоугольники 2x3
		[
			[1,1],
			[1,1],
			[1,1]
		],
		[
			[1,1,1],
			[1,1,1],
		],
		# L-образная
		[
			[1,0],
			[1,0],
			[1,1]
		],[
			[0,1],
			[0,1],
			[1,1]
		],[
			[1,1],
			[0,1],
			[0,1]
		],[
			[1,1],
			[1,0],
			[1,0]
		],
		# T-образная
		[
			[1,1,1],
			[0,1,0]
		],[
			[0,1,0],
			[1,1,1]
		],[
			[1,0],
			[1,1],
			[1,0],
		],[
			[0,1],
			[1,1],
			[0,1],
		],
		# Угол
		[
			[1,1],
			[1,0]
		],[
			[0,1],
			[1,1]
		],[
			[1,0],
			[1,1]
		],[
			[1,1],
			[0,1]
		],
		# Большой угол
		[
			[1,1,1],
			[1,0,0],
			[1,0,0],
		],[
			[0,0,1],
			[0,0,1],
			[1,1,1],
		],[
			[1,0,0],
			[1,0,0],
			[1,1,1],
		],[
			[1,1,1],
			[0,0,1],
			[0,0,1],
		],
		# 2-линия
		[[1,1]],
		[[1],[1]],
		# 3-линия
		[[1,1,1]],
		[[1],[1],[1]],
		# 4-линия
		[[1,1,1,1]],
		[[1],[1],[1],[1]],
		# 5-линия
		[[1,1,1,1,1]],
		[[1],[1],[1],[1],[1]],
		# Z\S-образная
		[
			[1,1,0],
			[0,1,1]
		],[
			[0,1,1],
			[1,1,0]
		],[
			[0,1],
			[1,1],
			[1,0],
		],[
			[1,0],
			[1,1],
			[0,1],
		],
		#Диагональный маленькие
		[
			[1, 0],
			[0, 1],
		],[
			[0, 1],
			[1, 0],
		],
]

var shape_sizes = []



@export var START_FILL_PROB: float = 0.125        # шанс занять клетку при новой игре (0..1)
@export var AVOID_FULL_LINES_ON_START: bool = true  # не допускать полных линий после генерации


# Константы
const BASE_SCREEN = Vector2(1080, 1920)
# Tilemap
const GRID_SIZE = 8
const CELL_SIZE = 120
@export var GRID_OFFSET = Vector2(60, 480)  # Центрируем для вертикального экрана
@export var USE_STRONG_TRIPLET := true # Игра выдаёт тройку так, что существует порядок, в котором можно поставить все три фигуры подряд с учётом очисток.
#@export var USE_TWO_THEN_ANY := false  # если true: 2 подряд + 3-я просто влезает
const GENERATOR_MAX_TRIES := 80

const SCORE_PER_TILE := 1                  # за каждый установленный квадратик фигуры
const SCORE_PER_FULL_LINE := GRID_SIZE     # за каждую собранную линию (строку или столбец)
const SCORE_MULTI_LINE_BONUS := GRID_SIZE  # доп. бонус за каждую линию сверх первой в одном ходе

@onready var fx_layer: Node2D = $Game/ClearFX

const CLEAR_DURATION := 0.125         # длительность сжатия каждого тайла
const CLEAR_EDGE_DELAY_MAX := 0.15   # максимальная задержка старта на краях



@onready var game: Node2D = $Game
# Map
@onready var board_tilemap: TileMapLayer = $Game/BoardTileMapLayer
@onready var preview_tilemap: TileMapLayer = $Game/PreviewTileMapLayer
@onready var preview_line_tilemap: TileMapLayer = $Game/PreviewLineTileMapLayer
# Other
@onready var camera: Camera2D = $Camera
# Figures
@onready var pieces_container: Node2D = $Game/PiecesContainer
@onready var piece_slot_1: Node2D = $Game/PiecesContainer/PieceSlot1
@onready var piece_slot_2: Node2D = $Game/PiecesContainer/PieceSlot2
@onready var piece_slot_3: Node2D = $Game/PiecesContainer/PieceSlot3
# UI
@onready var score_label: Label = $Game/Score/ScoreLabel
@onready var score_icon: Sprite2D = $Game/Score/Heart
@onready var best_score_label: Label = $Game/BestScore/BestScoreLabel
@onready var game_over_layer: Node2D = $Game/GameOver


var displayed_score: int = 0  # Отображаемый счет
var target_score: int = 0     # Целевой счет
var score_tween: Tween        # Твин для анимации счета
var heart_tween: Tween

# Переменные игры
var board_state: Array = []
var current_pieces: Array = []
var dragging_piece = null
var score: int = 0
var moves: int = 0
var step: int = 0
var combo: int = 0
var is_clear_line: bool = false
var can_place: bool = false
var is_clearing: bool = false

var game_scale: Vector2 = Vector2.ONE

var is_game_over: bool = false

var is_any_piece_dragging: bool = false

# ID тайлов
const EMPTY_TILE = -1
const FILLED_TILE = Vector2i(0, 0)
const PREVIEW_TILE = Vector2i(0, 0)
const TILE_COLORS = 5

var preview_lines_cells: Array = []  # Массив клеток, которые подсвечены как линии

var fps_tracker: FPSTracker

func rescale():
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
	$Camera.zoom = Vector2(zoom_factor, zoom_factor)
	#game.scale = game_scale
	#
	#var real_size: Vector2 = BASE_SCREEN * game_scale
	
	#offset.x = -(base_screen_size.x * (scale_factor - 1) * scale_factor / 2)
	#
	#var screen_aspect = screen_size.x / screen_size.y
	#var base_aspect = base_screen_size.x / base_screen_size.y
	#if screen_aspect > base_aspect * 0.95:
		#offset.y = -int(base_screen_size.y * (scale_factor - 1) * scale_factor / 2)
	#else:
		#offset.y = -int(base_screen_size.y * (scale_factor - 1))


func restart() -> void:	
	var screen_size = get_viewport().get_visible_rect().size
	PycoLog.log_event_by_type("game_over", 
		{
			"score": str(score), 
			"moves": str(moves),
			"steps": str(step),
			"fps": fps_tracker.get_session_stats(),
			"widht": str(screen_size.x),
			"height": str(screen_size.y)
		}
	)

	# 1) Сброс состояний/визуала
	is_game_over = false
	is_clearing = false
	dragging_piece = null
	
	game_over_layer.visible = false

	# Чистим превью (не скрываем навсегда, просто убираем хвосты)
	if preview_tilemap:
		preview_tilemap.clear()

	# Чистим слой эффектов
	if is_instance_valid(fx_layer):
		for n in fx_layer.get_children():
			n.queue_free()

	# Сбрасываем поле
	board_tilemap.clear()
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			board_state[y][x] = false

	# Удаляем старые фигуры
	if current_pieces:
		for p in current_pieces:
			if is_instance_valid(p):
				p.queue_free()
		current_pieces.clear()

	# 2) Сброс метрик
	score = 0
	displayed_score = 0  # Добавь эту строку
	target_score = 0     # Добавь эту строку
	moves = 0
	step = 0
	combo = 0
	
	# Останавливаем анимации
	if score_tween:
		score_tween.kill()
	if heart_tween:
		heart_tween.kill()
	# если есть UI-метки — обнови тут:
	# update_display()

	# 3) Начальная генерация случайных занятых клеток
	_seed_board_random(START_FILL_PROB, AVOID_FULL_LINES_ON_START)

	# 4) Новая раздача фигур
	spawn_new_pieces()
	update_display()

func _seed_board_random(prob: float, avoid_full_lines: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var c = int(rng.randi_range(0, 5))

	# Заполняем с шансом prob
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			if rng.randf() < prob:
				board_state[y][x] = true
				board_tilemap.set_cell(Vector2i(x, y), 0, Vector2i(c, 0))

	# По желанию — гарантируем, что нет полных строк/столбцов
	if avoid_full_lines:
		_remove_full_lines_in_seed(rng)

func _remove_full_lines_in_seed(rng: RandomNumberGenerator) -> void:
	# строки
	for y in range(GRID_SIZE):
		var full := true
		for x in range(GRID_SIZE):
			if not board_state[y][x]:
				full = false
				break
		if full:
			var rx := rng.randi_range(0, GRID_SIZE - 1)
			board_state[y][rx] = false
			board_tilemap.erase_cell(Vector2i(rx, y))

	# столбцы (повторно проверяем после фикса строк)
	for x in range(GRID_SIZE):
		var full := true
		for y in range(GRID_SIZE):
			if not board_state[y][x]:
				full = false
				break
		if full:
			var ry := rng.randi_range(0, GRID_SIZE - 1)
			board_state[ry][x] = false
			board_tilemap.erase_cell(Vector2i(x, ry))

func _random_atlas_coords(rng: RandomNumberGenerator) -> Vector2i:
	var tileset := board_tilemap.tile_set
	if tileset:
		var src := tileset.get_source(0)
		var atlas_src: TileSetAtlasSource = src as TileSetAtlasSource
		if atlas_src:
			var count := atlas_src.get_tiles_count()
			if count > 0:
				var idx := rng.randi_range(0, count - 1)
				return atlas_src.get_tile_id(idx)  # это и есть atlas_coords
	return Vector2i.ZERO


func _notification(what):
	"""Обработка системных уведомлений"""
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Engine.max_fps = 5
		get_tree().paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		Engine.max_fps = 120
		get_tree().paused = false
		
func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 120

	fps_tracker = FPSTracker.new()
	add_child(fps_tracker)
	rescale()
	calculate_shape_sizes()
	
	# Инициализация доски
	board_state.resize(GRID_SIZE)
	for i in range(GRID_SIZE):
		board_state[i] = []
		board_state[i].resize(GRID_SIZE)
		for j in range(GRID_SIZE):
			board_state[i][j] = false
	
	# Настройка TileMapLayer
	preview_tilemap.modulate.a = 0.5
	
	# Изначально отключаем обработку ввода для перезапуска
	set_process_input(false)
	
	# Создание начальных фигур
	spawn_new_pieces()
	update_display()
	restart()

func update_display():
	if SaveSystem.data.best_score < score:
		SaveSystem.data.best_score = score
		SaveSystem.save_data()
	
	# Анимированный набор очков
	target_score = score
	animate_score_change()
	
	best_score_label.text = str(SaveSystem.data.best_score)
	
	if combo > 1:
		score_icon.visible = true
		animate_heart_beat()
	else:
		score_icon.visible = false
		stop_heart_animation()

func animate_score_change():
	# Останавливаем предыдущую анимацию если она есть
	if score_tween:
		score_tween.kill()
	
	# Создаем новый твин
	score_tween = get_tree().create_tween()
	
	# Длительность анимации зависит от разности очков
	var score_diff = target_score - displayed_score
	var duration = min(1.0, max(0.3, score_diff * 0.001)) # От 0.3 до 1 секунды
	
	# Анимируем счет
	score_tween.tween_method(update_score_display, displayed_score, target_score, duration)
	score_tween.set_trans(Tween.TRANS_QUART)
	score_tween.set_ease(Tween.EASE_OUT)

func update_score_display(value: int):
	displayed_score = value
	score_label.text = str(displayed_score)

func animate_heart_beat():
	# Останавливаем предыдущую анимацию
	if heart_tween:
		heart_tween.kill()
	
	# Создаем новый твин для сердца
	heart_tween = get_tree().create_tween()
	heart_tween.set_loops() # Бесконечный цикл
	
	# Анимация биения: увеличение -> уменьшение
	heart_tween.tween_property(score_icon, "scale", Vector2(1.25, 1.25), 0.4)
	heart_tween.tween_property(score_icon, "scale", Vector2(1.0, 1.0), 0.4)
	
	heart_tween.set_trans(Tween.TRANS_SINE)
	heart_tween.set_ease(Tween.EASE_IN_OUT)

func stop_heart_animation():
	if heart_tween:
		heart_tween.kill()
	# Возвращаем нормальный размер
	score_icon.scale = Vector2(1.0, 1.0)

func spawn_new_pieces():
	is_any_piece_dragging = false
	dragging_piece = null
	
	# Удаляем старые фигуры
	for piece in current_pieces:
		if piece != null and is_instance_valid(piece):
			piece.queue_free()
	current_pieces.clear()
	
	# Слоты для размещения фигур на панели
	var slots = [piece_slot_1, piece_slot_2, piece_slot_3]
	
	# Подбираем тройку фигур с гарантией
	var shapes_to_spawn: Array = _generate_triplet_with_guarantee()
	
	# Создаём фигуры
	for i in range(3):
		var piece = preload("res://scenes/Piece.tscn").instantiate()
		slots[i].add_child(piece)
		#piece.set_position(Vector2(-50, -50))
		piece.connect("piece_picked", _on_piece_picked)
		piece.connect("piece_dropped", _on_piece_dropped)
		piece.color = randi() % TILE_COLORS
		piece.set_shape(shapes_to_spawn[i])
		current_pieces.append(piece)



func calculate_shape_sizes():
	shape_sizes.clear()
	for shape in shapes:
		var size = 0
		for row in shape:
			for cell in row:
				if cell == 1:
					size += 1
		shape_sizes.append(size)

# Улучшенная функция get_random_shape
func get_random_shape() -> Array:
	# Подсчитываем свободные клетки
	var free_cells = 0
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			if not board_state[y][x]:
				free_cells += 1
	
	# Создаем массив доступных фигур (которые поместятся)
	var available_shapes = []
	var weights = []
	
	for i in range(shapes.size()):
		var shape_size = shape_sizes[i]
		
		# Проверяем, поместится ли фигура
		if shape_size <= free_cells:
			available_shapes.append(i)
			
			# Рассчитываем вес фигуры в зависимости от свободного места
			var weight = calculate_shape_weight(shape_size, free_cells)
			weights.append(weight)
	
	# Если нет доступных фигур, возвращаем самую маленькую
	if available_shapes.is_empty():
		return [[1]]  # Одиночный блок как последний шанс
	
	# Выбираем фигуру с учетом весов
	var selected_index = weighted_random_choice(available_shapes, weights)
	return shapes[selected_index]

# Рассчитывает вес фигуры в зависимости от размера и свободного места
# Рассчитывает вес фигуры в зависимости от размера и свободного места
func calculate_shape_weight(shape_size: int, free_cells: int) -> float:
	var fill_ratio = 1.0 - (float(free_cells) / float(GRID_SIZE * GRID_SIZE))
	
	# Базовый вес
	var weight = 1.0
	
	# Чем больше заполнено поле, тем меньше вес для больших фигур
	if shape_size >= 9:  # Большие фигуры (3x3 и больше)
		# Более плавное снижение веса, чтобы 3x3 все еще появлялись
		weight = max(0.3, 1.5 - fill_ratio * 2.0)  # Высокий стартовый вес, плавное снижение
	elif shape_size >= 6:  # Средние фигуры
		weight = max(0.4, 1.2 - fill_ratio * 1.8)
	elif shape_size >= 4:  # Небольшие фигуры
		weight = max(0.6, 1.0 - fill_ratio * 1.0)
	elif shape_size >= 2:  # Маленькие фигуры (2-3 блока)
		weight = 0.1 + fill_ratio * 0.4  # Низкий базовый вес, растет при заполнении
	else:  # Одиночные блоки
		weight = 0.05 + fill_ratio * 0.6  # Очень низкий базовый вес
	
	# Бонус для маленьких фигур только при критическом заполнении
	if fill_ratio > 0.85 and shape_size <= 2:
		weight *= 3.0  # Увеличиваем только при очень заполненном поле
	
	# Дополнительный бонус для больших фигур в начале игры
	if fill_ratio < 0.3 and shape_size >= 9:
		weight *= 1.5  # Еще больше шансов для 3x3 в начале
	
	return weight

# Выбирает случайный элемент с учетом весов
func weighted_random_choice(items: Array, weights: Array) -> int:
	var total_weight = 0.0
	for weight in weights:
		total_weight += weight
	
	var random_value = randf() * total_weight
	var current_weight = 0.0
	
	for i in range(items.size()):
		current_weight += weights[i]
		if random_value <= current_weight:
			return items[i]
	
	# Fallback на последний элемент
	return items[items.size() - 1]

func old_get_random_shape() -> Array:
	# Подсчитываем заполненность доски
	var filled_cells = 0
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			if board_state[y][x]:
				filled_cells += 1
	
	var fill_percentage = float(filled_cells) / float(GRID_SIZE * GRID_SIZE)
	
	# Если доска заполнена больше чем на 70%, даем более простые фигуры
	if fill_percentage > 0.7:
		var simple_shapes = [
			[[1]],  # Одиночный блок
			[[1,1]],  # Линия из 2
			[[1],[1]],  # Вертикальная линия из 2
			[[1,1],[1,0]],  # Маленький угол
			[[1,1],[1,1]],  # Квадрат 2x2
			[[1,1,1]],  # Линия из 3
			[
				[1, 0],
				[0, 1],
			],
			[
				[0, 1],
				[1, 0],
			],
		]
		return simple_shapes[randi() % simple_shapes.size()]
	
	return shapes[randi() % shapes.size()]

func _on_piece_picked(piece: Piece):
	if is_any_piece_dragging or is_clearing or is_game_over:
		piece.return_to_origin()  # Новый метод для отмены начатого перетаскивания
		return

	is_any_piece_dragging = true
	dragging_piece = piece
	piece.shadow_tilemap.visible = false

func _on_piece_dropped(piece):
	if is_clearing or is_game_over:
		piece.return_to_origin()
		is_any_piece_dragging = false
		dragging_piece = null
		return
		
	if dragging_piece == piece:
		is_any_piece_dragging = false  
		
		# Восстанавливаем прозрачность
		piece.modulate.a = 1.0
		
		# Получаем позицию для размещения (левый верхний угол фигуры на сетке)
		var grid_pos = world_to_grid(piece.global_position)
		
		if can_place_piece(piece, grid_pos):
			# 1) Остановить любые обновления превью от этой фигуры СРАЗУ
			#    (чтобы не рисовало «нельзя поставить» поверх анимации)
			dragging_piece = null
			if preview_tilemap:
				preview_tilemap.clear()   # просто чистим клетки, не скрываем слой

			# Вдобавок, если у фигуры есть внутренний «призрак» — выключим его
			if "freeze_after_commit" in piece:
				piece.freeze_after_commit()
			elif "stop_preview_visuals" in piece:
				piece.stop_preview_visuals()
			else:
				# на всякий случай уберём полупрозрачность
				if piece is CanvasItem:
					piece.modulate.a = 1.0

			# 2) Коммитим фигуру на поле
			var placed := place_piece(piece, grid_pos)

			# 3) Удаляем узел фигуры сразу, чтобы он точно не слал никаких сигналов/отрисовки
			if current_pieces.has(piece):
				current_pieces.erase(piece)
			if is_instance_valid(piece):
				# На всякий случай отцепим сигналы от игры, если были TODO: think
				#if piece.is_connected("drag_moved", self, "_on_piece_drag_moved"):
					#piece.disconnect("drag_moved", self, "_on_piece_drag_moved")
				#if piece.is_connected("drag_ended", self, "_on_piece_dropped"):
					#piece.disconnect("drag_ended", self, "_on_piece_dropped")
				piece.queue_free()

			# 4) Линии + анимация
			var lines_cleared := await check_lines()

			# 5) Счёт
			var points := placed * SCORE_PER_TILE
			if lines_cleared > 0:
				is_clear_line = true
				for i in range(lines_cleared):
					points += lines_cleared * SCORE_PER_FULL_LINE * combo
					combo += 1
			score += points

			if current_pieces.is_empty():
				spawn_new_pieces()
				step += 1
				if not is_clear_line:
					combo = 1
				is_clear_line = false
			elif not can_any_piece_be_placed():
				game_over()
			moves += 1
		else:
			# Неудачный дроп — чистим превью и возвращаем
			if preview_tilemap:
				preview_tilemap.clear()
			piece.return_to_origin()

		
		dragging_piece = null
		clear_preview()
	update_display()

func _process(_delta):
	if dragging_piece != null:
		update_preview()
		# Меняем прозрачность фигуры в зависимости от возможности размещения
		#if can_place:
			#dragging_piece.modulate.a = 1.0
		#else:
			#dragging_piece.modulate.a = 0.5

#func world_to_grid(world_pos: Vector2) -> Vector2i:
	#var local_pos = world_pos - GRID_OFFSET * game.scale
	#var raw_grid_x = local_pos.x / (CELL_SIZE * game.scale.x)
	#var raw_grid_y = local_pos.y / (CELL_SIZE * game.scale.y)
	#
	## Базовая позиция (как было раньше)
	#var base_grid_pos = Vector2i(int(raw_grid_x), int(raw_grid_y))
	#
	## Если нет активной фигуры для перетаскивания, возвращаем базовую позицию
	#if dragging_piece == null:
		#return base_grid_pos
	#
	## Ищем ближайшую валидную позицию в радиусе 1 клетки
	#var snap_radius = 1
	#var best_pos = base_grid_pos
	#var best_distance = INF
	#
	## Проверяем позицию в радиусе snap_radius
	#for dy in range(-snap_radius, snap_radius + 1):
		#for dx in range(-snap_radius, snap_radius + 1):
			#var test_pos = base_grid_pos + Vector2i(dx, dy)
			#
			## Проверяем, можно ли поставить фигуру в эту позицию
			#if can_place_piece_simple(dragging_piece, test_pos):
				## Вычисляем расстояние от исходной позиции
				#var distance = Vector2(dx, dy).length()
				#
				## Если эта позиция ближе, выбираем её
				#if distance < best_distance:
					#best_distance = distance
					#best_pos = test_pos
	#
	#return best_pos

func world_to_grid(world_pos: Vector2) -> Vector2i:
	var local_pos = world_pos - GRID_OFFSET * game.scale
	var raw_grid_x = local_pos.x / (CELL_SIZE * game.scale.x)
	var raw_grid_y = local_pos.y / (CELL_SIZE * game.scale.y)
	
	# Просто округляем до ближайшей клетки без агрессивного магнитного притягивания
	var grid_pos = Vector2i(round(raw_grid_x), round(raw_grid_y))
	
	# Если есть активная фигура и позиция невалидна, ищем ближайшую валидную
	if dragging_piece != null and not can_place_piece_simple(dragging_piece, grid_pos):
		# Проверяем только непосредственных соседей (не дальше)
		var neighbors = [
			Vector2i(0, 0),   # сама позиция
			Vector2i(-1, 0),  # слева
			Vector2i(1, 0),   # справа
			Vector2i(0, -1),  # сверху
			Vector2i(0, 1),   # снизу
		]
		
		for offset in neighbors:
			var test_pos = grid_pos + offset
			if can_place_piece_simple(dragging_piece, test_pos):
				return test_pos
	
	return grid_pos

func grid_to_world(grid_pos: Vector2i) -> Vector2:
	return Vector2(grid_pos.x * CELL_SIZE * game.scale.x, grid_pos.y * CELL_SIZE * game.scale.y) + GRID_OFFSET * game.scale

func can_place_piece_simple(piece, grid_pos: Vector2i) -> bool:
	if piece == null:
		return false
		
	var shape = piece.shape
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				var check_x = grid_pos.x + x
				var check_y = grid_pos.y + y
				
				# Проверка границ
				if check_x < 0 or check_x >= GRID_SIZE or check_y < 0 or check_y >= GRID_SIZE:
					return false
				
				# Проверка занятости клетки
				if board_state[check_y][check_x]:
					return false
	return true

func can_place_piece(piece, grid_pos: Vector2i) -> bool:
	clear_preview() 
	
	var shape = piece.shape
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				var check_x = grid_pos.x + x
				var check_y = grid_pos.y + y
				
				# Проверка границ
				if check_x < 0 or check_x >= GRID_SIZE or check_y < 0 or check_y >= GRID_SIZE:
					return false
				
				# Проверка занятости клетки
				if board_state[check_y][check_x]:
					return false
	return true

func place_piece(piece, grid_pos: Vector2i) -> int:
	var placed := 0
	var shape = piece.shape
	var color = piece.color
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				board_state[grid_pos.y + y][grid_pos.x + x] = true
				board_tilemap.set_cell(Vector2i(grid_pos.x + x, grid_pos.y + y), 0, Vector2i(color, 0))
				placed += 1
	return placed

func update_preview():
	clear_preview()
	if dragging_piece == null:
		return
	
	# Позиция фигуры на сетке
	var grid_pos = world_to_grid(dragging_piece.global_position)
	can_place = can_place_piece(dragging_piece, grid_pos)
	
	# Показываем preview только если можно поставить
	if can_place:
		var shape = dragging_piece.shape
		var color = dragging_piece.color
		
		# Рисуем preview фигуры
		for y in range(shape.size()):
			for x in range(shape[y].size()):
				if shape[y][x] == 1:
					var preview_pos = Vector2i(grid_pos.x + x, grid_pos.y + y)
					if preview_pos.x >= 0 and preview_pos.x < GRID_SIZE and preview_pos.y >= 0 and preview_pos.y < GRID_SIZE:
						preview_tilemap.set_cell(preview_pos, 0, Vector2i(color, 0))
		
		# Показываем preview линий
		show_lines_preview(dragging_piece, grid_pos)

func clear_preview():
	preview_tilemap.clear()
	preview_line_tilemap.clear()
	preview_lines_cells.clear()
	
func show_lines_preview(piece: Piece, grid_pos: Vector2i):
	# Создаем временное состояние доски с размещенной фигурой
	var temp_board = _clone_board_state(board_state)
	var shape = piece.shape
	var piece_color = piece.color
	
	# Размещаем фигуру на временной доске
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				var px = grid_pos.x + x
				var py = grid_pos.y + y
				if px >= 0 and px < GRID_SIZE and py >= 0 and py < GRID_SIZE:
					temp_board[py][px] = true
	
	# Находим полные линии
	var rows_to_clear: Array[int] = []
	var cols_to_clear: Array[int] = []
	
	# Проверяем горизонтальные линии
	for y in range(GRID_SIZE):
		var full = true
		for x in range(GRID_SIZE):
			if not temp_board[y][x]:
				full = false
				break
		if full:
			rows_to_clear.append(y)
	
	# Проверяем вертикальные линии
	for x in range(GRID_SIZE):
		var full = true
		for y in range(GRID_SIZE):
			if not temp_board[y][x]:
				full = false
				break
		if full:
			cols_to_clear.append(x)
	
	# Подсвечиваем клетки линий
	preview_lines_cells.clear()
	for y in rows_to_clear:
		for x in range(GRID_SIZE):
			var cell_pos = Vector2i(x, y)
			if not preview_lines_cells.has(cell_pos):
				preview_lines_cells.append(cell_pos)
				# Рисуем подсветку поверх существующего тайла
				preview_line_tilemap.set_cell(cell_pos, 0, Vector2i(piece_color, 0))
	
	for x in cols_to_clear:
		for y in range(GRID_SIZE):
			var cell_pos = Vector2i(x, y)
			if not preview_lines_cells.has(cell_pos):
				preview_lines_cells.append(cell_pos)
				# Рисуем подсветку поверх существующего тайла
				preview_line_tilemap.set_cell(cell_pos, 0, Vector2i(piece_color, 0))
	
func check_lines() -> int:
	var rows_to_clear: Array[int] = []
	var cols_to_clear: Array[int] = []
	
	# Горизонтали
	for y in range(GRID_SIZE):
		var full := true
		for x in range(GRID_SIZE):
			if not board_state[y][x]:
				full = false
				break
		if full:
			rows_to_clear.append(y)
	
	# Вертикали
	for x in range(GRID_SIZE):
		var full := true
		for y in range(GRID_SIZE):
			if not board_state[y][x]:
				full = false
				break
		if full:
			cols_to_clear.append(x)
	
	if rows_to_clear.is_empty() and cols_to_clear.is_empty():
		return 0
	
	# Запускаем анимацию исчезновения
	await animate_line_clear(rows_to_clear, cols_to_clear)
	
	# Очищаем клетки (и состояние)
	var to_clear := {}
	for y in rows_to_clear:
		for x in range(GRID_SIZE):
			to_clear[Vector2i(x, y)] = true
	for x in cols_to_clear:
		for y in range(GRID_SIZE):
			to_clear[Vector2i(x, y)] = true
	
	for cell: Vector2i in to_clear.keys():
		board_tilemap.erase_cell(cell)
		board_state[cell.y][cell.x] = false
	
	return rows_to_clear.size() + cols_to_clear.size()

func animate_line_clear(rows: Array[int], cols: Array[int]) -> void:
	is_clearing = true
	
	# Блокируем все фигуры на время анимации
	for piece in current_pieces:
		if piece != null and is_instance_valid(piece):
			piece.set_process_input(false)
	
	# Собираем список всех ячеек, которые будем анимировать (без дублей).
	var cells := {}
	for y in rows:
		for x in range(GRID_SIZE):
			cells[Vector2i(x, y)] = true
	for x in cols:
		for y in range(GRID_SIZE):
			cells[Vector2i(x, y)] = true
	
	# Для красивого эффекта делаем так:
	# - предварительно создаём спрайт поверх каждой клетки (копия тайла),
	# - очищаем сам тайл на карте, чтобы он не мешал,
	# - твином уменьшаем спрайт до 0 за 1 секунду,
	# - старт твин-анимации зависит от расстояния до центра линии (ближе к центру — раньше).
	
	# Считаем веса "близости к центру" для каждой клетки:
	var center := (GRID_SIZE - 1) / 2.0
	var per_cell_delay := {} # Vector2i -> float
	var max_delay := 0.0
	
	for cell: Vector2i in cells.keys():
		var dist_weights := []
		if rows.has(cell.y):
			# расстояние до центра строки по X
			var dx: float = absf(cell.x - center) / center
			dist_weights.append(dx)
		if cols.has(cell.x):
			# расстояние до центра столбца по Y
			var dy: float = absf(cell.y - center) / center
			dist_weights.append(dy)
		
		# Берём минимальный вес (в массиве 0..2 значений)
		var w: float = 0.0
		if dist_weights.size() == 1:
			w = dist_weights[0]
		elif dist_weights.size() >= 2:
			w = min(dist_weights[0], dist_weights[1])

		# Превращаем вес в задержку старта (0.0 в центре → 0.35 на краях, можно менять)
		var delay: float = w * CLEAR_EDGE_DELAY_MAX
		per_cell_delay[cell] = delay
		if delay > max_delay:
			max_delay = delay
	
	# Создаём оверлей-спрайты
	var sprites := []
	for cell: Vector2i in cells.keys():
		var spr := _make_cell_sprite(cell)
		if spr:
			sprites.append(spr)
	
	# Удаляем исходные тайлы сразу, чтобы видно было только спрайт-оверлей
	for cell: Vector2i in cells.keys():
		board_tilemap.erase_cell(cell)
	
	# Запускаем твины
	for spr: Sprite2D in sprites:
		var cell := spr.get_meta("cell") as Vector2i
		var t := get_tree().create_tween()
		t.tween_property(spr, "scale", Vector2.ZERO, CLEAR_DURATION).set_delay(per_cell_delay[cell]).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	# Ждём, пока закончатся самые "долгие" (с учётом задержки) твины
	await get_tree().create_timer(max_delay + CLEAR_DURATION).timeout
	
	# Чистим спрайты
	for spr: Sprite2D in sprites:
		if is_instance_valid(spr):
			spr.queue_free()
	
	is_clearing = false
	
	# Разблокируем фигуры после анимации
	for piece in current_pieces:
		if piece != null and is_instance_valid(piece):
			piece.set_process_input(true)

func _cell_global_center(cell: Vector2i) -> Vector2:
	# Центр клетки в глобальных координатах
	var local := board_tilemap.map_to_local(cell)
	return board_tilemap.to_global(local)

func _make_cell_sprite(cell: Vector2i) -> Sprite2D:
	var source_id: int = board_tilemap.get_cell_source_id(cell)
	if source_id == -1:
		return null

	var atlas_coords: Vector2i = board_tilemap.get_cell_atlas_coords(cell)
	var tileset := board_tilemap.tile_set
	if tileset == null:
		return null

	var src := tileset.get_source(source_id)
	if src == null:
		return null

	var atlas_src: TileSetAtlasSource = src as TileSetAtlasSource
	if atlas_src == null:
		return null

	var region: Rect2i = atlas_src.get_tile_texture_region(atlas_coords)
	var texture: Texture2D = atlas_src.get_texture()
	if texture == null:
		return null

	var spr: Sprite2D = Sprite2D.new()
	spr.texture = texture
	spr.region_enabled = true
	# конвертируем в float-координаты, чтобы не было претензий типизатора
	spr.region_rect = Rect2(Vector2(region.position), Vector2(region.size))
	spr.centered = true
	spr.scale = Vector2.ONE
	spr.global_position = _cell_global_center(cell)
	spr.set_meta("cell", cell)

	fx_layer.add_child(spr)
	return spr



func can_any_piece_be_placed() -> bool:
	for piece in current_pieces:
		if piece == null or not is_instance_valid(piece):
			continue
		
		# Проверяем все возможные позиции на доске
		for y in range(GRID_SIZE):
			for x in range(GRID_SIZE):
				if can_place_piece(piece, Vector2i(x, y)):
					return true
	return false

func can_shape_be_placed(shape: Array) -> bool:
	# Проверяем, можно ли разместить данную форму где-либо на доске
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			if can_place_shape_at(shape, Vector2i(x, y)):
				return true
	return false

func can_place_shape_at(shape: Array, grid_pos: Vector2i) -> bool:
	# Проверяет, можно ли разместить форму в конкретной позиции
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				var check_x = grid_pos.x + x
				var check_y = grid_pos.y + y
				
				# Проверка границ
				if check_x < 0 or check_x >= GRID_SIZE or check_y < 0 or check_y >= GRID_SIZE:
					return false
				
				# Проверка занятости клетки
				if board_state[check_y][check_x]:
					return false
	return true

func get_guaranteed_placeable_shapes() -> Array:
	# Возвращает массив форм, которые гарантированно можно разместить на доске
	var placeable_shapes = []
	var all_possible_shapes = [
		[[1]],  # Одиночный блок - почти всегда можно разместить
		[[1,1]],  # Горизонтальная линия из 2
		[[1],[1]],  # Вертикальная линия из 2
		[[1,1],[1,1]],  # Квадрат 2x2
		[[1,1,1],[1,1,1],[1,1,1]],  # Квадрат 3x3
		[[1,1,1]],  # Горизонтальная линия из 3
		[[1],[1],[1]],  # Вертикальная линия из 3
		[[1,1,1,1]],  # Линия из 4
		[[1],[1],[1],[1]],  # Вертикальная линия из 4
		[
			[1,1],
			[1,0]
		],  # Маленький угол
		[
			[1,0],
			[1,1]
		],  # Маленький угол (зеркальный)
		[
			[0,1],
			[1,1]
		],  # Маленький угол
		[
			[1,1],
			[0,1]
		],  # Маленький угол (зеркальный)
		[
			[1,0],
			[0,1]
		],
		[
			[0,1],
			[1,0]
		],
	]
	
	# Проверяем каждую форму
	for shape in all_possible_shapes:
		if can_shape_be_placed(shape):
			placeable_shapes.append(shape)
	
	# Если есть хотя бы одиночный блок - добавляем его первым
	if placeable_shapes.size() > 0 and placeable_shapes[0] == [[1]]:
		# Перемещаем одиночный блок в начало для гарантии
		placeable_shapes.push_front(placeable_shapes.pop_at(0))
	
	return placeable_shapes

func game_over():
	# Блокируем взаимодействие с фигурами
	for piece in current_pieces:
		if piece != null and is_instance_valid(piece):
			piece.set_process_input(false)
	is_game_over = true
	game_over_layer.visible = true
	# Перезапуск по клику
	await get_tree().create_timer(1.0).timeout
	set_process_input(true)

func _input(event):
	# Обработка перезапуска игры
	if is_game_over and event is InputEventMouseButton and event.pressed:
		restart()
		#if has_node("Label"):  # Если есть game over label
			


func _on_restart_button_pressed() -> void:
	restart()

# === Генерация тройки фигур с гарантией ===

func _clone_board_state(bs := board_state) -> Array:
	var clone := []
	for y in range(GRID_SIZE):
		clone.append(bs[y].duplicate())
	return clone

func _can_place_shape_at_on(bs: Array, shape: Array, grid_pos: Vector2i) -> bool:
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				var px := grid_pos.x + x
				var py := grid_pos.y + y
				if px < 0 or px >= GRID_SIZE or py < 0 or py >= GRID_SIZE:
					return false
				if bs[py][px]:
					return false
	return true

func _apply_shape_on(bs: Array, shape: Array, grid_pos: Vector2i) -> Array:
	var nb := _clone_board_state(bs)
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				var px := grid_pos.x + x
				var py := grid_pos.y + y
				nb[py][px] = true
	return nb

func _simulate_clear_lines_on(bs: Array) -> Array:
	var nb := _clone_board_state(bs)
	# Строки
	for y in range(GRID_SIZE):
		var full := true
		for x in range(GRID_SIZE):
			if not nb[y][x]:
				full = false
				break
		if full:
			for x in range(GRID_SIZE):
				nb[y][x] = false
	# Столбцы
	for x in range(GRID_SIZE):
		var full := true
		for y in range(GRID_SIZE):
			if not nb[y][x]:
				full = false
				break
		if full:
			for y in range(GRID_SIZE):
				nb[y][x] = false
	return nb

func _enumerate_positions_on(bs: Array, shape: Array) -> Array:
	var positions := []
	for gy in range(GRID_SIZE):
		for gx in range(GRID_SIZE):
			if gx + shape[0].size() > GRID_SIZE or gy + shape.size() > GRID_SIZE:
				continue
			var gp := Vector2i(gx, gy)
			if _can_place_shape_at_on(bs, shape, gp):
				positions.append(gp)
	return positions

func _triplet_feasible_strong(bs: Array, shapes: Array) -> bool:
	var permuts := [
		[shapes[0], shapes[1], shapes[2]],
		[shapes[0], shapes[2], shapes[1]],
		[shapes[1], shapes[0], shapes[2]],
		[shapes[1], shapes[2], shapes[0]],
		[shapes[2], shapes[0], shapes[1]],
		[shapes[2], shapes[1], shapes[0]],
	]
	for order in permuts:
		if _dfs_triplet(bs, order, 0):
			return true
	return false

func _dfs_triplet(bs: Array, order: Array, i: int) -> bool:
	if i == order.size():
		return true
	var positions := _enumerate_positions_on(bs, order[i])
	for gp in positions:
		var nb := _apply_shape_on(bs, order[i], gp)
		nb = _simulate_clear_lines_on(nb)
		if _dfs_triplet(nb, order, i + 1):
			return true
	return false

func _any_fits_current_board(shapes: Array) -> bool:
	for shape in shapes:
		if can_shape_be_placed(shape):
			return true
	return false

func _generate_triplet_with_guarantee() -> Array:
	var tries := 0
	while tries < GENERATOR_MAX_TRIES:
		var candidate := []
		candidate.append(get_random_shape())
		candidate.append(get_random_shape())
		candidate.append(get_random_shape())
		if USE_STRONG_TRIPLET:
			if _triplet_feasible_strong(board_state, candidate):
				return candidate
		else:
			if _any_fits_current_board(candidate):
				return candidate
		tries += 1
	# Фолбэк
	var easy := get_guaranteed_placeable_shapes()
	if easy.size() >= 1:
		var triplet := []
		triplet.append(easy[0])
		if easy.size() > 1:
			triplet.append(easy[1])
		else:
			triplet.append([[1]])
		triplet.append(get_random_shape())
		return triplet
	return [[[1]], [[1,1]], get_random_shape()]

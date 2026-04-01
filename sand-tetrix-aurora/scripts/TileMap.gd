extends TileMapLayer
class_name SandTetrix

# ============================================
# ПЕСОЧНЫЙ ТЕТРИС - ОПТИМИЗИРОВАННАЯ ВЕРСИЯ
# ============================================

@onready var piece_scene = preload("res://scenes/piece.tscn")
@onready var nextFigureTileMap: TileMapLayer = $NextFigureTileMap
@export var previewTileMap: TileMapLayer

# Границы поля
const LOWER_BOUNDS = Vector2i(-40, -58)
const UPPER_BOUNDS = Vector2i(39, 83)
const GAMEOVER_LINE = 16

# Размеры поля
var width: int
var height: int
var entry_point: Vector2i

# Текущая фигура
var current_piece: Piece

# Генератор фигур
var piece_generator: PieceGenerator = PieceGenerator.new()

# Состояние игры
var is_game_over: bool = false
var game_over_check_cooldown: float = 0.0
@onready var game_over_screen: Node2D = $GameOver

# Сигналы
signal lines_cleared(amount: int)
signal area_cleared(size: int, color: int)

# ============================================
# ОПТИМИЗАЦИЯ 1: ИСПОЛЬЗУЕМ PackedInt32Array
# ============================================
# PackedInt32Array в ~2-3 раза быстрее чем обычные Array для числовых данных!
var grid_types: PackedInt32Array      # 0=пусто, 1=фигура, 2=песок  
var grid_colors: PackedInt32Array     # Цвет клетки
var grid_alternatives: PackedInt32Array # Альтернативные тайлы

# Эти флаги используются ТОЛЬКО для симуляции песка
var grid_updated: PackedByteArray     # Флаги обновления (PackedByteArray быстрее для bool)
var grid_visited: PackedByteArray     # Для поиска областей
var grid_directions: PackedInt32Array # Направления падения песка

# ============================================
# ПЕСОЧНАЯ ФИЗИКА
# ============================================

var sand_steps_per_second: int = 16
var sand_time_acc: float = 0.0
@export_range(0.0, 0.9, 0.05) var sand_stickiness: float = 0.1

# ОПТИМИЗАЦИЯ 2: Используем PackedVector2Array вместо Dictionary
# Dictionary медленный при большом количестве операций
var dirty_cells_array: PackedVector2Array = PackedVector2Array()
var dirty_cells_count: int = 0

# Активная зона
var min_active_y: int = 999999
var max_active_y: int = -1

# Проверка областей
var area_check_cooldown: float = 0.0
var is_clearing_areas: bool = false

var highlight_particles: Array = []
var is_sand_simulation_paused: bool = false  

# ============================================
# ИНИЦИАЛИЗАЦИЯ
# ============================================

func _ready():
	randomize()
	
	width = UPPER_BOUNDS.x - LOWER_BOUNDS.x + 1
	height = UPPER_BOUNDS.y - LOWER_BOUNDS.y + 1
	entry_point = Vector2i(LOWER_BOUNDS.x + width / 2, LOWER_BOUNDS.y)
	
	_init_grid()
	piece_generator.initialize()
	spawn_piece()

func _init_grid():
	"""Создает пустое игровое поле с оптимизированными массивами"""
	var total_size = width * height
	
	# PackedInt32Array быстрее обычных Array!
	grid_types = PackedInt32Array()
	grid_types.resize(total_size)
	grid_types.fill(0)
	
	grid_colors = PackedInt32Array()
	grid_colors.resize(total_size)
	grid_colors.fill(-1)
	
	grid_alternatives = PackedInt32Array()
	grid_alternatives.resize(total_size)
	grid_alternatives.fill(0)
	
	# PackedByteArray для boolean флагов - еще быстрее!
	grid_updated = PackedByteArray()
	grid_updated.resize(total_size)
	grid_updated.fill(0)
	
	grid_visited = PackedByteArray()
	grid_visited.resize(total_size)
	grid_visited.fill(0)
	
	grid_directions = PackedInt32Array()
	grid_directions.resize(total_size)
	grid_directions.fill(0)
	
	# Предварительно выделяем память для dirty_cells
	dirty_cells_array.resize(1000)  # Разумный начальный размер
	dirty_cells_count = 0

# ============================================
# ОСНОВНОЙ ИГРОВОЙ ЦИКЛ
# ============================================

@warning_ignore("integer_division")
func _get_index(x: int, y: int) -> int:
	"""Преобразует координаты в индекс - INLINE для скорости"""
	return y * width + x

func _process(delta: float):
	if is_game_over:
		return
	
	# Симуляция песка
	sand_time_acc += delta
	var step_dt = 1.0 / sand_steps_per_second
	
	while sand_time_acc >= step_dt:
		_step_sand_simulation()
		sand_time_acc -= step_dt
	
	# Проверка GameOver
	game_over_check_cooldown -= delta
	if game_over_check_cooldown <= 0:
		_check_game_over_line()
		game_over_check_cooldown = 1.0
	
	# Проверка связных областей
	if not is_clearing_areas:
		area_check_cooldown -= delta
		if area_check_cooldown <= 0:
			_check_for_connected_areas()
			area_check_cooldown = 1.0
	
	# Рендерим изменения
	if dirty_cells_count > 0:
		_render_dirty_cells()

# ============================================
# GAMEOVER ПРОВЕРКА
# ============================================

func _check_game_over_line():
	"""Проверяет есть ли песок выше линии GameOver"""
	for y in range(min(GAMEOVER_LINE, height)):
		for x in range(width):
			var idx = y * width + x  # Inline _get_index для скорости
			if grid_types[idx] == 2:  # Песок
				_game_over()
				return

# ============================================
# МЕХАНИКА СВЯЗНЫХ ОБЛАСТЕЙ
# ============================================

func _check_for_connected_areas():
	"""Проверяет наличие областей одного цвета от левого до правого края"""
	is_clearing_areas = true
	var areas_to_clear = []
	
	# Сбрасываем флаги visited
	grid_visited.fill(0)  # Быстрая очистка всего массива!
	
	for y in range(height):
		var x = 0
		var idx = y * width + x  # Inline
		if grid_types[idx] == 2 and grid_visited[idx] == 0:
			var color = grid_colors[idx]
			var area = _find_connected_area(x, y, color)
			
			if _area_reaches_right_edge(area):
				areas_to_clear.append({
					cells = area,
					color = color,
					size = area.size()
				})
	
	if areas_to_clear.size() > 0:
		await _clear_areas_with_effects(areas_to_clear)
		_step_sand_simulation()
		
		if dirty_cells_count > 0:
			_render_dirty_cells()
	
	is_clearing_areas = false

func _find_connected_area(start_x: int, start_y: int, target_color: int) -> Array:
	"""Находит связную область одного цвета используя BFS"""
	var area = []
	var queue = [Vector2i(start_x, start_y)]
	
	while queue.size() > 0:
		var pos = queue.pop_front()
		var x = pos.x
		var y = pos.y
		
		if x < 0 or x >= width or y < 0 or y >= height:
			continue
		
		var idx = y * width + x  # Inline
		
		if grid_visited[idx] == 1:
			continue
		
		if grid_types[idx] != 2 or grid_colors[idx] != target_color:
			continue
		
		grid_visited[idx] = 1
		area.append(Vector2i(x, y))
		
		queue.append(Vector2i(x - 1, y))
		queue.append(Vector2i(x + 1, y))
		queue.append(Vector2i(x, y - 1))
		queue.append(Vector2i(x, y + 1))
	
	return area

func _area_reaches_right_edge(area: Array) -> bool:
	"""Проверяет достигает ли область правого края"""
	var right_edge_x = width - 1
	for pos in area:
		if pos.x == right_edge_x:
			return true
	return false

# ============================================
# ВИЗУАЛЬНЫЕ ЭФФЕКТЫ УДАЛЕНИЯ ОБЛАСТЕЙ
# ============================================

func _clear_areas_with_effects(areas: Array):
	"""Удаляет области с простыми эффектами"""
	is_sand_simulation_paused = true
	var total_score = 0
	
	for area_info in areas:
		var area = area_info.cells
		var color = area_info.color
		var size = area_info.size
		
		# Расчет очков
		var base_score = size * 10
		var color_bonus = (color + 1) * 5  
		var size_bonus = 0
		
		if size >= 100:
			size_bonus = 500
		elif size >= 50:
			size_bonus = 200
		elif size >= 25:
			size_bonus = 50
		
		var area_score = base_score + color_bonus + size_bonus
		total_score += area_score
		
		await _animate_area_clearing(area, color)
		
		# Удаляем область из сетки
		for pos in area:
			var idx = pos.y * width + pos.x  # Inline
			
			grid_types[idx] = 0
			grid_colors[idx] = -1
			grid_updated[idx] = 0
			grid_visited[idx] = 0
			grid_directions[idx] = 0
			grid_alternatives[idx] = 0
			
			_mark_dirty(_grid_to_world(pos))
		
		_activate_sand_above_area_improved(area)
		area_cleared.emit(size, color)
	
	GlobalStats.add_score(total_score)
	GlobalStats.lines += areas.size()
	lines_cleared.emit(areas.size())
	
	is_sand_simulation_paused = false

func _animate_area_clearing(area: Array, color: int):
	"""Простая анимация очистки области"""
	for pos in area:
		var world_pos = _grid_to_world(pos)
		set_cell(world_pos, 2, Vector2i(4, 0))
	
	await get_tree().create_timer(0.3).timeout
	
	for pos in area:
		var world_pos = _grid_to_world(pos)
		set_cell(world_pos, -1, Vector2i(0, 0))

func _activate_sand_above_area_improved(area: Array):
	"""Активирует песок над удаленной областью"""
	var lowest_cleared_y = -1
	for pos in area:
		lowest_cleared_y = max(lowest_cleared_y, pos.y)
	
	var highest_sand_y = height
	for y in range(height):
		for x in range(width):
			var idx = y * width + x  # Inline
			if grid_types[idx] == 2:
				highest_sand_y = min(highest_sand_y, y)
				break
		if highest_sand_y < height:
			break
	
	if highest_sand_y < height:
		min_active_y = highest_sand_y
		max_active_y = lowest_cleared_y
	
	var affected_columns = {}
	for pos in area:
		affected_columns[pos.x] = true
	
	for x in affected_columns.keys():
		var min_y = height
		for pos in area:
			if pos.x == x:
				min_y = min(min_y, pos.y)
		
		for y in range(min_y):
			var idx = y * width + x  # Inline
			if grid_types[idx] == 2:
				var left_free = x > 0 and _count_free_below(x - 1, y) > _count_free_below(x, y)
				var right_free = x < width - 1 and _count_free_below(x + 1, y) > _count_free_below(x, y)
				
				if left_free and not right_free:
					grid_directions[idx] = -1
				elif right_free and not left_free:
					grid_directions[idx] = 1
				else:
					grid_directions[idx] = 0

func _count_free_below(x: int, from_y: int) -> int:
	"""Считает количество свободных ячеек под данной позицией"""
	var count = 0
	for y in range(from_y + 1, height):
		var idx = y * width + x  # Inline
		if grid_types[idx] == 0:
			count += 1
		else:
			break
	return count

# ============================================
# УЛУЧШЕННАЯ ПЕСОЧНАЯ ФИЗИКА
# ============================================

func _step_sand_simulation():
	"""Оптимизированный шаг симуляции песка"""
	if is_sand_simulation_paused:
		return
	
	if min_active_y == 999999:
		return
	
	# Сбрасываем флаги ТОЛЬКО в активной зоне
	var zone_start_y = max(0, min_active_y - 1)
	var zone_end_y = min(height - 1, max_active_y + 1)
	
	for y in range(zone_start_y, zone_end_y + 1):
		var idx_base = y * width  # Оптимизация: вычисляем базовый индекс один раз
		for x in range(width):
			grid_updated[idx_base + x] = 0
	
	var moved_any = false
	
	# Обрабатываем только активную зону
	for y in range(min(height - 1, zone_end_y), max(-1, zone_start_y - 1), -1):
		var start_x = 0
		var end_x = width
		var step = 1
		
		if y % 2 == 0:
			start_x = width - 1
			end_x = -1
			step = -1
		
		var x = start_x
		var idx_base = y * width  # Оптимизация
		while x != end_x:
			var idx = idx_base + x
			if grid_types[idx] == 2 and grid_updated[idx] == 0:
				if _process_sand_grain_improved(x, y):
					moved_any = true
			x += step
	
	if not moved_any:
		_recalculate_active_zone()

func _process_sand_grain_improved(x: int, y: int) -> bool:
	"""Оптимизированная обработка песчинки"""
	var idx = y * width + x  # Inline
	
	if y >= height - 1:
		grid_updated[idx] = 1
		return false
	
	# Проверка залипания
	if randf() < sand_stickiness:
		grid_updated[idx] = 1
		return false
	
	# Получаем свойства
	var color = grid_colors[idx]
	var preferred_dir = grid_directions[idx]
	var color_alt = grid_alternatives[idx]
	
	var can_check_left = x > 0
	var can_check_right = x < width - 1
	
	# 1. ПРЯМО ВНИЗ
	var idx_below = (y + 1) * width + x  # Inline
	if grid_types[idx_below] == 0:
		_move_sand_cell_improved(x, y, x, y + 1, color, preferred_dir, color_alt)
		return true
	
	# 2. ДИАГОНАЛИ
	var can_left = false
	var can_right = false
	
	if can_check_left:
		var idx_left = (y + 1) * width + (x - 1)  # Inline
		can_left = grid_types[idx_left] == 0
	
	if can_check_right:
		var idx_right = (y + 1) * width + (x + 1)  # Inline
		can_right = grid_types[idx_right] == 0
	
	if can_left or can_right:
		if can_left and can_right:
			if preferred_dir != 0:
				var target_x = x + (1 if preferred_dir > 0 else -1)
				_move_sand_cell_improved(x, y, target_x, y + 1, color, preferred_dir, color_alt)
			else:
				var go_right = ((x + y) % 2) == 0
				var target_x = x + (1 if go_right else -1)
				_move_sand_cell_improved(x, y, target_x, y + 1, color, 0, color_alt)
			return true
		else:
			var target_x = x + (1 if can_right else -1)
			_move_sand_cell_improved(x, y, target_x, y + 1, color, preferred_dir, color_alt)
			return true
	
	grid_updated[idx] = 1
	grid_directions[idx] = 0
	return false

# ОПТИМИЗАЦИЯ 3: Меньше присваиваний в _move_sand_cell_improved
func _move_sand_cell_improved(from_x: int, from_y: int, to_x: int, to_y: int, color: int, direction: int, alternative: int):
	"""Перемещает песчинку - ОПТИМИЗИРОВАНО"""
	var to_idx = to_y * width + to_x  # Inline
	var from_idx = from_y * width + from_x  # Inline
	
	# Целевая ячейка
	grid_types[to_idx] = 2
	grid_colors[to_idx] = color
	grid_updated[to_idx] = 1
	grid_directions[to_idx] = direction
	grid_alternatives[to_idx] = alternative
	# НЕ трогаем grid_visited - она используется только для поиска областей
	
	# Исходная ячейка
	grid_types[from_idx] = 0
	grid_colors[from_idx] = -1
	grid_updated[from_idx] = 1
	grid_directions[from_idx] = 0
	grid_alternatives[from_idx] = 0
	# НЕ трогаем grid_visited
	
	# Помечаем для рендеринга
	_mark_dirty_inline(from_x + LOWER_BOUNDS.x, from_y + LOWER_BOUNDS.y)
	_mark_dirty_inline(to_x + LOWER_BOUNDS.x, to_y + LOWER_BOUNDS.y)
	
	# Обновляем активную зону
	min_active_y = min(min_active_y, from_y)
	max_active_y = max(max_active_y, to_y)

func _recalculate_active_zone():
	"""Оптимизированный пересчет активной зоны"""
	min_active_y = 999999
	max_active_y = -1
	
	var check_start = max(0, min_active_y - 2) if min_active_y != 999999 else 0
	var check_end = min(height, max_active_y + 2) if max_active_y != -1 else height
	
	for y in range(check_start, check_end):
		var found_movable = false
		
		for x in range(width):
			var idx = y * width + x  # Inline
			if grid_types[idx] == 2 and y < height - 1:
				var idx_below = (y + 1) * width + x  # Inline
				var can_move = grid_types[idx_below] == 0
				
				if not can_move and (x > 0 or x < width - 1):
					var can_move_left = false
					var can_move_right = false
					
					if x > 0:
						var idx_left = (y + 1) * width + (x - 1)
						can_move_left = grid_types[idx_left] == 0
					
					if x < width - 1:
						var idx_right = (y + 1) * width + (x + 1)
						can_move_right = grid_types[idx_right] == 0
					
					can_move = can_move_left or can_move_right
				
				if can_move:
					min_active_y = min(min_active_y, y)
					max_active_y = max(max_active_y, y)
					found_movable = true
		
		if found_movable and y > check_start + 10:
			max_active_y = min(height - 1, max_active_y + 2)
			break

# ============================================
# ОПТИМИЗАЦИЯ 4: INLINE функция _mark_dirty
# ============================================
func _mark_dirty_inline(world_x: int, world_y: int):
	"""Inline версия _mark_dirty для максимальной скорости"""
	if dirty_cells_count >= dirty_cells_array.size():
		dirty_cells_array.resize(dirty_cells_count + 500)  # Увеличиваем массив
	
	dirty_cells_array[dirty_cells_count] = Vector2(world_x, world_y)
	dirty_cells_count += 1

func _mark_dirty(world_pos: Vector2i):
	"""Обертка для совместимости"""
	_mark_dirty_inline(world_pos.x, world_pos.y)

# ============================================
# РЕНДЕРИНГ
# ============================================

func _render_dirty_cells():
	"""Рендерит все измененные ячейки - ОПТИМИЗИРОВАНО"""
	for i in range(dirty_cells_count):
		var vec = dirty_cells_array[i]
		var world_pos = Vector2i(vec.x, vec.y)
		_render_cell(world_pos)
	
	dirty_cells_count = 0  # Сбрасываем счетчик

func _render_cell(world_pos: Vector2i):
	"""Рендерит одну ячейку"""
	var gp_x = world_pos.x - LOWER_BOUNDS.x
	var gp_y = world_pos.y - LOWER_BOUNDS.y
	
	if gp_y < 0 or gp_y >= height or gp_x < 0 or gp_x >= width:
		return
	
	var idx = gp_y * width + gp_x  # Inline
	var cell_type = grid_types[idx]
	
	match cell_type:
		0:  # Пусто
			set_cell(world_pos, -1, Vector2i(0, 0), 0)
		1:  # Фигура
			set_cell(world_pos, 1, Vector2i(grid_colors[idx], 0), grid_alternatives[idx])
		2:  # Песок
			set_cell(world_pos, 2, Vector2i(grid_colors[idx], 0), grid_alternatives[idx])

# ============================================
# УПРАВЛЕНИЕ ФИГУРАМИ
# ============================================

func spawn_piece():
	"""Создает новую фигуру"""
	if is_game_over:
		return
	
	current_piece = piece_scene.instantiate()
	add_child(current_piece)
	
	var current = piece_generator.get_current_piece()
	
	current_piece.tile_numbers = current.ids.duplicate()
	current_piece.cells_layers = []
	for layer in current.cells_layers:
		current_piece.cells_layers.append(layer.duplicate())
	
	current_piece.current_cells.clear()
	for layer in current_piece.cells_layers:
		for cell in layer:
			if not current_piece.current_cells.has(cell):
				current_piece.current_cells.append(cell)
	
	current_piece.old_cells = current_piece.current_cells.duplicate()
	current_piece.old_cells_layers = []
	for layer in current_piece.cells_layers:
		current_piece.old_cells_layers.append(layer.duplicate())
	
	var piece_center = current.center
	current_piece.current_position = entry_point - piece_center
	current_piece.old_position = current_piece.current_position
	
	current_piece.piece_moved.connect(_on_piece_moved)
	
	_render_piece()
	_update_next_figure()
	_check_spawn_collision()

# ============================================
# ОПТИМИЗАЦИЯ 5: Убираем избыточные присваивания
# ============================================
func _render_piece():
	"""Рендерит текущую фигуру - ОПТИМИЗИРОВАНО"""
	var current_data = piece_generator.get_current_piece()
	
	for layer_index in range(current_piece.cells_layers.size()):
		var layer_cells = current_piece.cells_layers[layer_index]
		var color_id = current_piece.tile_numbers[layer_index] if layer_index < current_piece.tile_numbers.size() else current_piece.tile_numbers[0]
		
		var alternatives = current_data.alternatives_layers[layer_index] if layer_index < current_data.alternatives_layers.size() else []
		
		for i in range(layer_cells.size()):
			var pos = layer_cells[i]
			var world_pos = current_piece.current_position + pos
			
			if world_pos.y >= LOWER_BOUNDS.y:
				var gp_x = world_pos.x - LOWER_BOUNDS.x
				var gp_y = world_pos.y - LOWER_BOUNDS.y
				if gp_y >= 0 and gp_y < height:
					var idx = gp_y * width + gp_x  # Inline
					var alt = alternatives[i] if i < alternatives.size() else 0
					
					# ОПТИМИЗАЦИЯ: Только необходимые присваивания!
					grid_types[idx] = 1  # Фигура
					grid_colors[idx] = color_id
					grid_alternatives[idx] = alt
					# НЕ трогаем grid_updated, grid_visited, grid_directions - они для песка!
					
					_mark_dirty(world_pos)

func _clear_piece():
	"""Очищает отображение текущей фигуры - ОПТИМИЗИРОВАНО"""
	for layer in current_piece.old_cells_layers:
		for pos in layer:
			var world_pos = current_piece.old_position + pos
			if world_pos.y >= LOWER_BOUNDS.y:
				var gp_x = world_pos.x - LOWER_BOUNDS.x
				var gp_y = world_pos.y - LOWER_BOUNDS.y
				if gp_y >= 0 and gp_y < height:
					var idx = gp_y * width + gp_x  # Inline
					
					# ОПТИМИЗАЦИЯ: Только необходимые присваивания!
					grid_types[idx] = 0  # Пусто
					grid_colors[idx] = -1
					grid_alternatives[idx] = 0
					# НЕ трогаем grid_updated, grid_visited, grid_directions!
					
					_mark_dirty(world_pos)

func _on_piece_moved(direction: Vector2i):
	"""Обработка движения фигуры"""
	if _is_piece_position_valid():
		_clear_piece()
		_render_piece()
		
		current_piece.old_position = current_piece.current_position
		current_piece.old_cells = current_piece.current_cells.duplicate()
		
		current_piece.old_cells_layers.clear()
		for layer in current_piece.cells_layers:
			current_piece.old_cells_layers.append(layer.duplicate())
	else:
		current_piece.current_position = current_piece.old_position
		current_piece.current_cells = current_piece.old_cells.duplicate()
		
		current_piece.cells_layers.clear()
		for layer in current_piece.old_cells_layers:
			current_piece.cells_layers.append(layer.duplicate())
		
		if direction == Vector2i.DOWN:
			_lock_piece()

func _is_piece_position_valid() -> bool:
	"""Проверяет валидна ли позиция фигуры"""
	for layer in current_piece.cells_layers:
		for pos in layer:
			var check_pos = current_piece.current_position + pos
			
			if check_pos.x < LOWER_BOUNDS.x or check_pos.x > UPPER_BOUNDS.x:
				return false
			
			if check_pos.y > UPPER_BOUNDS.y:
				return false
			
			if check_pos.y >= LOWER_BOUNDS.y:
				var gp_x = check_pos.x - LOWER_BOUNDS.x
				var gp_y = check_pos.y - LOWER_BOUNDS.y
				if gp_y >= 0 and gp_y < height:
					var idx = gp_y * width + gp_x  # Inline
					if grid_types[idx] == 2:  # Песок
						return false
	
	return true

func _lock_piece():
	"""Фиксирует фигуру, превращая в песок"""
	_clear_piece()
	
	var current_data = piece_generator.get_current_piece()
	
	for layer_index in range(current_piece.cells_layers.size()):
		var layer_cells = current_piece.cells_layers[layer_index]
		var color_id = current_piece.tile_numbers[layer_index] if layer_index < current_piece.tile_numbers.size() else current_piece.tile_numbers[0]
		
		var alternatives = []
		if layer_index < current_data.alternatives_layers.size():
			alternatives = current_data.alternatives_layers[layer_index]
		
		for i in range(layer_cells.size()):
			var pos = layer_cells[i]
			var world_pos = current_piece.current_position + pos
			
			if world_pos.y >= LOWER_BOUNDS.y:
				var gp_x = world_pos.x - LOWER_BOUNDS.x
				var gp_y = world_pos.y - LOWER_BOUNDS.y
				if gp_y >= 0 and gp_y < height:
					var idx = gp_y * width + gp_x  # Inline
					var alt = alternatives[i] if i < alternatives.size() else 0
					
					grid_types[idx] = 2  # Песок
					grid_colors[idx] = color_id
					grid_alternatives[idx] = alt
					grid_updated[idx] = 0
					grid_visited[idx] = 0
					grid_directions[idx] = 0
					
					_mark_dirty(world_pos)
					
					min_active_y = min(min_active_y, gp_y)
					max_active_y = max(max_active_y, gp_y)
	
	current_piece.queue_free()
	GlobalStats.add_score(50 * (1 + GlobalStats.level))
	area_check_cooldown = 0.1
	
	piece_generator.advance_queue()
	spawn_piece()

func _update_next_figure():
	"""Обновляет отображение следующей фигуры"""
	var next = piece_generator.get_next_piece()
	
	for y in range(-18, 18):
		for x in range(-18, 18):
			nextFigureTileMap.set_cell(Vector2i(x, y), -1, Vector2i(0, 0), 0)
	
	var center = next.center
	
	for layer_index in range(next.cells_layers.size()):
		var layer_cells = next.cells_layers[layer_index]
		var color_id = next.ids[layer_index] if layer_index < next.ids.size() else next.ids[0]
		
		for pos in layer_cells:
			nextFigureTileMap.set_cell(pos - center, 1, Vector2i(color_id, 0), 0)

func _check_spawn_collision():
	"""Проверяет столкновение при спавне новой фигуры"""
	for layer in current_piece.cells_layers:
		for pos in layer:
			var check_pos = current_piece.current_position + pos
			var gp_x = check_pos.x - LOWER_BOUNDS.x
			var gp_y = check_pos.y - LOWER_BOUNDS.y
			if gp_y >= 0 and gp_y < height:
				var idx = gp_y * width + gp_x  # Inline
				if grid_types[idx] == 2:
					_game_over()
					return

func _game_over():
	"""Обработка проигрыша"""
	is_game_over = true
	current_piece.queue_free()
	$GameOver.visible = true
	$GameOver/BestScore.text = "ЛУЧШИЙ\n" + format_score(GlobalStats.best_score)
	$GameOver/Score.text = "ТЕКУЩИЙ\n" + format_score(GlobalStats.score)
	GlobalStats.save_game()
	PycoLog.log_event_by_type("game_over", {
		"score": str(GlobalStats.score)
	})

func format_score(score: int) -> String:
	var score_str = str(score)
	var result = ""
	var count = 0
	
	for i in range(score_str.length() - 1, -1, -1):
		if count == 3:
			result = "," + result
			count = 0
		result = score_str[i] + result
		count += 1
	
	return result

# ============================================
# СБРОС ИГРЫ
# ============================================

func reset_game():
	"""Сбрасывает игру"""
	PycoLog.log_event_by_type("restart", {
		"score": str(GlobalStats.score)
	})
	
	is_game_over = false
	GlobalStats.lines = 0
	GlobalStats.score = 0
	GlobalStats.score_changed.emit()
	lines_cleared.emit(0)
	
	_init_grid()
	
	min_active_y = 999999
	max_active_y = -1
	
	dirty_cells_count = 0
	
	for y in range(LOWER_BOUNDS.y, UPPER_BOUNDS.y + 1):
		for x in range(LOWER_BOUNDS.x, UPPER_BOUNDS.x + 1):
			set_cell(Vector2i(x, y), -1, Vector2i(0, 0), 0)
	
	game_over_screen.visible = false
	
	piece_generator = PieceGenerator.new()
	piece_generator.initialize()
	
	spawn_piece()

# ============================================
# УТИЛИТЫ
# ============================================

func _world_to_grid(world_pos: Vector2i) -> Vector2i:
	"""Преобразует мировые координаты в индексы массива"""
	return Vector2i(world_pos.x - LOWER_BOUNDS.x, world_pos.y - LOWER_BOUNDS.y)

func _grid_to_world(grid_pos: Vector2i) -> Vector2i:
	"""Преобразует индексы массива в мировые координаты"""
	return Vector2i(grid_pos.x + LOWER_BOUNDS.x, grid_pos.y + LOWER_BOUNDS.y)

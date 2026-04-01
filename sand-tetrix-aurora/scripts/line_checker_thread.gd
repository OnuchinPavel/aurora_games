class_name LineCheckerThread
extends RefCounted

var thread: Thread
var mutex: Mutex
var semaphore: Semaphore
var should_exit := false

# Данные для обработки
var pending_snapshot = null
var has_pending := false

# Результаты
var found_lines = []
var results_mutex: Mutex

var lower_bounds: Vector2i
var upper_bounds: Vector2i
var width: int
var height: int


func _init(bounds_lower: Vector2i, bounds_upper: Vector2i):
	lower_bounds = bounds_lower
	upper_bounds = bounds_upper
	width = upper_bounds.x - lower_bounds.x + 1
	height = upper_bounds.y - lower_bounds.y + 1
	
	thread = Thread.new()
	mutex = Mutex.new()
	semaphore = Semaphore.new()
	results_mutex = Mutex.new()


func start():
	"""Запускает поток"""
	thread.start(_thread_function)


func stop():
	"""Останавливает поток"""
	should_exit = true
	semaphore.post()
	thread.wait_to_finish()


func check_lines(cells_snapshot: Array):
	"""Отправляет снимок экрана для проверки линий"""
	mutex.lock()
	pending_snapshot = cells_snapshot
	has_pending = true
	mutex.unlock()
	semaphore.post()


func get_results() -> Array:
	"""Получает найденные линии из потока"""
	results_mutex.lock()
	var results = found_lines.duplicate()
	found_lines.clear()
	results_mutex.unlock()
	return results


func _thread_function():
	"""Основная функция потока"""
	while not should_exit:
		semaphore.wait()
		
		if should_exit:
			break
		
		mutex.lock()
		if not has_pending:
			mutex.unlock()
			continue
		
		var snapshot = pending_snapshot
		has_pending = false
		mutex.unlock()
		
		_find_all_lines(snapshot)


func _find_all_lines(grid: Array):
	"""Находит все линии в снимке экрана"""
	
	# Проверяем каждый цвет (0-3)
	for color in range(0, 4):
		var regions = _find_color_regions(color, grid)
		
		for region in regions:
			if _is_region_connecting_edges(region):
				results_mutex.lock()
				found_lines.append(region)
				results_mutex.unlock()


func _find_color_regions(color: int, grid: Array) -> Array:
	"""Находит все отдельные связные области указанного цвета"""
	var visited = []
	visited.resize(height)
	for i in range(height):
		visited[i] = []
		visited[i].resize(width)
		for j in range(width):
			visited[i][j] = false
	
	var regions = []
	
	for y in range(height):
		for x in range(width):
			if visited[y][x]:
				continue
			
			if grid[y][x] != color:
				continue
			
			# Нашли новую область
			var region = _flood_fill_region(x, y, color, grid, visited)
			if region.size() > 0:
				regions.append(region)
	
	return regions


func _flood_fill_region(start_x: int, start_y: int, color: int, grid: Array, visited: Array) -> Array:
	"""Собирает все клетки связной области"""
	var region = []
	var queue = [Vector2i(start_x, start_y)]
	
	while queue.size() > 0:
		var current = queue.pop_front()
		var x = current.x
		var y = current.y
		
		if visited[y][x]:
			continue
		
		visited[y][x] = true
		
		# Конвертируем обратно в мировые координаты для результата
		var world_pos = Vector2i(lower_bounds.x + x, lower_bounds.y + y)
		region.append(world_pos)
		
		# Проверяем 4 соседние клетки
		var neighbors = [
			Vector2i(x + 1, y),  # RIGHT
			Vector2i(x - 1, y),  # LEFT
			Vector2i(x, y - 1),  # UP
			Vector2i(x, y + 1)   # DOWN
		]
		
		for neighbor in neighbors:
			var nx = neighbor.x
			var ny = neighbor.y
			
			# Проверка границ
			if nx < 0 or nx >= width or ny < 0 or ny >= height:
				continue
			
			if visited[ny][nx]:
				continue
			
			if grid[ny][nx] == color:
				queue.append(neighbor)
	
	return region


func _is_region_connecting_edges(region: Array) -> bool:
	"""Проверяет касается ли область одновременно левого и правого краев"""
	var touches_left = false
	var touches_right = false
	
	for pos in region:
		if pos.x == lower_bounds.x:
			touches_left = true
		if pos.x == upper_bounds.x:
			touches_right = true
		
		if touches_left and touches_right:
			return true
	
	return false

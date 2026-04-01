#Grid.gd
extends Node2D

const SWIPE_THRESHOLD = 50.0
const PHYSICS_WAIT_TIME = 0.05  # было 0.15
const DESTROY_WAIT_TIME = 0.05  # было 0.1
const MOVE_ANIMATION_TIME = 0.1  # было 0.2
const SWAP_ANIMATION_TIME = 0.5  # было 0.5
const WRAPPED_EXPLOSION_RADIUS = 1

const POINTS_BASIC_3 = 60
const POINTS_LINE_4 = 120
const POINTS_LINE_5 = 200
const POINTS_SPECIAL_PATTERN = 200
const POINTS_PER_STRIPED_TILE = 60
const POINTS_PER_WRAPPED_TILE = 50
const POINTS_PER_COLOR_BOMB_TILE = 100

const COMBO_INCREMENT = 0.5

@export var WinScreen: Node2D
@export var GameOverScreen: Node2D

var score: int = 0
var combo_level: float = 1.0
var moves_count: int = 0
var player_move_active: bool = false

var player_moves_history: Array = []

var color_bomb_move_made: bool = false
var color_bomb_target_color: GemTypes.GemColor
var color_bomb_position: Vector2 = Vector2(-1, -1)

var wrapped_bombs_to_activate: Array = []

class PlayerMove:
	var from_pos: Vector2
	var to_pos: Vector2
	var from_candy: Gem
	var to_candy: Gem
	var move_number: int

	func _init(from: Vector2, to: Vector2, candy1: Gem, candy2: Gem, move_num: int):
		from_pos = from
		to_pos = to
		from_candy = candy1
		to_candy = candy2
		move_number = move_num

class MatchInfo:
	var positions: Array = []
	var match_type: String = ""
	var points: int = 0

	func _init(pos_array: Array, type: String):
		positions = pos_array
		match_type = type

		match type:
			"basic_3":
				points = 60
			"line_4":
				points = 120
			"line_5":
				points = 200
			"L_pattern", "T_pattern":
				points = 200
			_:
				points = 60

class MatchResult:
	var matches: Array = []
	var bonus_spawns: Array = []
	var found_match: bool = false

	func has_matches() -> bool:
		return found_match or matches.size() > 0

	func add_match(match_info: MatchInfo):
		matches.append(match_info)
		found_match = true

	func add_bonus(pos: Vector2, type: GemTypes.GemType, color: GemTypes.GemColor):
		bonus_spawns.append({pos = pos, type = type, color = color})


var physics_idle_cycles: int = 0
var max_idle_cycles: int = 3
var physics_active: bool = true

signal score_changed(new_score: int)
signal level_changed(new_level: int)
signal tiles_destroyed(color: String, count: int, total_count: int)

var current_goals: Dictionary = {}
var is_level_finished: bool = false

enum {wait, move, checking_matches}
var state

var is_gameover: bool = false
var is_leveclear: bool = false

@export var tilemap_layer: TileMapLayer
@export var generator_tile_id: int = 1

var grid_positions: Array[Vector2] = []
var generator_positions: Array[Vector2] = []
var grid_width: int = 0
var grid_height: int = 0
var grid_origin: Vector2i

var touch_start_pos: Vector2 = Vector2.ZERO
var is_swiping: bool = false
var swipe_threshold: float = 50.0

var striped_bombs_to_activate: Array = []
var bomb_activation_queue: Array = []
var currently_activating_bombs: Array = []
var is_processing_bomb_chain: bool = false
var color_bomb_target_type: GemTypes.GemType = GemTypes.GemType.GEM

var destroy_timer = Timer.new()
var physics_timer = Timer.new()

# Двумерный массив вместо словаря
var all_gems: Array = []

var dot_one = null
var dot_two = null
var last_place = Vector2(0,0)
var last_direction = Vector2(0,0)
var move_checked = false

var first_touch = Vector2(0,0)
var final_touch = Vector2(0,0)
var controlling = false
var selected_gem = Vector2(-1, -1)

var hint_timer: Timer
var hint_gem: Gem = null
var hint_tween: Tween = null
var is_showing_hint: bool = false
const HINT_DELAY: float = 10.0
const HINT_SCALE_MULTIPLIER: float = 1.25

func start_physics():
	if not physics_active:
		physics_active = true
		physics_idle_cycles = 0
		physics_timer.start()

func stop_physics():
	if physics_active:
		physics_active = false
		physics_timer.stop()

func change_state(new_state):
	if state == new_state:
		return
	state = new_state

func spawn_bonus_item(center_pos: Vector2, bonus_type: GemTypes.GemType, color: GemTypes.GemColor):
	var bonus_item = null
	if bonus_type == GemTypes.GemType.COLOR_BOMB:
		bonus_item = GemTypes.color_bomb.instantiate()
	else:
		if GemTypes.special_candy.has(color) and GemTypes.special_candy[color].has(bonus_type):
			var bonus_scene = GemTypes.special_candy[color][bonus_type]
			bonus_item = bonus_scene.instantiate()
		else:
			return
	if bonus_item != null:
		add_child(bonus_item)
		bonus_item.position = grid_to_pixel(center_pos.x, center_pos.y)
		all_gems[int(center_pos.x)][int(center_pos.y)] = bonus_item

func _ready():
	state = move
	color_bomb_move_made = false
	wrapped_bombs_to_activate.clear()
	setup_timers()
	setup_hint_system()
	randomize()
	setup_grid_from_tilemap()
	spawn_gems()
	(GameManager.target_score)

func setup_timers():
	destroy_timer.connect("timeout", Callable(self, "destroy_matches"))
	destroy_timer.set_one_shot(true)
	destroy_timer.set_wait_time(0.1)
	add_child(destroy_timer)

	physics_timer.connect("timeout", Callable(self, "physics_step"))
	physics_timer.set_wait_time(0.15)
	add_child(physics_timer)
	physics_timer.start()

func setup_grid_from_tilemap():
	grid_positions.clear()
	generator_positions.clear()
	
	var used_cells = tilemap_layer.get_used_cells()
	if used_cells.is_empty():
		return

	var min_x = used_cells[0].x
	var max_x = used_cells[0].x
	var min_y = used_cells[0].y
	var max_y = used_cells[0].y

	for cell in used_cells:
		min_x = min(min_x, cell.x)
		max_x = max(max_x, cell.x)
		min_y = min(min_y, cell.y)
		max_y = max(max_y, cell.y)

	grid_width = max_x - min_x + 1
	grid_height = max_y - min_y + 1
	grid_origin = Vector2i(min_x, min_y)

	# Инициализируем двумерный массив
	all_gems.clear()
	all_gems.resize(grid_width)
	for i in range(grid_width):
		all_gems[i] = []
		all_gems[i].resize(grid_height)
		for j in range(grid_height):
			all_gems[i][j] = null

	for cell in used_cells:
		var grid_pos = Vector2(cell - grid_origin)
		var atlas_coords = tilemap_layer.get_cell_atlas_coords(cell)

		if atlas_coords == Vector2i(generator_tile_id, 0):
			generator_positions.append(grid_pos)

		grid_positions.append(grid_pos)

func is_valid_grid_position(grid_pos: Vector2) -> bool:
	var x = int(grid_pos.x)
	var y = int(grid_pos.y)
	return x >= 0 and x < grid_width and y >= 0 and y < grid_height and grid_positions.has(grid_pos)

func spawn_gems():
	# Генерируем поле без начальных матчей (адаптация алгоритма из Python)
	
	# Очищаем поле перед генерацией
	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] != null:
			all_gems[x][y].queue_free()
			all_gems[x][y] = null
	
	# Генерируем поле по одному элементу слева направо, сверху вниз
	# Это важно для правильной работы проверки валидности
	for y in range(grid_height):
		for x in range(grid_width):
			var grid_pos = Vector2(x, y)
			
			# Проверяем, что эта позиция является валидной позицией сетки
			if not grid_positions.has(grid_pos):
				continue
			
			# Собираем список допустимых цветов для этой позиции
			var valid_colors = []
			
			# Проверяем каждый возможный тип gem
			for i in range(GemTypes.possible_gems.size()):
				# Создаём временный gem чтобы узнать его цвет
				var temp_gem = GemTypes.possible_gems[i].instantiate()
				var gem_color = temp_gem.color
				temp_gem.queue_free()
				
				# Проверяем, можно ли использовать этот цвет
				if is_color_valid_for_position(x, y, gem_color):
					valid_colors.append(i)
			
			# Выбираем случайный допустимый цвет
			if valid_colors.size() > 0:
				var random_index = valid_colors[randi() % valid_colors.size()]
				var dot = GemTypes.possible_gems[random_index].instantiate()
				add_child(dot)
				dot.position = grid_to_pixel(x, y)
				all_gems[x][y] = dot
			else:
				# Это не должно произойти при правильной работе алгоритма
				# Но на всякий случай ставим случайный gem
				var rand = floor(randf_range(0, GemTypes.possible_gems.size()))
				var dot = GemTypes.possible_gems[rand].instantiate()
				add_child(dot)
				dot.position = grid_to_pixel(x, y)
				all_gems[x][y] = dot
	
	# После генерации проверяем, есть ли возможные ходы
	var possible_move = find_possible_move()
	if possible_move.is_empty():
		force_create_possible_move()
	
	# Запускаем анимацию падения
	animate_initial_drop()

func is_color_valid_for_position(grid_x: int, grid_y: int, check_color: GemTypes.GemColor) -> bool:
	# Проверяет, можно ли поставить цвет в данную позицию без создания матча
	
	# Проверяем горизонтальный матч (с двумя элементами слева)
	if grid_x >= 2:
		if all_gems[grid_x - 1][grid_y] != null and all_gems[grid_x - 2][grid_y] != null:
			if (all_gems[grid_x - 1][grid_y].color == check_color and 
				all_gems[grid_x - 2][grid_y].color == check_color):
				return false
	
	# Проверяем вертикальный матч (с двумя элементами сверху)
	if grid_y >= 2:
		if all_gems[grid_x][grid_y - 1] != null and all_gems[grid_x][grid_y - 2] != null:
			if (all_gems[grid_x][grid_y - 1].color == check_color and 
				all_gems[grid_x][grid_y - 2].color == check_color):
				return false
	
	return true

func force_create_possible_move():
	# Гарантированно создаем возможный ход в центре поля
	var center_x = grid_width / 2
	var center_y = grid_height / 2
	
	# Находим валидную позицию около центра
	for x in range(max(0, center_x - 2), min(grid_width, center_x + 3)):
		for y in range(max(0, center_y - 2), min(grid_height, center_y + 3)):
			if x + 2 < grid_width and is_valid_grid_position(Vector2(x, y)):
				# Создаем горизонтальный матч
				var color = all_gems[x][y].color
				
				# Ставим две одинаковые конфеты справа
				if all_gems[x + 1][y] != null:
					all_gems[x + 1][y].queue_free()
				if all_gems[x + 2][y] != null:
					all_gems[x + 2][y].queue_free()
				
				# Создаем новые конфеты того же цвета
				for i in range(1, 3):
					var dot = null
					for scene in GemTypes.possible_gems:
						var temp = scene.instantiate()
						if temp.color == color:
							dot = temp
							break
						else:
							temp.queue_free()
					
					if dot != null:
						add_child(dot)
						dot.position = grid_to_pixel(x + i, y)
						all_gems[x + i][y] = dot
				
				return
				
func animate_initial_drop():
	# Останавливаем физику на время анимации
	stop_physics()
	change_state(wait)
	
	# Сохраняем финальные позиции и поднимаем gems наверх
	var drop_data = []
	
	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		
		if all_gems[x][y] != null:
			var gem = all_gems[x][y]
			var final_pos = gem.position
			
			# Высота падения зависит от строки (нижние падают с большей высоты)
			var drop_height = (grid_height - y) * 150 + 800
			gem.position.y -= drop_height
			
			# Делаем невидимым для эффекта появления
			gem.modulate.a = 0
			
			drop_data.append({
				"gem": gem,
				"final_pos": final_pos,
				"delay": y * 0.05 + x * 0.02  # Задержка для волнового эффекта
			})
	
	# Запускаем анимацию падения для каждого gem
	for data in drop_data:
		create_drop_animation(data.gem, data.final_pos, data.delay)
	
	# Запускаем игру после завершения анимации
	var total_animation_time = 0.5 + (grid_height * 0.05) + (grid_width * 0.02)
	await get_tree().create_timer(total_animation_time).timeout
	
	# Возвращаем управление игроку
	start_physics()
	change_state(move)
	
func create_drop_animation(gem: Node2D, final_pos: Vector2, delay: float):
	if delay > 0:
		await get_tree().create_timer(delay).timeout
	
	# Появление
	var appear_tween = get_tree().create_tween()
	appear_tween.tween_property(gem, "modulate:a", 1.0, 0.2)
	
	# Падение с эффектом отскока
	var drop_tween = get_tree().create_tween()
	drop_tween.set_ease(Tween.EASE_IN)
	drop_tween.set_trans(Tween.TRANS_BOUNCE)
	drop_tween.tween_property(gem, "position", final_pos, 0.5)
	
	# Небольшое сжатие при приземлении
	var squash_tween = get_tree().create_tween()
	squash_tween.tween_property(gem, "scale", Vector2(1.1, 0.9), 0.05).set_delay(0.45)
	squash_tween.tween_property(gem, "scale", Vector2(1.0, 1.0), 0.1)

func match_at(i, j, color: GemTypes.GemColor) -> bool:
	var current_pos = Vector2(i, j)
	if not is_valid_match_position(current_pos):
		return false
	
	# Проверяем все возможные паттерны для матча 3-в-ряд
	return (check_horizontal_match_full(current_pos, color) or 
			check_vertical_match_full(current_pos, color))

func is_valid_match_position(pos: Vector2) -> bool:
	var x = int(pos.x)
	var y = int(pos.y)
	if not is_valid_grid_position(pos):
		return false
	if all_gems[x][y] == null:
		return false
	if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB:
		return false
	if all_gems[x][y].matched:
		return false
	return true

func check_horizontal_match(current_pos: Vector2, color: GemTypes.GemColor) -> bool:
	return check_line_match(current_pos, Vector2(-1, 0), color)

func check_vertical_match(current_pos: Vector2, color: GemTypes.GemColor) -> bool:
	return check_line_match(current_pos, Vector2(0, -1), color)

func check_line_match(pos: Vector2, direction: Vector2, color: GemTypes.GemColor) -> bool:
	var pos1 = pos + direction
	var pos2 = pos + direction * 2

	if not is_valid_grid_position(pos1) or not is_valid_grid_position(pos2):
		return false

	var x1 = int(pos1.x)
	var y1 = int(pos1.y)
	var x2 = int(pos2.x)
	var y2 = int(pos2.y)

	if all_gems[x1][y1] == null or all_gems[x2][y2] == null:
		return false

	if (all_gems[x1][y1].candy_type == GemTypes.GemType.COLOR_BOMB or
		all_gems[x2][y2].candy_type == GemTypes.GemType.COLOR_BOMB):
		return false

	if all_gems[x1][y1].matched or all_gems[x2][y2].matched:
		return false

	return (all_gems[x1][y1].can_match_with_color(color) and
			all_gems[x2][y2].can_match_with_color(color))

func grid_to_pixel(column, row):
	var tile_pos = Vector2i(column, row) + grid_origin
	var world_pos = tilemap_layer.map_to_local(tile_pos)
	return tilemap_layer.to_global(world_pos)

func pixel_to_grid(pixel_pos: Vector2):
	var local_pos = tilemap_layer.to_local(pixel_pos)
	var tile_pos = tilemap_layer.local_to_map(local_pos)
	var grid_pos = Vector2(tile_pos - grid_origin)
	return grid_pos

func _process(_delta):
	if state == move:
		touch_input()

func touch_input():
	if is_gameover or is_leveclear:
		handle_screen_input()
		return

	if Input.is_action_just_pressed("ui_touch"):
		handle_touch_start()

	if Input.is_action_pressed("ui_touch") and selected_gem != Vector2(-1, -1):
		handle_swipe()

	if Input.is_action_just_released("ui_touch"):
		is_swiping = false

func handle_screen_input():
	if Input.is_action_just_pressed("ui_touch"):
		if WinScreen and WinScreen.visible:
			on_win_screen_clicked()
		elif GameOverScreen and GameOverScreen.visible:
			on_gameover_screen_clicked()

func on_win_screen_clicked():
	if WinScreen:
		WinScreen.visible = false
	
	PycoLog.log_event_by_type("level_complete", 
		{
			"level": str(GameManager.level),
		}
	)
	
	GameManager.complete_current_level()
	GameManager.load_next_level()

func on_gameover_screen_clicked():
	if GameOverScreen:
		GameOverScreen.visible = false
		
	PycoLog.log_event_by_type("game_over", 
		{
			"level": str(GameManager.level),
		}
	)
	GameManager.restart_current_level()

func handle_touch_start():
	reset_hint_timer() 
	
	var mouse_pos = get_global_mouse_position()
	var grid_pos = pixel_to_grid(mouse_pos)

	if not is_valid_candy_at(grid_pos):
		selected_gem = Vector2(-1, -1)
		return

	touch_start_pos = mouse_pos
	is_swiping = false

	if selected_gem == Vector2(-1, -1):
		selected_gem = grid_pos
	elif selected_gem == grid_pos:
		selected_gem = Vector2(-1, -1)
	elif are_neighbors_4way(selected_gem, grid_pos):
		var direction = grid_pos - selected_gem
		swap_gems(selected_gem, direction)
		selected_gem = Vector2(-1, -1)
	else:
		selected_gem = grid_pos
	

func handle_swipe():
	var current_mouse_pos = get_global_mouse_position()
	var swipe_distance = touch_start_pos.distance_to(current_mouse_pos)

	if swipe_distance > SWIPE_THRESHOLD and not is_swiping:
		is_swiping = true
		var swipe_direction = get_swipe_direction(current_mouse_pos - touch_start_pos)

		var target_pos = selected_gem + swipe_direction
		if is_valid_candy_at(target_pos):
			swap_gems(selected_gem, swipe_direction)
			selected_gem = Vector2(-1, -1)

func get_swipe_direction(delta: Vector2) -> Vector2:
	if abs(delta.x) > abs(delta.y):
		return Vector2(1 if delta.x > 0 else -1, 0)
	else:
		return Vector2(0, 1 if delta.y > 0 else -1)

func is_valid_candy_at(pos: Vector2) -> bool:
	var x = int(pos.x)
	var y = int(pos.y)
	return is_valid_grid_position(pos) and all_gems[x][y] != null

func are_neighbors_4way(pos1: Vector2, pos2: Vector2) -> bool:
	var diff = pos2 - pos1
	var is_neighbor = (abs(diff.x) == 1 and diff.y == 0) or (abs(diff.y) == 1 and diff.x == 0)
	return is_neighbor

func add_player_move(from_pos: Vector2, to_pos: Vector2, from_candy: Gem, to_candy: Gem):
	var player_move = PlayerMove.new(from_pos, to_pos, from_candy, to_candy, moves_count + 1)
	player_moves_history.append(player_move)
	if player_moves_history.size() > 10:
		player_moves_history.pop_front()

func check_color_bomb_activation(first_gem: Gem, other_gem: Gem) -> bool:
	return (first_gem.candy_type == GemTypes.GemType.COLOR_BOMB or
			other_gem.candy_type == GemTypes.GemType.COLOR_BOMB)

func activate_striped_bomb_by_color_bomb(bomb_pos: Vector2, bomb_candy: Gem):
	var destroyed_count = 0
	var bomb_x = int(bomb_pos.x)
	var bomb_y = int(bomb_pos.y)

	if bomb_candy.candy_type == GemTypes.GemType.STRIPED_HORIZONTAL:
		for x in range(grid_width):
			var target_pos = Vector2(x, bomb_y)
			if is_valid_grid_position(target_pos) and all_gems[x][bomb_y] != null:
				if not all_gems[x][bomb_y].matched and target_pos != bomb_pos:
					match_and_destroy(all_gems[x][bomb_y])
					destroyed_count += 1
	elif bomb_candy.candy_type == GemTypes.GemType.STRIPED_VERTICAL:
		for y in range(grid_height):
			var target_pos = Vector2(bomb_x, y)
			if is_valid_grid_position(target_pos) and all_gems[bomb_x][y] != null:
				if not all_gems[bomb_x][y].matched and target_pos != bomb_pos:
					match_and_destroy(all_gems[bomb_x][y])
					destroyed_count += 1
	
	var bonus_score = destroyed_count * 60
	add_score(bonus_score)

func activate_wrapped_bomb_by_color_bomb(bomb_pos: Vector2, bomb_candy: Gem):
	var destroyed_count = 0
	var bomb_x = int(bomb_pos.x)
	var bomb_y = int(bomb_pos.y)

	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var target_pos = Vector2(bomb_x + dx, bomb_y + dy)
			var tx = int(target_pos.x)
			var ty = int(target_pos.y)
			if is_valid_grid_position(target_pos) and all_gems[tx][ty] != null:
				if not all_gems[tx][ty].matched and target_pos != bomb_pos:
					match_and_destroy(all_gems[tx][ty])
					destroyed_count += 1

	var bonus_score = destroyed_count * 50
	add_score(bonus_score)
	
	reset_hint_timer()  # Добавить эту строку

func swap_gems(grid_pos: Vector2, direction: Vector2):
	var target_pos = grid_pos + direction
	
	if not can_swap(grid_pos, target_pos):
		return

	reset_hint_timer()

	var x1 = int(grid_pos.x)
	var y1 = int(grid_pos.y)
	var x2 = int(target_pos.x)
	var y2 = int(target_pos.y)

	var first_gem = all_gems[x1][y1]
	var other_gem = all_gems[x2][y2]

	store_info(first_gem, other_gem, grid_pos, direction)
	change_state(wait)

	setup_move_flags(first_gem, other_gem, grid_pos, target_pos)

	perform_swap(grid_pos, target_pos, first_gem, other_gem)

	await get_tree().create_timer(SWAP_ANIMATION_TIME).timeout
	find_matches()

func can_swap(pos1: Vector2, pos2: Vector2) -> bool:
	if not is_valid_grid_position(pos1) or not is_valid_grid_position(pos2):
		return false
	var x1 = int(pos1.x)
	var y1 = int(pos1.y)
	var x2 = int(pos2.x)
	var y2 = int(pos2.y)
	return all_gems[x1][y1] != null and all_gems[x2][y2] != null

func setup_move_flags(first_gem: Gem, other_gem: Gem, from_pos: Vector2, to_pos: Vector2):
	player_move_active = true
	add_player_move(from_pos, to_pos, first_gem, other_gem)

	if check_color_bomb_activation(first_gem, other_gem):
		color_bomb_move_made = true

		if first_gem.candy_type == GemTypes.GemType.COLOR_BOMB:
			color_bomb_position = to_pos
			color_bomb_target_color = other_gem.color
			color_bomb_target_type = other_gem.candy_type
		else:
			color_bomb_position = from_pos
			color_bomb_target_color = first_gem.color
			color_bomb_target_type = first_gem.candy_type
	else:
		color_bomb_move_made = false
		color_bomb_position = Vector2(-1, -1)
		color_bomb_target_type = GemTypes.GemType.GEM

func perform_swap(pos1: Vector2, pos2: Vector2, dot1: Gem, dot2: Gem):
	var x1 = int(pos1.x)
	var y1 = int(pos1.y)
	var x2 = int(pos2.x)
	var y2 = int(pos2.y)

	all_gems[x1][y1] = dot2
	all_gems[x2][y2] = dot1

	dot1.move(grid_to_pixel(pos2.x, pos2.y))
	dot2.move(grid_to_pixel(pos1.x, pos1.y))

	move_checked = false

func store_info(first_gem, other_gem, place, direction):
	dot_one = first_gem
	dot_two = other_gem
	last_place = place
	last_direction = direction

func swap_back():
	player_move_active = false
	color_bomb_move_made = false
	color_bomb_position = Vector2(-1, -1)
	color_bomb_target_type = GemTypes.GemType.GEM
	wrapped_bombs_to_activate.clear()

	if dot_one != null && dot_two != null:
		var target_pos = last_place + last_direction
		var x1 = int(last_place.x)
		var y1 = int(last_place.y)
		var x2 = int(target_pos.x)
		var y2 = int(target_pos.y)

		var temp_gem = all_gems[x1][y1]
		all_gems[x1][y1] = all_gems[x2][y2]
		all_gems[x2][y2] = temp_gem
		
		dot_one.move(grid_to_pixel(last_place.x, last_place.y))
		dot_two.move(grid_to_pixel(target_pos.x, target_pos.y))
	change_state(move)
	move_checked = false

func physics_step():
	if state != move:
		return
	
	var something_moved = false
	
	# Генерация новых кристаллов
	for gen_pos in generator_positions:
		var x = int(gen_pos.x)
		var y = int(gen_pos.y)
		if all_gems[x][y] == null:
			var rand = floor(randf_range(0, GemTypes.possible_gems.size()))
			var dot = GemTypes.possible_gems[rand].instantiate()
			var loops = 0
			while (match_at(gen_pos.x, gen_pos.y, dot.color) && loops < 100):
				rand = floor(randf_range(0, GemTypes.possible_gems.size()))
				loops += 1
				dot = GemTypes.possible_gems[rand].instantiate()
			add_child(dot)
			dot.position = grid_to_pixel(gen_pos.x, gen_pos.y)
			all_gems[x][y] = dot
			something_moved = true
	
	# Только вертикальное падение (убрано диагональное)
	for row in range(grid_height - 2, -1, -1):
		for col in range(grid_width):
			var from = Vector2(col, row)
			if !is_valid_grid_position(from):
				continue
			if all_gems[col][row] == null:
				continue
			var down = Vector2(col, row + 1)
			if is_valid_grid_position(down) and all_gems[col][row + 1] == null:
				move_gem(from, down)
				something_moved = true

	if something_moved:
		physics_idle_cycles = 0
	else:
		physics_idle_cycles += 1

	if !something_moved:
		check_for_matches_once()
		if physics_idle_cycles >= max_idle_cycles:
			stop_physics()
			# Дополнительная проверка возможных ходов после полной остановки физики
			if state == move and not is_gameover and not is_leveclear:
				await get_tree().create_timer(0.1).timeout  # Небольшая задержка
				check_possible_moves()

func find_possible_move() -> Dictionary:
	# Возвращает словарь с позициями для обмена или пустой словарь если ходов нет
	
	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		
		if all_gems[x][y] == null:
			continue
		
		# Проверяем 4 направления
		var directions = [
			Vector2(1, 0),   # вправо
			Vector2(0, 1),   # вниз
			Vector2(-1, 0),  # влево  
			Vector2(0, -1)   # вверх
		]
		
		for direction in directions:
			var neighbor_pos = grid_pos + direction
			
			if not is_valid_grid_position(neighbor_pos):
				continue
				
			var nx = int(neighbor_pos.x)
			var ny = int(neighbor_pos.y)
			
			if all_gems[nx][ny] == null:
				continue
			
			# Проверяем, даст ли обмен результат
			if will_create_match(grid_pos, neighbor_pos):
				# Возвращаем информацию о возможном ходе
				return {
					"from": grid_pos,
					"to": neighbor_pos,
					"direction": direction
				}
	
	# Возвращаем пустой словарь если ходов нет
	return {}

func will_create_match(pos1: Vector2, pos2: Vector2) -> bool:
	# Проверяет, создаст ли обмен двух позиций матч
	var x1 = int(pos1.x)
	var y1 = int(pos1.y)
	var x2 = int(pos2.x)
	var y2 = int(pos2.y)
	
	# Сохраняем оригинальные gems
	var gem1 = all_gems[x1][y1]
	var gem2 = all_gems[x2][y2]
	
	if gem1 == null or gem2 == null:
		return false
	
	# Особый случай: одна из конфет - цветная бомба (всегда можно менять)
	if gem1.candy_type == GemTypes.GemType.COLOR_BOMB or gem2.candy_type == GemTypes.GemType.COLOR_BOMB:
		return true
	
	# Виртуально меняем местами
	all_gems[x1][y1] = gem2
	all_gems[x2][y2] = gem1
	
	var match_found = false
	
	# Проверяем матч для первого gem в новой позиции
	# Учитываем что бомбы (кроме COLOR_BOMB) тоже имеют цвет и могут матчиться
	if gem1.candy_type != GemTypes.GemType.COLOR_BOMB:
		if match_at(pos2.x, pos2.y, gem1.color):
			match_found = true
	
	# Проверяем матч для второго gem в новой позиции
	if not match_found and gem2.candy_type != GemTypes.GemType.COLOR_BOMB:
		if match_at(pos1.x, pos1.y, gem2.color):
			match_found = true
	
	# Дополнительная проверка: линейные и wrapped бомбы могут создавать матчи по цвету
	# даже если match_at их пропустил из-за внутренних проверок
	if not match_found:
		# Проверяем может ли gem1 создать матч в новой позиции
		if gem1.candy_type in [GemTypes.GemType.STRIPED_HORIZONTAL, 
								GemTypes.GemType.STRIPED_VERTICAL, 
								GemTypes.GemType.WRAPPED]:
			match_found = check_bomb_color_match(pos2, gem1.color)
		
		# Проверяем может ли gem2 создать матч в новой позиции
		if not match_found and gem2.candy_type in [GemTypes.GemType.STRIPED_HORIZONTAL, 
													 GemTypes.GemType.STRIPED_VERTICAL, 
													 GemTypes.GemType.WRAPPED]:
			match_found = check_bomb_color_match(pos1, gem2.color)
	
	# Возвращаем gems обратно
	all_gems[x1][y1] = gem1
	all_gems[x2][y2] = gem2
	
	return match_found

func check_bomb_color_match(pos: Vector2, bomb_color: GemTypes.GemColor) -> bool:
	# Специальная проверка для бомб - могут ли они создать матч по цвету
	var x = int(pos.x)
	var y = int(pos.y)
	
	# Проверяем горизонтальный матч
	var h_match = 0
	# Влево
	for i in range(x - 1, -1, -1):
		if not is_valid_grid_position(Vector2(i, y)) or all_gems[i][y] == null:
			break
		if all_gems[i][y].can_match_with_color(bomb_color):
			h_match += 1
		else:
			break
	# Вправо
	for i in range(x + 1, grid_width):
		if not is_valid_grid_position(Vector2(i, y)) or all_gems[i][y] == null:
			break
		if all_gems[i][y].can_match_with_color(bomb_color):
			h_match += 1
		else:
			break
	
	if h_match >= 2:  # Нужно минимум 2 соседа того же цвета
		return true
	
	# Проверяем вертикальный матч
	var v_match = 0
	# Вверх
	for j in range(y - 1, -1, -1):
		if not is_valid_grid_position(Vector2(x, j)) or all_gems[x][j] == null:
			break
		if all_gems[x][j].can_match_with_color(bomb_color):
			v_match += 1
		else:
			break
	# Вниз
	for j in range(y + 1, grid_height):
		if not is_valid_grid_position(Vector2(x, j)) or all_gems[x][j] == null:
			break
		if all_gems[x][j].can_match_with_color(bomb_color):
			v_match += 1
		else:
			break
	
	if v_match >= 2:
		return true
	
	return false

func check_possible_moves():
	# Ищем возможный ход
	var possible_move = find_possible_move()
	
	if possible_move.is_empty():
		gameover()
		return false
	else:
		reset_hint_timer()
		return true
		
func get_hint() -> Dictionary:
	return find_possible_move()

func show_hint():
	# Визуальная подсказка игроку
	var hint = get_hint()
	if not hint.is_empty():
		var x = int(hint.from.x)
		var y = int(hint.from.y)
		if all_gems[x][y] != null:
			# Можно добавить анимацию мигания или покачивания
			var tween = get_tree().create_tween()
			tween.tween_property(all_gems[x][y], "scale", Vector2(1.2, 1.2), 0.2)
			tween.tween_property(all_gems[x][y], "scale", Vector2(1.0, 1.0), 0.2)

func check_for_matches_once():
	var found_match = false
	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] != null and not all_gems[x][y].matched:
			if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB:
				continue
			if match_at(grid_pos.x, grid_pos.y, all_gems[x][y].color):
				found_match = true
				break

	if found_match:
		player_move_active = false
		find_matches()
	else:
		if state != move:
			change_state(move)
		move_checked = false

func move_gem(from: Vector2, to: Vector2):
	var x1 = int(from.x)
	var y1 = int(from.y)
	var x2 = int(to.x)
	var y2 = int(to.y)
	
	var dot = all_gems[x1][y1]
	all_gems[x1][y1] = null
	all_gems[x2][y2] = dot
	dot.move(grid_to_pixel(to.x, to.y))

func find_special_patterns(match_result: MatchResult) -> bool:
	var found_any = false
	found_any = find_lines_of_length(5, match_result) or found_any
	found_any = find_l_and_t_patterns(match_result) or found_any
	found_any = find_lines_of_length(4, match_result) or found_any
	return found_any

func find_lines_of_length(target_length: int, match_result: MatchResult) -> bool:
	var found_any = false
	var found_lines = []

	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] != null and not all_gems[x][y].matched:
			if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB:
				continue

			var color = all_gems[x][y].color

			var h_line = find_exact_horizontal_line(x, y, color, target_length)
			if h_line.size() == target_length and not is_line_already_found(h_line, found_lines):
				found_lines.append(h_line)
				mark_tiles_matched(h_line)

				check_striped_bombs_in_match(h_line)
				check_wrapped_bombs_in_match(h_line)

				var center_pos = get_smart_line_center(h_line, true)
				var match_type = "line_5" if target_length >= 5 else "line_4"
				match_result.add_match(MatchInfo.new(h_line, match_type))

				if target_length >= 5:
					match_result.add_bonus(center_pos, GemTypes.GemType.COLOR_BOMB, color)
				elif target_length == 4:
					match_result.add_bonus(center_pos, GemTypes.GemType.STRIPED_VERTICAL, color)
				found_any = true

			var v_line = find_exact_vertical_line(x, y, color, target_length)
			if v_line.size() == target_length and not is_line_already_found(v_line, found_lines):
				found_lines.append(v_line)
				mark_tiles_matched(v_line)

				check_striped_bombs_in_match(v_line)
				check_wrapped_bombs_in_match(v_line)

				var center_pos = get_smart_line_center(v_line, false)
				var match_type = "line_5" if target_length >= 5 else "line_4"
				match_result.add_match(MatchInfo.new(v_line, match_type))

				if target_length >= 5:
					match_result.add_bonus(center_pos, GemTypes.GemType.COLOR_BOMB, color)
				elif target_length == 4:
					match_result.add_bonus(center_pos, GemTypes.GemType.STRIPED_HORIZONTAL, color)
				found_any = true

	return found_any

func get_smart_line_center(line: Array, is_horizontal_line: bool) -> Vector2:
	if line.size() >= 5:
		return line[line.size() / 2]

	if player_move_active and player_moves_history.size() > 0:
		var last_move = player_moves_history[-1]
		var player_moved_positions = [last_move.from_pos, last_move.to_pos]

		for player_pos in player_moved_positions:
			if line.has(player_pos):
				return player_pos

	var random_pos = line[randi() % line.size()]
	return random_pos

func find_l_and_t_patterns(match_result: MatchResult) -> bool:
	var found_any = false

	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] != null and not all_gems[x][y].matched:
			if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB:
				continue

			var color = all_gems[x][y].color

			var t_pattern = find_t_pattern_at(x, y, color)
			if t_pattern.size() >= 5:
				mark_tiles_matched(t_pattern)
				check_striped_bombs_in_match(t_pattern)
				check_wrapped_bombs_in_match(t_pattern)

				var center_pos = get_smart_pattern_center(t_pattern, Vector2(x, y))
				match_result.add_match(MatchInfo.new(t_pattern, "T_pattern"))
				match_result.add_bonus(center_pos, GemTypes.GemType.WRAPPED, color)
				found_any = true
				continue

			var l_pattern = find_l_pattern_at(x, y, color)
			if l_pattern.size() >= 5:
				mark_tiles_matched(l_pattern)
				check_striped_bombs_in_match(l_pattern)
				check_wrapped_bombs_in_match(l_pattern)

				var center_pos = get_smart_pattern_center(l_pattern, Vector2(x, y))
				match_result.add_match(MatchInfo.new(l_pattern, "L_pattern"))
				match_result.add_bonus(center_pos, GemTypes.GemType.WRAPPED, color)
				found_any = true

	return found_any

func get_smart_pattern_center(pattern: Array, default_center: Vector2) -> Vector2:
	if player_move_active and player_moves_history.size() > 0:
		var last_move = player_moves_history[-1]
		var player_moved_positions = [last_move.from_pos, last_move.to_pos]

		for player_pos in player_moved_positions:
			if pattern.has(player_pos):
				return player_pos

	return default_center

func find_basic_matches(match_result: MatchResult) -> bool:
	var found_any = false

	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] != null and not all_gems[x][y].matched:
			if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB:
				continue

			var current_color = all_gems[x][y].color
			var i = grid_pos.x
			var j = grid_pos.y

			var left_pos = Vector2(i - 1, j)
			var right_pos = Vector2(i + 1, j)
			if is_valid_grid_position(left_pos) && is_valid_grid_position(right_pos):
				var xl = int(left_pos.x)
				var yl = int(left_pos.y)
				var xr = int(right_pos.x)
				var yr = int(right_pos.y)
				if all_gems[xl][yl] != null && all_gems[xr][yr] != null:
					if (all_gems[xl][yl].candy_type != GemTypes.GemType.COLOR_BOMB and
						all_gems[xr][yr].candy_type != GemTypes.GemType.COLOR_BOMB):
						if not all_gems[xl][yl].matched and not all_gems[xr][yr].matched:
							if all_gems[xl][yl].can_match_with_color(current_color) && all_gems[xr][yr].can_match_with_color(current_color):
								match_and_destroy(all_gems[xl][yl])
								match_and_destroy(all_gems[x][y])
								match_and_destroy(all_gems[xr][yr])
								var match_positions = [left_pos, grid_pos, right_pos]
								match_result.add_match(MatchInfo.new(match_positions, "basic_3"))

								check_striped_bombs_in_match(match_positions)
								check_wrapped_bombs_in_match(match_positions)
								found_any = true

			var up_pos = Vector2(i, j - 1)
			var down_pos = Vector2(i, j + 1)
			if is_valid_grid_position(up_pos) && is_valid_grid_position(down_pos):
				var xu = int(up_pos.x)
				var yu = int(up_pos.y)
				var xd = int(down_pos.x)
				var yd = int(down_pos.y)
				if all_gems[xu][yu] != null && all_gems[xd][yd] != null:
					if (all_gems[xu][yu].candy_type != GemTypes.GemType.COLOR_BOMB and
						all_gems[xd][yd].candy_type != GemTypes.GemType.COLOR_BOMB):
						if not all_gems[xu][yu].matched and not all_gems[xd][yd].matched:
							if all_gems[xu][yu].can_match_with_color(current_color) && all_gems[xd][yd].can_match_with_color(current_color):
								match_and_destroy(all_gems[xu][yu])
								match_and_destroy(all_gems[x][y])
								match_and_destroy(all_gems[xd][yd])
								var match_positions = [up_pos, grid_pos, down_pos]
								match_result.add_match(MatchInfo.new(match_positions, "basic_3"))

								check_striped_bombs_in_match(match_positions)
								check_wrapped_bombs_in_match(match_positions)
								found_any = true

	return found_any

func find_matches():
	var match_result = MatchResult.new()

	wrapped_bombs_to_activate.clear()
	striped_bombs_to_activate.clear()

	find_special_patterns(match_result)
	find_basic_matches(match_result)

	handle_color_bomb_activation(match_result)
	handle_bomb_activations(match_result)

	if match_result.has_matches():
		process_matches(match_result)
	else:
		destroy_matches()

func handle_color_bomb_activation(match_result: MatchResult):
	if color_bomb_move_made:
		activate_color_bomb_safe(color_bomb_target_color, color_bomb_target_type, color_bomb_position)
		match_result.found_match = true
		color_bomb_move_made = false
		color_bomb_target_type = GemTypes.GemType.GEM
		color_bomb_position = Vector2(-1, -1)

func handle_bomb_activations(match_result: MatchResult):
	if striped_bombs_to_activate.size() > 0:
		for bomb_pos in striped_bombs_to_activate:
			activate_striped_bomb(bomb_pos)
		striped_bombs_to_activate.clear()
		match_result.found_match = true

	if wrapped_bombs_to_activate.size() > 0:
		for bomb_pos in wrapped_bombs_to_activate:
			activate_wrapped_bomb(bomb_pos)
		wrapped_bombs_to_activate.clear()
		match_result.found_match = true

func process_matches(match_result: MatchResult):
	process_scoring(match_result.matches)

	for bonus in match_result.bonus_spawns:
		spawn_bonus_item(bonus.pos, bonus.type, bonus.color)

	change_state(wait)
	destroy_timer.start()

func process_scoring(matches: Array):
	var total_score_to_add = 0
	var match_count = matches.size()

	if player_move_active:
		combo_level = 1.0
		moves_count += 1
		player_move_active = false
	else:
		combo_level += 0.5 * match_count
	for match_info in matches:
		add_score(match_info.points)

func add_score(score_to_add: int):
	score += int(score_to_add * combo_level)
	score_changed.emit(score)
	check_level_completion()

func mark_tiles_matched(tiles: Array):
	for pos in tiles:
		var x = int(pos.x)
		var y = int(pos.y)
		if all_gems[x][y] != null:
			match_and_destroy(all_gems[x][y])

func find_t_pattern_at(center_x: int, center_y: int, color: GemTypes.GemColor) -> Array:
	var pattern = []
	var center_pos = Vector2(center_x, center_y)

	var t_variants = [
		{main_dir = "up", cross_dir = "horizontal"},
		{main_dir = "down", cross_dir = "horizontal"},
		{main_dir = "left", cross_dir = "vertical"},
		{main_dir = "right", cross_dir = "vertical"}
	]

	for variant in t_variants:
		var main_line = [center_pos]
		var cross_line = []

		if variant.main_dir == "up":
			var pos = Vector2(center_x, center_y - 1)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						main_line.insert(0, pos)
						pos.y -= 1
					else:
						break
				else:
					break
		elif variant.main_dir == "down":
			var pos = Vector2(center_x, center_y + 1)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						main_line.append(pos)
						pos.y += 1
					else:
						break
				else:
					break
		elif variant.main_dir == "left":
			var pos = Vector2(center_x - 1, center_y)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						main_line.insert(0, pos)
						pos.x -= 1
					else:
						break
				else:
					break
		elif variant.main_dir == "right":
			var pos = Vector2(center_x + 1, center_y)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						main_line.append(pos)
						pos.x += 1
					else:
						break
				else:
					break

		if variant.cross_dir == "horizontal":
			var pos = Vector2(center_x - 1, center_y)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						cross_line.insert(0, pos)
						pos.x -= 1
					else:
						break
				else:
					break

			pos = Vector2(center_x + 1, center_y)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						cross_line.append(pos)
						pos.x += 1
					else:
						break
				else:
					break
		else:
			var pos = Vector2(center_x, center_y - 1)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						cross_line.insert(0, pos)
						pos.y -= 1
					else:
						break
				else:
					break

			pos = Vector2(center_x, center_y + 1)
			while is_valid_grid_position(pos):
				var px = int(pos.x)
				var py = int(pos.y)
				if all_gems[px][py] != null and not all_gems[px][py].matched:
					if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
						break
					if all_gems[px][py].can_match_with_color(color):
						cross_line.append(pos)
						pos.y += 1
					else:
						break
				else:
					break

		if main_line.size() >= 3 and cross_line.size() >= 2:
			pattern = main_line + cross_line
			break

	return pattern

func find_l_pattern_at(corner_x: int, corner_y: int, color: GemTypes.GemColor) -> Array:
	var pattern = []
	var corner_pos = Vector2(corner_x, corner_y)

	var l_variants = [
		{h_dir = 1, v_dir = 1},
		{h_dir = -1, v_dir = 1},
		{h_dir = 1, v_dir = -1},
		{h_dir = -1, v_dir = -1}
	]

	for variant in l_variants:
		var horizontal = [corner_pos]
		var vertical = []

		var pos = Vector2(corner_x + variant.h_dir, corner_y)
		while is_valid_grid_position(pos):
			var px = int(pos.x)
			var py = int(pos.y)
			if all_gems[px][py] != null and not all_gems[px][py].matched:
				if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
					break
				if all_gems[px][py].can_match_with_color(color):
					horizontal.append(pos)
					pos.x += variant.h_dir
				else:
					break
			else:
				break

		pos = Vector2(corner_x, corner_y + variant.v_dir)
		while is_valid_grid_position(pos):
			var px = int(pos.x)
			var py = int(pos.y)
			if all_gems[px][py] != null and not all_gems[px][py].matched:
				if all_gems[px][py].candy_type == GemTypes.GemType.COLOR_BOMB:
					break
				if all_gems[px][py].can_match_with_color(color):
					vertical.append(pos)
					pos.y += variant.v_dir
				else:
					break
			else:
				break

		if horizontal.size() >= 3 and vertical.size() >= 2:
			pattern = horizontal + vertical
			break

	return pattern

func check_wrapped_bombs_in_match(match_positions: Array):
	for pos in match_positions:
		var x = int(pos.x)
		var y = int(pos.y)
		if all_gems[x][y] != null and all_gems[x][y].candy_type == GemTypes.GemType.WRAPPED:
			if not wrapped_bombs_to_activate.has(pos):
				wrapped_bombs_to_activate.append(pos)

func activate_wrapped_bomb(bomb_pos: Vector2):
	activate_wrapped_bomb_safe(bomb_pos)

func match_and_destroy(item):
	if item != null and not item.matched:
		item.matched = true

		if item.candy_type != GemTypes.GemType.GEM:
			add_bomb_to_activation_queue(item)

		item.destroy()

func add_bomb_to_activation_queue(bomb_candy: Gem):
	if bomb_candy == null or bomb_candy.candy_type == GemTypes.GemType.GEM:
		return

	var bomb_pos = find_candy_position(bomb_candy)
	if bomb_pos == Vector2(-1, -1):
		return

	for queued_bomb in bomb_activation_queue:
		if queued_bomb.position == bomb_pos:
			return

	var bomb_info = {
		"position": bomb_pos,
		"candy": bomb_candy,
		"type": bomb_candy.candy_type,
		"color": bomb_candy.color
	}
	bomb_activation_queue.append(bomb_info)

	if not is_processing_bomb_chain:
		process_bomb_activation_queue()

func find_candy_position(candy: Gem) -> Vector2:
	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] == candy:
			return grid_pos
	return Vector2(-1, -1)

func process_bomb_activation_queue():
	is_processing_bomb_chain = true

	while bomb_activation_queue.size() > 0:
		var bomb_info = bomb_activation_queue.pop_front()
		var bomb_pos = bomb_info.position
		var bomb_type = bomb_info.type
		var bomb_color = bomb_info.color

		if currently_activating_bombs.has(bomb_pos):
			continue

		currently_activating_bombs.append(bomb_pos)

		activate_bomb_by_type(bomb_pos, bomb_type, bomb_color)

		currently_activating_bombs.erase(bomb_pos)

		await get_tree().create_timer(0.05).timeout

	is_processing_bomb_chain = false

func activate_bomb_by_type(bomb_pos: Vector2, bomb_type: GemTypes.GemType, bomb_color: GemTypes.GemColor):
	match bomb_type:
		GemTypes.GemType.STRIPED_HORIZONTAL:
			activate_striped_bomb_safe(bomb_pos, true)
		GemTypes.GemType.STRIPED_VERTICAL:
			activate_striped_bomb_safe(bomb_pos, false)
		GemTypes.GemType.WRAPPED:
			activate_wrapped_bomb_safe(bomb_pos)
		GemTypes.GemType.COLOR_BOMB:
			activate_color_bomb_safe(bomb_color, GemTypes.GemType.GEM, bomb_pos)

func activate_striped_bomb_safe(bomb_pos: Vector2, is_horizontal: bool):
	var destroyed_count = 0
	var bomb_x = int(bomb_pos.x)
	var bomb_y = int(bomb_pos.y)

	if is_horizontal:
		for x in range(grid_width):
			var target_pos = Vector2(x, bomb_y)
			if is_valid_grid_position(target_pos) and all_gems[x][bomb_y] != null:
				if not all_gems[x][bomb_y].matched and target_pos != bomb_pos:
					match_and_destroy(all_gems[x][bomb_y])
					destroyed_count += 1
	else:
		for y in range(grid_height):
			var target_pos = Vector2(bomb_x, y)
			if is_valid_grid_position(target_pos) and all_gems[bomb_x][y] != null:
				if not all_gems[bomb_x][y].matched and target_pos != bomb_pos:
					match_and_destroy(all_gems[bomb_x][y])
					destroyed_count += 1

	var bonus_score = destroyed_count * 60
	add_score(bonus_score)

func activate_wrapped_bomb_safe(bomb_pos: Vector2):
	var destroyed_count = 0
	var bomb_x = int(bomb_pos.x)
	var bomb_y = int(bomb_pos.y)

	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var target_pos = Vector2(bomb_x + dx, bomb_y + dy)
			var tx = int(target_pos.x)
			var ty = int(target_pos.y)
			if is_valid_grid_position(target_pos) and all_gems[tx][ty] != null:
				if not all_gems[tx][ty].matched and target_pos != bomb_pos:
					match_and_destroy(all_gems[tx][ty])
					destroyed_count += 1
	var bonus_score = destroyed_count * 50
	add_score(bonus_score)

func activate_color_bomb_safe(target_color: GemTypes.GemColor, target_type: GemTypes.GemType = GemTypes.GemType.GEM, bomb_position: Vector2 = Vector2(-1, -1)):
	var destroyed_count = 0

	# Уничтожаем саму цветную бомбу
	if bomb_position != Vector2(-1, -1) and is_valid_grid_position(bomb_position):
		var bx = int(bomb_position.x)
		var by = int(bomb_position.y)
		if all_gems[bx][by] != null and all_gems[bx][by].candy_type == GemTypes.GemType.COLOR_BOMB:
			match_and_destroy(all_gems[bx][by])

	if target_type == GemTypes.GemType.COLOR_BOMB:
		# Обмен двух цветных бомб - уничтожаем всё поле
		for grid_pos in grid_positions:
			var x = int(grid_pos.x)
			var y = int(grid_pos.y)
			if all_gems[x][y] != null and not all_gems[x][y].matched:
				if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB and grid_pos != bomb_position:
					match_and_destroy(all_gems[x][y])
					break
		for grid_pos in grid_positions:
			var x = int(grid_pos.x)
			var y = int(grid_pos.y)
			if all_gems[x][y] != null and not all_gems[x][y].matched:
				var candy = all_gems[x][y]
				match_and_destroy(candy)
				destroyed_count += 1
	else:
		# Обмен с обычным кристаллом - уничтожаем только кристаллы конкретного цвета
		# ВАЖНО: используем прямое сравнение цветов, без ANY
		for grid_pos in grid_positions:
			var x = int(grid_pos.x)
			var y = int(grid_pos.y)
			if all_gems[x][y] != null and not all_gems[x][y].matched:
				var candy = all_gems[x][y]
				# Прямое сравнение цветов - уничтожаем только точное совпадение
				if candy.color == target_color and candy.candy_type != GemTypes.GemType.COLOR_BOMB:
					match_and_destroy(candy)
					destroyed_count += 1

	var bonus_score = destroyed_count * 100
	add_score(bonus_score)

func destroy_matches():
	var was_matched = false
	var color_counts = {}

	reset_hint_timer()

	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] != null:
			if all_gems[x][y].matched:
				var color = all_gems[x][y].color
				var color_string = GemTypes.color_to_string(color)
				if not color_counts.has(color_string):
					color_counts[color_string] = 0
				color_counts[color_string] += 1

	if color_counts.size() > 0:
		for grid_pos in grid_positions:
			var x = int(grid_pos.x)
			var y = int(grid_pos.y)
			if all_gems[x][y] != null:
				if all_gems[x][y].matched:
					was_matched = true
					all_gems[x][y].queue_free()
					all_gems[x][y] = null

		start_physics()
		change_state(move)
	else:
		move_checked = true
		swap_back()

func check_striped_bombs_in_match(match_positions: Array):
	for pos in match_positions:
		var x = int(pos.x)
		var y = int(pos.y)
		if all_gems[x][y] != null and (all_gems[x][y].candy_type == GemTypes.GemType.STRIPED_HORIZONTAL or all_gems[x][y].candy_type == GemTypes.GemType.STRIPED_VERTICAL):
			if not striped_bombs_to_activate.has(pos):
				striped_bombs_to_activate.append(pos)

func activate_striped_bomb(bomb_pos: Vector2):
	var x = int(bomb_pos.x)
	var y = int(bomb_pos.y)
	var bomb = all_gems[x][y]
	if bomb == null:
		return

	var is_horizontal = (bomb.candy_type == GemTypes.GemType.STRIPED_HORIZONTAL)
	activate_striped_bomb_safe(bomb_pos, is_horizontal)

func find_exact_horizontal_line(start_x: int, start_y: int, color: GemTypes.GemColor, target_length: int) -> Array:
	var line = []

	for i in range(target_length):
		var pos = Vector2(start_x + i, start_y)
		if not is_valid_grid_position(pos):
			return []
		var x = int(pos.x)
		var y = int(pos.y)
		if all_gems[x][y] == null or all_gems[x][y].matched:
			return []
		if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB:
			return []
		if not all_gems[x][y].can_match_with_color(color):
			return []
		line.append(pos)

	var next_pos = Vector2(start_x + target_length, start_y)
	if is_valid_grid_position(next_pos):
		var nx = int(next_pos.x)
		var ny = int(next_pos.y)
		if (all_gems[nx][ny] != null and
			not all_gems[nx][ny].matched and all_gems[nx][ny].candy_type != GemTypes.GemType.COLOR_BOMB and
			all_gems[nx][ny].can_match_with_color(color)):
			return []

	return line

func find_exact_vertical_line(start_x: int, start_y: int, color: GemTypes.GemColor, target_length: int) -> Array:
	var line = []

	for i in range(target_length):
		var pos = Vector2(start_x, start_y + i)
		if not is_valid_grid_position(pos):
			return []
		var x = int(pos.x)
		var y = int(pos.y)
		if all_gems[x][y] == null or all_gems[x][y].matched:
			return []
		if all_gems[x][y].candy_type == GemTypes.GemType.COLOR_BOMB:
			return []
		if not all_gems[x][y].can_match_with_color(color):
			return []
		line.append(pos)

	var next_pos = Vector2(start_x, start_y + target_length)
	if is_valid_grid_position(next_pos):
		var nx = int(next_pos.x)
		var ny = int(next_pos.y)
		if (all_gems[nx][ny] != null and
			not all_gems[nx][ny].matched and all_gems[nx][ny].candy_type != GemTypes.GemType.COLOR_BOMB and
			all_gems[nx][ny].can_match_with_color(color)):
			return []

	return line

func is_line_already_found(new_line: Array, found_lines: Array) -> bool:
	for existing_line in found_lines:
		for pos in new_line:
			if existing_line.has(pos):
				return true
	return false

func check_level_completion():
	if is_level_finished:
		return

	if score >= GameManager.target_score:
		is_level_finished = true
		level_clear()
		return

func level_clear():
	is_leveclear = true
	if WinScreen:
		WinScreen.visible = true
	stop_hint_animation()

func gameover():
	is_gameover = true
	if GameOverScreen:
		GameOverScreen.visible = true
	stop_hint_animation()
	GameManager.game_over()

func start_new_level():
	score = 0
	combo_level = 1.0
	moves_count = 0
	is_level_finished = false
	is_leveclear = false
	
	player_moves_history.clear()
	
	color_bomb_move_made = false
	color_bomb_position = Vector2(-1, -1)
	wrapped_bombs_to_activate.clear()
	striped_bombs_to_activate.clear()
	bomb_activation_queue.clear()
	currently_activating_bombs.clear()
	is_processing_bomb_chain = false
	
	clear_all_gems()
	
	spawn_gems()  # Теперь с проверкой и анимацией
	
	score_changed.emit(score)
	level_changed.emit(GameManager.level)
	
	# Не запускаем физику сразу - она запустится после анимации
	# start_physics()
	# change_state(move)

func clear_all_gems():
	for grid_pos in grid_positions:
		var x = int(grid_pos.x)
		var y = int(grid_pos.y)
		if all_gems[x][y] != null:
			all_gems[x][y].queue_free()
			all_gems[x][y] = null

func restart_level():
	score = 0
	combo_level = 1.0
	moves_count = 0
	is_level_finished = false
	is_gameover = false
	
	if GameOverScreen:
		GameOverScreen.visible = false
	
	player_moves_history.clear()
	color_bomb_move_made = false
	color_bomb_position = Vector2(-1, -1)
	wrapped_bombs_to_activate.clear()
	striped_bombs_to_activate.clear()
	bomb_activation_queue.clear()
	currently_activating_bombs.clear()
	is_processing_bomb_chain = false
	
	clear_all_gems()
	spawn_gems()
	
	score_changed.emit(score)
	
	start_physics()
	change_state(move)

func check_horizontal_match_full(pos: Vector2, color: GemTypes.GemColor) -> bool:
	var x = int(pos.x)
	var y = int(pos.y)
	
	# Считаем соседей слева
	var left_count = 0
	for i in range(x - 1, -1, -1):
		if not is_valid_grid_position(Vector2(i, y)):
			break
		if all_gems[i][y] == null or all_gems[i][y].matched:
			break
		if all_gems[i][y].candy_type == GemTypes.GemType.COLOR_BOMB:
			break
		if all_gems[i][y].can_match_with_color(color):
			left_count += 1
		else:
			break
	
	# Считаем соседей справа
	var right_count = 0
	for i in range(x + 1, grid_width):
		if not is_valid_grid_position(Vector2(i, y)):
			break
		if all_gems[i][y] == null or all_gems[i][y].matched:
			break
		if all_gems[i][y].candy_type == GemTypes.GemType.COLOR_BOMB:
			break
		if all_gems[i][y].can_match_with_color(color):
			right_count += 1
		else:
			break
	
	# Нужно минимум 2 соседа (слева + справа + сам = 3)
	return (left_count + right_count) >= 2

func check_vertical_match_full(pos: Vector2, color: GemTypes.GemColor) -> bool:
	var x = int(pos.x)
	var y = int(pos.y)
	
	# Считаем соседей сверху
	var up_count = 0
	for j in range(y - 1, -1, -1):
		if not is_valid_grid_position(Vector2(x, j)):
			break
		if all_gems[x][j] == null or all_gems[x][j].matched:
			break
		if all_gems[x][j].candy_type == GemTypes.GemType.COLOR_BOMB:
			break
		if all_gems[x][j].can_match_with_color(color):
			up_count += 1
		else:
			break
	
	# Считаем соседей снизу
	var down_count = 0
	for j in range(y + 1, grid_height):
		if not is_valid_grid_position(Vector2(x, j)):
			break
		if all_gems[x][j] == null or all_gems[x][j].matched:
			break
		if all_gems[x][j].candy_type == GemTypes.GemType.COLOR_BOMB:
			break
		if all_gems[x][j].can_match_with_color(color):
			down_count += 1
		else:
			break
	
	# Нужно минимум 2 соседа (сверху + снизу + сам = 3)
	return (up_count + down_count) >= 2

func setup_hint_system():
	hint_timer = Timer.new()
	hint_timer.set_wait_time(HINT_DELAY)
	hint_timer.connect("timeout", _on_hint_timer_timeout)
	add_child(hint_timer)
	hint_timer.start()

func _on_hint_timer_timeout():
	show_automated_hint()

func show_automated_hint():
	var possible_move = find_possible_move()
	if possible_move.is_empty():
		return
	
	# Останавливаем предыдущую подсказку если она есть
	stop_hint_animation()
	
	# Находим gem который нужно подсветить
	var hint_pos = possible_move.from
	var x = int(hint_pos.x)
	var y = int(hint_pos.y)
	
	if all_gems[x][y] != null:
		hint_gem = all_gems[x][y]
		start_hint_animation()

func start_hint_animation():
	if hint_gem == null:
		return
		
	is_showing_hint = true
	
	# Создаем циклическую анимацию увеличения и уменьшения
	hint_tween = get_tree().create_tween()
	hint_tween.set_loops()  # Бесконечный цикл
	
	# Увеличиваем на 10%
	hint_tween.tween_property(hint_gem, "scale", Vector2(HINT_SCALE_MULTIPLIER, HINT_SCALE_MULTIPLIER), 0.5)
	hint_tween.tween_property(hint_gem, "scale", Vector2(1.0, 1.0), 0.5)
	
	# Небольшая пауза между циклами
	hint_tween.tween_interval(0.3)

func stop_hint_animation():
	if hint_tween != null:
		hint_tween.kill()
		hint_tween = null
	
	if hint_gem != null:
		# Возвращаем масштаб к нормальному
		hint_gem.scale = Vector2(1.0, 1.0)
		hint_gem = null
	
	is_showing_hint = false

func reset_hint_timer():
	if hint_timer != null:
		hint_timer.stop()
		stop_hint_animation()
		hint_timer.start()

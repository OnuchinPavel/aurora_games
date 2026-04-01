extends TileMapLayer
class_name Tetrix

@onready var piece = preload("res://scenes/piece.tscn")
@onready var nextFigureTileMap: TileMapLayer = $NextFigure/NextFigureTileMap
@onready var holdFigureTileMap: TileMapLayer = $HoldFigure/HoldFigureTileMap  # Новый TileMap для hold
@onready var gameOverScreen: Node2D = $GameOver
@export var previewTileMap: TileMapLayer

const lower_bounds = Vector2i(-5, -9)
const upper_bounds = Vector2i(4, 10)

var entry_point = Vector2i(lower_bounds.x + ((upper_bounds.x - lower_bounds.x) / 2 + 1), lower_bounds.y)
var next_figure_point = Vector2i(0, 0)
var hold_figure_point = Vector2i(0, 0)  # Точка для отрисовки hold фигуры

var current_piece: Piece

var current_next_figure: Array
var current_next_figure_tile_number: int
var old_next_figure: Array

var current_hold_figure: Array
var current_hold_figure_tile_number: int
var old_hold_figure: Array

var can_use_hold: bool = true  # Флаг: можно ли использовать hold в этом падении

var rows_to_clear = []
var blocks_to_clear = []
var animation_timer = 0.0
var animation_started = false

var piece_generator: PieceGenerator = PieceGenerator.new()

signal lines_cleared(amount:int)
signal hold_used()  # Сигнал для обновления UI



func _ready():
	randomize()
	piece_generator.initialize()
	spawn_piece()


func _process(delta):
	if rows_to_clear.size() > 0:
		block_remove_animation_step(delta)



func block_remove_animation_step(delta):
	if !animation_started and blocks_to_clear.size() == 0:
		for x in range(lower_bounds.x, upper_bounds.x + 1):
			blocks_to_clear.append(x)
		animation_started = true
	
	animation_timer += delta
	
	if animation_timer >= 0.08: 	#this number controls at which speed blocks get removed
		animation_timer = 0
		for y in rows_to_clear:
			set_cell(Vector2i(blocks_to_clear.front(),y), 0, Vector2i(0, 0), 0)
			set_cell(Vector2i(blocks_to_clear.back(),y), 0, Vector2i(0, 0), 0)
		blocks_to_clear.pop_front()
		blocks_to_clear.pop_back()
	
	if animation_started and blocks_to_clear.size() == 0: 	#Animation has finished
		for i in rows_to_clear:
			push_down_rows(i)
		
		# Проверяем perfect clear
		var lines_count = rows_to_clear.size()
		rows_to_clear = []
		animation_started = false
			
		check_and_apply_perfect_clear(lines_count)
		spawn_piece()



func set_next_figure_piece():
	var next = piece_generator.get_next_piece()
	current_next_figure = next["cells"]
	current_next_figure_tile_number = next["id"]
	
	for pos in old_next_figure:
		nextFigureTileMap.set_cell(next_figure_point + pos, -1, Vector2i(0, 0), 0)
	
	match current_next_figure_tile_number:
		0: nextFigureTileMap.position = Vector2(0, 18)
		1: nextFigureTileMap.position = Vector2(-18, -6)
		2: nextFigureTileMap.position = Vector2(-18, -6)
		3: nextFigureTileMap.position = Vector2(0, -6)
		4: nextFigureTileMap.position = Vector2(-18, -6)
		5: nextFigureTileMap.position = Vector2(-18, -6)
		6: nextFigureTileMap.position = Vector2(-18, -6)
	
	for pos in current_next_figure:
		nextFigureTileMap.set_cell(next_figure_point + pos, 1, Vector2i(current_next_figure_tile_number, 0))
	
	old_next_figure = [] + current_next_figure


func set_hold_figure_piece():
	var hold = piece_generator.get_hold_piece()
	
	# Очищаем старую hold фигуру
	for pos in old_hold_figure:
		holdFigureTileMap.set_cell(hold_figure_point + pos, -1, Vector2i(0, 0), 0)
	
	if hold["has_piece"]:
		current_hold_figure = hold["cells"]
		current_hold_figure_tile_number = hold["id"]
		
		# Позиционируем hold фигуру аналогично next
		match current_hold_figure_tile_number:
			0: holdFigureTileMap.position = Vector2(0, 18)
			1: holdFigureTileMap.position = Vector2(-18, -6)
			2: holdFigureTileMap.position = Vector2(-18, -6)
			3: holdFigureTileMap.position = Vector2(0, -6)
			4: holdFigureTileMap.position = Vector2(-18, -6)
			5: holdFigureTileMap.position = Vector2(-18, -6)
			6: holdFigureTileMap.position = Vector2(-18, -6)
		
		for pos in current_hold_figure:
			holdFigureTileMap.set_cell(hold_figure_point + pos, 1, Vector2i(current_hold_figure_tile_number, 0))
		
		old_hold_figure = [] + current_hold_figure
	else:
		current_hold_figure = []
		old_hold_figure = []

func spawn_piece():
	current_piece = piece.instantiate()
	add_child(current_piece)

	var current = piece_generator.get_current_piece()
	current_piece.current_cells = current["cells"]
	current_piece.tile_number = current["id"]
	current_piece.old_cells = [] + current["cells"]
	
	current_piece.old_position = entry_point
	current_piece.current_position = entry_point
	
	current_piece.initialize()
	
	current_piece.piece_moved.connect(_on_piece_moved)
	#current_piece.tree_exiting.connect(_on_piece_locked)
	current_piece.hold_requested.connect(_on_hold_requested)  # Подключаем новый сигнал
	
	check_for_failure()
	render_piece()
	set_next_figure_piece()
	set_hold_figure_piece()  # Обновляем отображение hold
	update_piece_preview()
	
	can_use_hold = true  # Разрешаем использовать hold для новой фигуры


func _on_hold_requested():
	if not can_use_hold:
		return  # Нельзя использовать hold дважды за одно падение
	
	can_use_hold = false  # Запрещаем использовать hold до следующей фигуры
	
	# Удаляем текущую фигуру с поля
	for pos in current_piece.current_cells:
		if (current_piece.current_position + pos).y >= lower_bounds.y:
			set_cell(current_piece.current_position + pos, 0, Vector2i(0, 0), 0)

	clear_preview()
	
	# Останавливаем таймеры и удаляем текущую фигуру
	current_piece.stop_timers()
	current_piece.queue_free()
	
	# Меняем фигуры местами
	var new_piece_data = piece_generator.swap_with_hold()
	
	# Создаём новую фигуру
	current_piece = piece.instantiate()
	add_child(current_piece)
	
	current_piece.current_cells = new_piece_data["cells"]
	current_piece.tile_number = new_piece_data["id"]
	current_piece.old_cells = [] + new_piece_data["cells"]
	
	current_piece.old_position = entry_point
	current_piece.current_position = entry_point
	
	current_piece.initialize()
	
	current_piece.piece_moved.connect(_on_piece_moved)
	current_piece.hold_requested.connect(_on_hold_requested)
	
	render_piece()
	set_hold_figure_piece()  # Обновляем отображение hold
	set_next_figure_piece()
	update_piece_preview()
	
	hold_used.emit()  # Сигнализируем об использовании hold


func check_for_failure():
	for pos in current_piece.current_cells:
		if get_cell_source_id(current_piece.current_position + pos) == 2:
			game_over()

func game_over():
	current_piece.queue_free()
	
	gameOverScreen.modulate.a = 0.1
	gameOverScreen.scale = Vector2(0.3, 0.3)
	gameOverScreen.visible = true
	
	var tween = create_tween()
	tween.set_parallel(true)
	
	tween.tween_property(gameOverScreen, "modulate:a", 1.0, 0.5)
	
	tween.tween_property(gameOverScreen, "scale", Vector2(1, 1), 0.5)\
		.set_trans(Tween.TRANS_BACK)\
		.set_ease(Tween.EASE_OUT)
		
	$GameOver/BestScore.text = "ЛУЧШИЙ\n" + str(GlobalStats.best_score)
	$GameOver/Score.text = "ТЕКУЩИЙ\n" + str(GlobalStats.score)
	GlobalStats.save_game()

func reset_game():
	PycoLog.log_event_by_type("reset", {
		"score": GlobalStats.score,
		"lines": GlobalStats.lines,
		"combo": GlobalStats.combo_count,
		"level": GlobalStats.level,
	})
	GlobalStats.level = 0
	GlobalStats.lines = 0
	GlobalStats.score = 0
	GlobalStats.score_changed.emit()
	GlobalStats.reset_piece_bag()
	gameOverScreen.visible = false
	piece_generator.initialize()
	can_use_hold = true
	lines_cleared.emit(0)
	
	# Очищаем hold фигуру
	for pos in old_hold_figure:
		holdFigureTileMap.set_cell(hold_figure_point + pos, -1, Vector2i(0, 0), 0)
	old_hold_figure = []
	
	for y in range(lower_bounds.y, upper_bounds.y + 1):
		for x in range(lower_bounds.x, upper_bounds.x + 1):
			set_cell(Vector2i(x, y), 0, Vector2i(0, 0), 0)
	spawn_piece()



func _on_piece_moved(direction: Vector2i):
	# Проверяем, что current_piece существует и не удален
	if not current_piece or not is_instance_valid(current_piece):
		return
	
	# Если это поворот (direction == 0,0), пробуем wall kicks
	if direction == Vector2i(0, 0):
		if not try_wall_kicks():
			# Если wall kicks не помогли, откатываем поворот
			current_piece.current_cells = [] + current_piece.old_cells
			# ВАЖНО: всё равно рендерим, чтобы стереть артефакты
			render_piece()
		else:
			# Поворот удался, сохраняем новое состояние
			render_piece()
			current_piece.old_cells = [] + current_piece.current_cells
			current_piece.old_position = current_piece.current_position
			update_piece_preview()
		return
	
	# Обычное движение (не поворот)
	if is_position_valid():
		render_piece()
		current_piece.old_position = current_piece.current_position
		current_piece.old_cells = [] + current_piece.current_cells
		update_piece_preview()
	else:
		current_piece.current_position = current_piece.old_position
		current_piece.current_cells = [] + current_piece.old_cells
		if direction == Vector2i.DOWN:
			lock_piece()


func lock_piece():
	# Получаем данные о drop до удаления фигуры
	var soft_drop_score = current_piece.soft_drop_cells * 1
	var hard_drop_score = current_piece.hard_drop_cells * 2
	
	for pos in current_piece.current_cells:
		if current_piece.current_position.y + pos.y >= lower_bounds.y:
			set_cell(current_piece.current_position + pos, 2, Vector2i(current_piece.tile_number, 0))
	
	current_piece.stop_timers()
	
	# Добавляем очки за drop
	if soft_drop_score > 0:
		GlobalStats.add_score(soft_drop_score)
	if hard_drop_score > 0:
		GlobalStats.add_score(hard_drop_score)
	
	current_piece.queue_free()
	
	var full_rows = check_rows()
	if full_rows.size() > 0:
		GlobalStats.lines += full_rows.size()
		lines_cleared.emit(full_rows.size())
		rows_to_clear = full_rows
		piece_generator.advance_queue()
		
		# Проверяем perfect clear после очистки линий
		# Используем отложенный вызов, чтобы проверка произошла после анимации
		await get_tree().create_timer(0.0).timeout
		check_and_apply_perfect_clear(full_rows.size())
	else:
		# Линии не очищены - сбрасываем комбо
		GlobalStats.reset_combo()
		GlobalStats.add_score(5 + GlobalStats.level)  # score for block placed
		piece_generator.advance_queue()
		spawn_piece()
		
func check_and_apply_perfect_clear(lines_cleared: int):
	# Проверяем, остались ли блоки на поле
	var has_blocks = false
	for y in range(lower_bounds.y, upper_bounds.y + 1):
		for x in range(lower_bounds.x, upper_bounds.x + 1):
			if get_cell_source_id(Vector2i(x, y)) == 2:
				has_blocks = true
				break
		if has_blocks:
			break
	
	# Если блоков не осталось - это perfect clear!
	var is_perfect_clear = !has_blocks
	
	# Применяем очки с учетом perfect clear
	GlobalStats.calculate_score(lines_cleared, is_perfect_clear)


func check_rows() -> Array:
	var full_rows = []
	for y in range(lower_bounds.y, upper_bounds.y +1):
		var found_empty = false
		for x in range(lower_bounds.x, upper_bounds.x + 1):
			if get_cell_source_id(Vector2i(x, y)) != 2:
				found_empty = true
		if not found_empty:
			#if $SoundCheckbox.button_pressed:
				#$RowClearPlayer.play()
			full_rows.append(y)
	return full_rows



func push_down_rows(full_row):
	for y in range(full_row, lower_bounds.y -1, -1):
		for x in range(lower_bounds.x, upper_bounds.x + 1):
			var target_id = get_cell_source_id(Vector2i(x, y - 1))
			var target_alternative = get_cell_atlas_coords(Vector2i(x, y - 1))
			if target_id == -1:
				target_id = 0
				target_alternative = Vector2i.ZERO
			set_cell(Vector2i(x,y), target_id, target_alternative, 0)



func is_position_valid() -> bool:
	# Проверяем, что current_piece существует и не удален
	if not current_piece or not is_instance_valid(current_piece):
		return false
		
	for pos in current_piece.current_cells:
		var id = get_cell_source_id(current_piece.current_position + pos)
		#allow clipping through upper end of board. id 2: locked tiles, id -1: Empty tiles
		if (current_piece.current_position + pos).y >= lower_bounds.y and (id == 2 or id == -1):
			return false
		if (current_piece.current_position + pos).x < lower_bounds.x or (current_piece.current_position + pos).x > upper_bounds.x:
			return false
	return true


func render_piece():
	for pos in current_piece.old_cells:
		#dont render cells which are above board (through rotating)
		if (current_piece.old_position + pos).y >= lower_bounds.y:
			set_cell(current_piece.old_position + pos, 0, Vector2i(0, 0), 0)
	
	for pos in current_piece.current_cells:
		#dont render cells which are above board (through rotating)
		if (current_piece.current_position + pos).y >= lower_bounds.y:
			set_cell(current_piece.current_position + pos, 1, Vector2i(current_piece.tile_number, 0), 0)


func update_piece_preview():
	# Очищаем старое превью
	clear_preview()
	
	# Проверяем, что current_piece существует
	if not current_piece or not is_instance_valid(current_piece):
		return
	
	# Копируем текущую позицию и ячейки для расчёта
	var preview_position = current_piece.current_position
	var preview_cells = current_piece.current_cells
	
	# Падаем вниз пока не упрёмся в преграду
	while is_position_valid_for_preview(preview_position, preview_cells):
		preview_position += Vector2i.DOWN
	
	# Отступаем на одну клетку назад (последняя валидная позиция)
	preview_position -= Vector2i.DOWN
	
	# Рисуем превью с id=5
	for pos in preview_cells:
		if (preview_position + pos).y >= lower_bounds.y:
			previewTileMap.set_cell(preview_position + pos, 5, Vector2i(0, 0))

func clear_preview():
	# Очищаем все ячейки превью
	for y in range(lower_bounds.y, upper_bounds.y + 1):
		for x in range(lower_bounds.x, upper_bounds.x + 1):
			if previewTileMap.get_cell_source_id(Vector2i(x, y)) == 5:
				previewTileMap.set_cell(Vector2i(x, y), -1, Vector2i(0, 0), 0)


func is_position_valid_for_preview(position: Vector2i, cells: Array) -> bool:
	# Проверяет, может ли фигура быть в этой позиции (для превью)
	for pos in cells:
		var check_pos = position + pos
		var id = get_cell_source_id(check_pos)
		
		# Если это заблокированная клетка (id == 2), это препятствие
		if id == 2:
			return false
		
		# Если за границами по горизонтали
		if check_pos.x < lower_bounds.x or check_pos.x > upper_bounds.x:
			return false
		
		# Если ниже нижней границы (пол игры)
		if check_pos.y > upper_bounds.y:
			return false
	
	return true


func _on_new_game_button_button_down() -> void:
	reset_game()
	#get_tree().reload_current_scene()

func try_wall_kicks() -> bool:
	# Проверяем, что current_piece существует
	if not current_piece or not is_instance_valid(current_piece):
		return false
	
	# Проверяем текущую позицию
	if is_position_valid():
		return true
	
	# Список смещений для wall kicks (стандартная система SRS)
	# Пробуем: право, лево, право+вниз, лево+вниз, право+вверх, лево+вверх
	var kick_offsets = [
		Vector2i(1, 0),   # право
		Vector2i(-1, 0),  # лево
		Vector2i(2, 0),   # право x2
		Vector2i(-2, 0),  # лево x2
		Vector2i(0, -1),  # вверх
		Vector2i(1, -1),  # право+вверх
		Vector2i(-1, -1), # лево+вверх
		Vector2i(0, -2),  # вверх x2
	]
	
	var original_position = current_piece.current_position
	
	# Пробуем каждое смещение
	for offset in kick_offsets:
		current_piece.current_position = original_position + offset
		if is_position_valid():
			# Нашли валидную позицию!
			return true
	
	# Никакое смещение не помогло, возвращаемся к исходной позиции
	current_piece.current_position = original_position
	return false

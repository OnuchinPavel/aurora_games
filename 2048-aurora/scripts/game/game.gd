class_name Game
extends CanvasLayer

const InputAction = preload("res://scripts/game/controls/input_action.gd").InputAction


@onready var grid_container: GridContainer = $Grid/Container
@onready var board: Board = Board.new(self, $TileContainer)
var freeze: bool = false
var score: int = 0: 
	set(value):
		var change: int = value - score
		score = value
		if SaveSystem.data.best_score < score:
			SaveSystem.data.best_score = score
			SaveSystem.save_data()
			GameEvents.best_score_changed.emit(score)

		GameEvents.score_changed.emit(value, change)

@export var base_screen_size := Vector2(720, 960) 

func _ready() -> void:
	var screen_size = get_viewport().get_visible_rect().size
	var scale_factor = calculate_scale(screen_size)

	scale = Vector2(scale_factor, scale_factor)
	
	# offset.x остается как есть он правильный
	offset.x = -(base_screen_size.x * (scale_factor - 1) * scale_factor / 2)
	
	# Определяем соотношение сторон
	var screen_aspect = screen_size.x / screen_size.y
	var base_aspect = base_screen_size.x / base_screen_size.y
	if screen_aspect > base_aspect * 0.95:
		# Используем формулу для почти квадратов
		offset.y = -int(base_screen_size.y * (scale_factor - 1) * scale_factor / 2)
	else:
		# Используем стандартную формулу
		offset.y = -int(base_screen_size.y * (scale_factor - 1))

	#var extra = screen_size.y - base_screen_size.y * scale_factor   # свободное место по Y

	#1300
	#offset.y = -(extra / 2) * (screen_size.y / base_screen_size.y)
	#F1100 работает 32 бит 
	#var scale_y_factor = screen_size.y / base_screen_size.y * (scale_factor - 1)
	#print(extra)

	GameEvents.input.connect(on_input)
	board.tile_merged.connect(func(value: int): score += value)

	# Wait for the next frame, grid container items positions are not calculated yet: https://github.com/godotengine/godot/issues/72024
	await get_tree().process_frame
	restart()

#func calculate_scale(screen_size: Vector2) -> float:
	#var base_min = min(base_screen_size.x, base_screen_size.y)
	#var screen_min = min(screen_size.x, screen_size.y)
	#return screen_min / base_min


func calculate_scale(screen_size: Vector2) -> float:
	# Масштабируем по ширине
	return screen_size.x / base_screen_size.x

func game_over() -> void:
	SoundManager.play_game_over()
	GameEvents.game_over.emit()

func restart() -> void:
	freeze = false
	score = 0
	board.restart()
	GameEvents.game_start.emit()

func on_input(action: InputAction) -> void:
	if freeze:
		return

	match action:
		InputAction.SlideUp: slide(false, false)
		InputAction.SlideDown: slide(false, true)
		InputAction.SlideLeft: slide(true, false)
		InputAction.SlideRight: slide(true, true)
		InputAction.Restart: restart()

func slide(horizontal: bool, reverse: bool) -> void:
	var result: SlideResult = board.slide(horizontal, reverse)

	if result.moved or result.merged:
		board.spawn_random_tile(true)
		if !board.is_any_move_possible():
			game_over()

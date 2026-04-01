extends Node2D

const BASE_SCREEN = Vector2(1080, 1920)

@onready var camera: Camera2D = $Camera2D
@onready var game: Node2D = $Game
@onready var tetrix: Tetrix = $Game/TileMap
@onready var pause_screen: Node2D = $PauseMenu

func _notification(what):
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		PycoLog.log_event_by_type("pause", {})
		Engine.max_fps = 2
		pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		PycoLog.log_event_by_type("resume", {})
		Engine.max_fps = 90
		

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 100
	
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
	
	GlobalStats.global_scale = zoom_factor


func pause():
	get_tree().paused = true
	pause_screen.visible = true
	
func resume():
	get_tree().paused = false
	pause_screen.visible = false

func _on_pause_button_button_up() -> void:
	pause()

func _on_resume_button_button_up() -> void:
	resume()

func _on_restart_button_button_up() -> void:
	tetrix.reset_game()
	resume()

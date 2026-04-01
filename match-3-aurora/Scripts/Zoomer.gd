extends Node2D

@onready var camera: Camera2D = $Camera2D
#@onready var ui_node: Node2D = $Header
@onready var back: Sprite2D = $Background

const BASE_SCREEN: Vector2 = Vector2(1080.0, 1920.0)
const BASE_ZOOM: float = 1.0
const UI_TOP_MARGIN: float = 64.0

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 120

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
	
	#var texture_size = back.texture.get_size()
	#var visible_size = screen_size / camera.zoom
	#var scale_x = visible_size.x / texture_size.x
	#var scale_y = visible_size.y / texture_size.y 
	#var final_scale = max(scale_x, scale_y)
	#
	#back.scale = Vector2(final_scale, final_scale)
	#
	##if ui_node:
		##ui_node.scale = Vector2(0.9, 0.9)
		##ui_node.position.y = -(screen_size.y / 2) * (BASE_WIDTH / screen_size.x) + UI_TOP_MARGIN
	##
	await get_tree().process_frame

func _notification(what):
	"""Обработка системных уведомлений"""
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Engine.max_fps = 5
		get_tree().paused = true
		GameManager.save_game()
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		Engine.max_fps = 120
		get_tree().paused = false

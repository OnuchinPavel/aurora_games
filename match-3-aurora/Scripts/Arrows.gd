extends Node2D

@onready var right_arrow = $Right
@onready var left_arrow = $Left

var right_original_pos: Vector2
var left_original_pos: Vector2
var move_distance = 12.0
var tween: Tween

func _ready():
	# Сохраняем исходные позиции
	right_original_pos = right_arrow.position
	left_original_pos = left_arrow.position
	
	# Создаем Tween
	tween = create_tween()
	tween.set_loops() # Бесконечный цикл
	
	# Настраиваем анимацию
	start_animation()

func start_animation():
	# Анимация движения наружу
	tween.tween_method(update_arrows_position, 0.0, move_distance, 1.0)
	tween.tween_method(update_arrows_position, move_distance, 0.0, 1.0)

func update_arrows_position(offset: float):
	right_arrow.position.x = right_original_pos.x + offset
	left_arrow.position.x = left_original_pos.x - offset

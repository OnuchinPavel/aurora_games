extends Node2D
class_name ShuffleButton

signal shuffle_pressed

@onready var sprite: Sprite2D = $Sprite2D
@onready var area: Area2D = $Area2D

var is_visible: bool = true
var is_enabled: bool = true
var animation_tween: Tween = null

func _ready():
	# Подключаем обработчики Area2D
	area.input_event.connect(_on_area_input_event)
	
	# Устанавливаем начальное состояние
	visible = true
	modulate.a = 1.0
	scale = Vector2(1.0, 1.0)

func _on_area_input_event(viewport: Node, event: InputEvent, shape_idx: int):
	"""Обработка кликов по кнопке"""
	if not is_enabled:
		return
		
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			shuffle_pressed.emit()

func hide_animated():
	"""Скрывает кнопку с анимацией"""
	if not is_visible:
		return
	
	is_visible = false
	
	# Останавливаем предыдущую анимацию
	if animation_tween and animation_tween.is_valid():
		animation_tween.kill()
	
	# Отключаем взаимодействие сразу
	is_enabled = false
	
	# Если кнопка уже почти скрыта, завершаем мгновенно
	if modulate.a < 0.1:
		visible = false
		modulate.a = 0.0
		scale = Vector2(0.8, 0.8)
		return
	
	# Создаем анимацию скрытия
	animation_tween = get_tree().create_tween()
	animation_tween.set_parallel(true)
	animation_tween.tween_property(self, "modulate:a", 0.0, 0.15)
	animation_tween.tween_property(self, "scale", Vector2(0.8, 0.8), 0.15)
	
	animation_tween.finished.connect(func():
		visible = false
		animation_tween = null
	)

func show_animated():
	"""Показывает кнопку с анимацией"""
	if is_visible:
		return
	
	is_visible = true
	
	# Останавливаем предыдущую анимацию
	if animation_tween and animation_tween.is_valid():
		animation_tween.kill()
	
	# Делаем кнопку видимой
	visible = true
	
	# Если кнопка уже почти видна, завершаем мгновенно
	if modulate.a > 0.9 and is_enabled:
		modulate.a = 1.0
		scale = Vector2(1.0, 1.0)
		is_enabled = true
		return
	
	# Устанавливаем начальные значения для анимации
	if modulate.a <= 0.8:
		modulate.a = 0.0
		scale = Vector2(0.8, 0.8)
	
	# Создаем анимацию появления
	animation_tween = get_tree().create_tween()
	animation_tween.set_parallel(true)
	animation_tween.tween_property(self, "modulate:a", 1.0, 0.15)
	animation_tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.15)
	
	animation_tween.finished.connect(func():
		is_enabled = true
		animation_tween = null
	)

func show_immediately():
	"""Мгновенно показывает кнопку без анимации"""
	# Останавливаем любые анимации
	if animation_tween and animation_tween.is_valid():
		animation_tween.kill()
		animation_tween = null
	
	# Устанавливаем состояние
	is_visible = true
	is_enabled = true
	visible = true
	modulate.a = 1.0
	scale = Vector2(1.0, 1.0)
	

func hide_immediately():
	"""Мгновенно скрывает кнопку без анимации"""
	# Останавливаем любые анимации
	if animation_tween and animation_tween.is_valid():
		animation_tween.kill()
		animation_tween = null
	
	# Устанавливаем состояние
	is_visible = false
	is_enabled = false
	visible = false
	modulate.a = 0.0
	scale = Vector2(0.8, 0.8)

func set_enabled(enabled: bool):
	"""Включает/отключает кнопку без изменения видимости"""
	is_enabled = enabled

func pause_animations():
	"""Приостанавливает анимации кнопки"""
	if animation_tween and animation_tween.is_valid():
		animation_tween.pause()

func resume_animations():
	"""Возобновляет анимации кнопки"""
	if animation_tween and animation_tween.is_valid():
		animation_tween.play()

func cleanup():
	"""Очищает анимации при удалении"""
	if animation_tween and animation_tween.is_valid():
		animation_tween.kill()
		animation_tween = null

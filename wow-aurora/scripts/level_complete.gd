extends Node2D


signal next_level_requested

@onready var next_button: TextureButton = $NextLevel
@onready var level_label: Label = $NextLevel/Label

func _ready():
	# Подключаем обработчик кнопки
	if next_button:
		next_button.pressed.connect(_on_next_level_pressed)
		next_button.disabled = true
	
	modulate.a = 0
	var tween = get_tree().create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.5)
	
	tween.finished.connect(func():
		if next_button:
			next_button.disabled = false
	)
	
	level_label.text = "УРОВЕНЬ %d" % (GameManager.current_level + 1)


func _on_next_level_pressed():
	"""Обработчик нажатия кнопки следующего уровня"""
	# Блокируем кнопку чтобы избежать двойных нажатий
	if next_button:
		if next_button.disabled:
			return  # НОВОЕ: Дополнительная проверка
		next_button.disabled = true
	
	# НОВОЕ: Делаем экран невидимым сразу
	visible = false
	set_process_mode(Node.PROCESS_MODE_DISABLED)
	
	# Отправляем сигнал главной сцене
	next_level_requested.emit()
	
	queue_free()

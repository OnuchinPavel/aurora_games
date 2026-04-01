extends Node2D
class_name Letter

signal letter_pressed(letter: Letter)
signal letter_entered(letter: Letter)

@export var letter_text: String = ""
@export var is_selected: bool = false

@onready var background: Sprite2D = $Background
@onready var label: Label = $Label
@onready var area: Area2D = $Area2D

var level_color: Color = Color.WHITE
var original_color: Color = Color.WHITE

func _ready():
	# Настраиваем Area2D
	area.input_event.connect(_on_area_input_event)
	area.mouse_entered.connect(_on_area_mouse_entered)
	
	# Сохраняем оригинальный цвет фона
	original_color = background.modulate
	
	# Если letter_text уже установлен, применяем его к label
	if not letter_text.is_empty():
		label.text = letter_text

func set_letter(text: String):
	"""Устанавливает текст буквы"""
	letter_text = text
	# Проверяем готовность label перед установкой текста
	if label:
		label.text = text

func set_level_color(color: Color):
	"""Устанавливает цвет уровня для выделения"""
	level_color = color

func select_letter():
	"""Выделяет букву"""
	if not is_selected:
		is_selected = true
		background.visible = true
		background.modulate = level_color
		
		if label.label_settings:
			var new_settings = label.label_settings.duplicate()
			new_settings.font_color = Color.WHITE
			label.label_settings = new_settings
		else:
			label.modulate = Color.WHITE

func deselect_letter():
	"""Снимает выделение с буквы"""
	if is_selected:
		is_selected = false
		background.visible = false
		background.modulate = original_color
		if label.label_settings:
			var new_settings = label.label_settings.duplicate()
			new_settings.font_color = Color.BLACK
			label.label_settings = new_settings
		else:
			label.modulate = Color.BLACK

func get_center_position() -> Vector2:
	"""Возвращает центральную позицию буквы в глобальных координатах"""
	return global_position

func _on_area_input_event(viewport: Node, event: InputEvent, shape_idx: int):
	"""Обработка кликов по букве"""
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			letter_pressed.emit(self)

func _on_area_mouse_entered():
	"""Обработка наведения мыши/пальца на букву"""
	letter_entered.emit(self)

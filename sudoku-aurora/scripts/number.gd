extends TextureButton
class_name Number

@export var number: int = 0
@export var press_scale: float = 0.85
@export var press_duration: float = 0.1

@onready var label_settings = $NumberLabel.label_settings
@onready var count_label_settings = $Count.label_settings

const back_normal = preload("res://assets/SelectNumber.png")
const back_pencil = preload("res://assets/SelectNumberDeactivate.png")
const font_color_normal = Color("#2559bf")
const font_color_pencil = Color("#7D8087")
const count_font_color_normal = Color("#2e3136")
const count_font_color_pencil = Color("#7D8087")

signal number_pressed(number: int)

func _ready() -> void:
	$NumberLabel.text = str(number)
	
	pivot_offset = size / 2

func update_count(new_value: int) -> void:
	$Count.text = str(new_value)

func set_new_number(num: int) -> void:
	number = num
	$NumberLabel.text = str(number)

func set_count(new_count: int) -> void:
	$Count.text = str(new_count)
	if new_count <= 0:
		self.hide()
	else:
		self.show()

func normal_mode() -> void:
	label_settings.font_color = font_color_normal
	count_label_settings.font_color = count_font_color_normal
	texture_normal = back_normal
	
func pencil_mode() -> void:
	label_settings.font_color = font_color_pencil
	count_label_settings.font_color = count_font_color_pencil
	texture_normal = back_pencil

func _on_pressed() -> void:
	print("Number ", number, " clicked!")
	number_pressed.emit(number)
	
	# Анимация нажатия
	var tween = create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_OUT)
	
	tween.tween_property(self, "scale", Vector2(press_scale, press_scale), press_duration)
	tween.tween_property(self, "scale", Vector2(1.0, 1.0), press_duration)

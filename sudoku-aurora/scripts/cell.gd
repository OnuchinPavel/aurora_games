extends Area2D
class_name Cell

@onready var label_settings = $Label.label_settings
@onready var pencil: Node2D = $Pencil

const texture_normal = preload("res://assets/cell/normal.svg")
const texture_pressed = preload("res://assets/cell/pressed.svg")
const texture_highligted = preload("res://assets/cell/highlight.svg")

const font_normal: LabelSettings = preload("res://font_cell.tres")
const font_right: LabelSettings = preload("res://font_cell_right.tres") 
const font_error: LabelSettings = preload("res://font_cell_error.tres") 


var number: int = -1 
var pos: Vector2i = Vector2i.ONE
var is_editable: bool = true

signal cell_pressed(pos: Vector2i)


func set_number(new_value: int) -> void:
	number = new_value
	if number > 0: 
		$Label.text = str(number)
	else:
		$Label.text = ""
	hide_all_pencil()

func set_right_style():
	$Label.label_settings = font_right

func set_error_style():
	$Label.label_settings = font_error
	
func set_normal_style():
	$Label.label_settings = font_normal

func normal() -> void:
	$Sprite.texture = texture_normal

func pressed() -> void:
	$Sprite.texture = texture_pressed

func highlight() -> void:
	$Sprite.texture = texture_highligted

func set_pencil(value: int) -> void:
	var current: Label = pencil.get_node(str(value))
	current.visible = !current.visible

func hide_all_pencil():
	for c in pencil.get_children():
		c.hide()

func _on_input_event(viewport: Node, event: InputEvent, shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_clicked()
	elif event is InputEventScreenTouch and event.pressed and not event.is_echo():
		_on_clicked()

func _on_clicked():
	print("Cell ", pos, " clicked!")
	cell_pressed.emit(pos)

#Gem.gd
extends Node2D
class_name Gem

@export var color: GemTypes.GemColor = GemTypes.GemColor.BLUE
@export var candy_type: GemTypes.GemType = GemTypes.GemType.GEM

@onready var sprite = get_node("Sprite2D")
var matched = false

func _ready():
	pass
	
func move(target):
	var tween = get_tree().create_tween()
	# Добавляем эффект ускорения при падении
	tween.set_ease(Tween.EASE_IN)
	tween.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(self, 'position', target, 0.15)  # было 0.2

func destroy():
	var tween = get_tree().create_tween()
	var original_scale = scale
	var enlarged_scale = original_scale * 1.15
	
	# Увеличиваем на 15%
	#tween.tween_property(self, 'scale', enlarged_scale, 0.05)
	# Небольшая пауза
	#tween.tween_interval(0.05)
	# Уменьшаем до 0
	tween.tween_property(self, 'scale', Vector2(0, 0), 0.2)

func can_match_with_color(other_color: GemTypes.GemColor) -> bool:
	if color == GemTypes.GemColor.ANY or other_color == GemTypes.GemColor.ANY:
		return true
	return color == other_color

func get_color_string() -> String:
	return GemTypes.color_to_string(color)

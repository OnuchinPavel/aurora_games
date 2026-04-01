extends TextureButton

@export var press_scale: float = 0.85
@export var press_duration: float = 0.1

var tween: Tween

func _ready() -> void:
	pivot_offset = size / 2

func _pressed() -> void:
	tween = create_tween()
	
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_OUT)
	
	tween.tween_property(self, "scale", Vector2(press_scale, press_scale), press_duration)
	tween.tween_property(self, "scale", Vector2(1.0, 1.0), press_duration)

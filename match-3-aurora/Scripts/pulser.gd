extends Sprite2D

@export var pulse_speed: float = 0.8  # Скорость пульсирования (меньше = медленнее)
@export var min_alpha: float = 0.3    # Минимальная прозрачность (0.0 - 1.0)
@export var max_alpha: float = 1.0    # Максимальная прозрачность (0.0 - 1.0)

var time: float = 0.0

#func _ready() -> void:
	# Убедимся, что у спрайта есть модуляция цвета
	#modulate = Color.WHITE

func _process(delta: float) -> void:
	time += delta
	
	# Используем синус для гладкого колебания между min и max
	var alpha = lerp(min_alpha, max_alpha, (sin(time * pulse_speed * PI) + 1.0) / 2.0)
	
	# Применяем альфа к спрайту
	modulate.a = alpha

extends Resource
class_name BackgroundsData

# Словарь с фонами: ключ - название фона, значение - текстура
@export var backgrounds: Dictionary[String, Texture] = {}

# Функция для получения фона по имени
func get_background(name: String) -> Texture2D:
	if backgrounds.has(name):
		return backgrounds[name]
	else:
		return null

# Функция для получения всех доступных названий фонов
func get_background_names() -> Array:
	return backgrounds.keys()

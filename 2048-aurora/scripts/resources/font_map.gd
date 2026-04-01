class_name FontMap
extends Resource

@export var font_size: Dictionary

func get_font_size(value: int) -> int:
	return font_size.get(value, 32)

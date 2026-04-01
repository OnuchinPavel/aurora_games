#GemTypes.gd
extends Node

var possible_gems = [
	preload("res://Scenes/Gem/Blue.tscn"),
	preload("res://Scenes/Gem/Green.tscn"),
	preload("res://Scenes/Gem/Orange.tscn"),
	preload("res://Scenes/Gem/Purple.tscn"),
	preload("res://Scenes/Gem/Red.tscn"),
	preload("res://Scenes/Gem/White.tscn"),
	preload("res://Scenes/Gem/Yellow.tscn"),
]


var color_bomb = preload("res://Scenes/Bombs/ColorBomb.tscn")

var special_candy = {
	GemTypes.GemColor.BLUE  : {
		GemTypes.GemType.STRIPED_HORIZONTAL: preload("res://Scenes/Bombs/Horizontal/BlueH.tscn"),
		GemTypes.GemType.STRIPED_VERTICAL:   preload("res://Scenes/Bombs/Vertical/BlueV.tscn"),
		GemTypes.GemType.WRAPPED:            preload("res://Scenes/Bombs/Wrapped/BlueWrapped.tscn"),
	},
	GemTypes.GemColor.GREEN : {
		GemTypes.GemType.STRIPED_HORIZONTAL: preload("res://Scenes/Bombs/Horizontal/GreenH.tscn"),
		GemTypes.GemType.STRIPED_VERTICAL:   preload("res://Scenes/Bombs/Vertical/GreenV.tscn"),
		GemTypes.GemType.WRAPPED:            preload("res://Scenes/Bombs/Wrapped/GreenWrapped.tscn"),
	},
	GemTypes.GemColor.PURPLE  : {
		GemTypes.GemType.STRIPED_HORIZONTAL: preload("res://Scenes/Bombs/Horizontal/PurpleH.tscn"),
		GemTypes.GemType.STRIPED_VERTICAL:   preload("res://Scenes/Bombs/Vertical/PurpleV.tscn"),
		GemTypes.GemType.WRAPPED:            preload("res://Scenes/Bombs/Wrapped/PurpleWrapped.tscn"),
	},
	GemTypes.GemColor.RED   : {
		GemTypes.GemType.STRIPED_HORIZONTAL: preload("res://Scenes/Bombs/Horizontal/RedH.tscn"),
		GemTypes.GemType.STRIPED_VERTICAL:   preload("res://Scenes/Bombs/Vertical/RedV.tscn"),
		GemTypes.GemType.WRAPPED:            preload("res://Scenes/Bombs/Wrapped/RedWrapped.tscn"),
	},
	GemTypes.GemColor.YELLOW: {
		GemTypes.GemType.STRIPED_HORIZONTAL: preload("res://Scenes/Bombs/Horizontal/YellowH.tscn"),
		GemTypes.GemType.STRIPED_VERTICAL:   preload("res://Scenes/Bombs/Vertical/YellowV.tscn"),
		GemTypes.GemType.WRAPPED:            preload("res://Scenes/Bombs/Wrapped/YellowWrapped.tscn"),
	},
	GemTypes.GemColor.ORANGE: {
		GemTypes.GemType.STRIPED_HORIZONTAL: preload("res://Scenes/Bombs/Horizontal/OrangeH.tscn"),
		GemTypes.GemType.STRIPED_VERTICAL:   preload("res://Scenes/Bombs/Vertical/OrangeV.tscn"),
		GemTypes.GemType.WRAPPED:            preload("res://Scenes/Bombs/Wrapped/OrangeWrapped.tscn"),
	},
	GemTypes.GemColor.WHITE: {
		GemTypes.GemType.STRIPED_HORIZONTAL: preload("res://Scenes/Bombs/Horizontal/WhiteH.tscn"),
		GemTypes.GemType.STRIPED_VERTICAL:   preload("res://Scenes/Bombs/Vertical/WhiteV.tscn"),
		GemTypes.GemType.WRAPPED:            preload("res://Scenes/Bombs/Wrapped/WhiteWrapped.tscn"),
	},
}


enum GemColor {
	BLUE,
	GREEN,
	ORANGE,
	PURPLE,
	RED,
	YELLOW,
	WHITE,
	ANY,
}

enum GemType {
	GEM,               # Обычная конфета
	STRIPED_HORIZONTAL,  # 4 в ряд горизонтально
	STRIPED_VERTICAL,    # 4 в ряд вертикально  
	WRAPPED,             # L или T образная
	COLOR_BOMB          # 5+ в ряд
}

# Функция для конвертации строки в GemColor (для совместимости со старым кодом)
func string_to_color(color_string: String) -> GemColor:
	match color_string.to_lower():
		"blue":
			return GemColor.BLUE
		"green":
			return GemColor.GREEN
		"orange":
			return GemColor.ORANGE
		"purple":
			return GemColor.PURPLE
		"red":
			return GemColor.RED
		"yellow":
			return GemColor.YELLOW
		"white":
			return GemColor.WHITE
		"any":
			return GemColor.ANY
		_:
			push_error("Неизвестный цвет: " + color_string)
			return GemColor.BLUE

# Функция для конвертации GemColor в строку
func color_to_string(color: GemColor) -> String:
	match color:
		GemColor.BLUE:
			return "blue"
		GemColor.GREEN:
			return "green"
		GemColor.ORANGE:
			return "orange"
		GemColor.PURPLE:
			return "purple"
		GemColor.RED:
			return "red"
		GemColor.YELLOW:
			return "yellow"
		GemColor.WHITE:
			return "white"
		GemColor.ANY:
			return "any"
		_:
			return "blue"

extends Control
class_name Cell

signal cell_entered(cell: Cell)
signal cell_pressed(cell: Cell)

@onready var background: Panel = $Background
@onready var label: Label = $Label
@onready var crown: TextureRect = $Crown

var value: int = 2:
	set(v):
		value = v
		_update_visual()
		# Сбрасываем подсветку при изменении значения
		is_highlighted = false
		# Скрываем клетку если значение 0
		if is_inside_tree():
			visible = (value != 0)

var grid_position: Vector2i = Vector2i.ZERO
var is_selected: bool = false  # Больше не используется для подсветки

# Подсветка максимальной клетки
var is_highlighted: bool = false:
	set(v):
		is_highlighted = v
		_update_highlight()

# Текущий цвет клетки
var current_color: Color = Color.WHITE

# Цвета для разных чисел (как на скриншоте)
const COLORS = {
	2: Color("#E57397"),      # розовый
	4: Color("#9B7ED9"),      # фиолетовый
	8: Color("#F97B6D"),      # красно-оранжевый
	16: Color("#5BC8AF"),     # бирюзовый
	32: Color("#7BC950"),     # зелёный
	64: Color("#6EB5E0"),     # голубой
	128: Color("#E8A054"),    # оранжевый
	256: Color("#F95F6D"),    # красный
	512: Color("#9B7ED9"),    # фиолетовый
	1024: Color("#4A6B7C"),   # тёмно-серый
	2048: Color("#EDC850"),   # золотой
	4096: Color("#ED6B50"),   # красно-оранжевый
}

func _ready() -> void:
	_update_visual()
	mouse_entered.connect(_on_mouse_entered)
	gui_input.connect(_on_gui_input)

func _update_visual() -> void:
	if not is_inside_tree():
		return

	# Форматируем число (16K, 32K для больших значений)
	label.text = _format_value(value)

	# Получаем цвет для значения
	current_color = _get_color_for_value(value)

	# Обновляем цвет фона через StyleBox
	_set_background_color(current_color)

	# Размер шрифта в зависимости от числа
	var font_size = 74
	if value >= 1000000:  # 1M+
		font_size = 48
	elif value >= 10000:  # 10K+
		font_size = 56
	elif value >= 1000:
		font_size = 56
	elif value >= 100:
		font_size = 64
	label.add_theme_font_size_override("font_size", font_size)

func _format_value(val: int) -> String:
	if val >= 1000000:
		# Миллионы: 1M, 2M, etc.
		return "%dM" % (val / 1000000)
	elif val >= 10000:
		# Тысячи: 16K, 32K, etc.
		return "%dK" % (val / 1000)
	else:
		return str(val)

func _get_color_for_value(val: int) -> Color:
	# Вычисляем степень двойки (2=1, 4=2, 8=3, ..., 4096=12, 8192=13...)
	var power = int(log(val) / log(2))
	# Циклически повторяем цвета: (power - 1) % 12 даёт индекс 0-11
	var keys = COLORS.keys()
	var index = (power - 1) % keys.size()
	return COLORS[keys[index]]

func _update_highlight() -> void:
	if not is_inside_tree():
		return
	# Показываем/скрываем корону для максимального значения
	crown.visible = is_highlighted

func _set_background_color(color: Color) -> void:
	# Получаем текущий StyleBox (или создаём новый)
	var stylebox: StyleBoxFlat
	var current_stylebox = background.get_theme_stylebox("panel")

	if current_stylebox is StyleBoxFlat:
		# Дублируем чтобы не менять оригинал
		stylebox = current_stylebox.duplicate()
	else:
		# Создаём новый
		stylebox = StyleBoxFlat.new()
		stylebox.corner_radius_top_left = 20
		stylebox.corner_radius_top_right = 20
		stylebox.corner_radius_bottom_left = 20
		stylebox.corner_radius_bottom_right = 20

	stylebox.bg_color = color
	background.add_theme_stylebox_override("panel", stylebox)

func _on_mouse_entered() -> void:
	cell_entered.emit(self)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			cell_pressed.emit(self)

func set_value(new_value: int) -> void:
	value = new_value

func get_value() -> int:
	return value

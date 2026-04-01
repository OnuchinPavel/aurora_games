extends Node2D
class_name Piece

signal piece_picked(piece)
signal piece_dropped(piece)

var game_node = null  # Ссылка на главный узел игры

@onready var tilemap: TileMapLayer = $TileMapLayer
@onready var shadow_tilemap: TileMapLayer = $ShadowTileMapLayer
@onready var area: Area2D = $Area2D
@onready var collision_shape: CollisionShape2D = $Area2D/CollisionShape2D

var shape: Array = []
var color: int = 1

var original_position: Vector2
var is_dragging: bool = false
var is_returning: bool = false  # Блокировка во время анимации возврата
var drag_start_pos: Vector2  # Позиция начала перетаскивания
var piece_start_pos: Vector2  # Начальная позиция фигуры при перетаскивании
var grab_offset: Vector2 = Vector2.ZERO  # НОВОЕ: Смещение от центра фигуры до точки захвата

const CELL_SIZE = 120   # Размер клетки для отображения фигуры
const DRAG_OFFSET_Y = -300  # Отступ вверх при перетаскивании (чтобы фигура была выше пальца)
const DRAG_SENSITIVITY = 1.1  # Множитель движения (фигура движется быстрее пальца)

func _ready():
	area.input_event.connect(_on_area_input_event)
	scale = Vector2(0.5, 0.5)  # Фигуры внизу меньше
	
	game_node = get_node("/root/Game")

func set_shape(new_shape: Array):
	shape = new_shape
	var min_x = 999
	var max_x = -1
	var min_y = 999
	var max_y = -1
	
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				max_x = max(max_x, x)
				max_y = max(max_y, y)

	# Создаем коллизию
	var rect_shape = RectangleShape2D.new()
	rect_shape.size = Vector2(CELL_SIZE * (max_x + 1), CELL_SIZE * (max_y + 1))
	
	position = -rect_shape.size / 4
	original_position = position
	collision_shape.position = rect_shape.size / 2
	
	rect_shape.size = Vector2(CELL_SIZE * 5, CELL_SIZE * 5)
	
	collision_shape.shape = rect_shape
	
	update_tilemap()
	
func update_tilemap():
	tilemap.clear()
	
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				tilemap.set_cell(Vector2i(x, y), 0, Vector2i(color, 0))
	
	for y in range(shape.size()):
		for x in range(shape[y].size()):
			if shape[y][x] == 1:
				shadow_tilemap.set_cell(Vector2i(x, y), 2, Vector2i(0, 0))

func _on_area_input_event(_viewport, event, _shape_idx):
	# Проверяем, можем ли мы начать перетаскивание
	if game_node and (game_node.is_clearing or game_node.is_game_over or game_node.is_any_piece_dragging):
		return
	
	if not is_dragging and not is_returning:
		if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or \
		   (event is InputEventScreenTouch and event.pressed):
			# Проверка двойная - на случай если флаг изменился между проверками
			if game_node and game_node.is_any_piece_dragging:
				return
				
			is_dragging = true
			
			# Получаем позицию клика
			var click_global_pos = event.global_position if event is InputEventMouseButton else event.position
			drag_start_pos = click_global_pos
			piece_start_pos = global_position
			
			# НОВОЕ: Вычисляем смещение от точки клика до центра фигуры
			# Это смещение сохраняет относительное положение центра фигуры от точки захвата
			grab_offset = global_position - click_global_pos
			
			scale = Vector2(1.0, 1.0)
			z_index = 10
			
			# Поднимаем фигуру вверх, сохраняя её относительное положение от точки захвата
			global_position = piece_start_pos + Vector2(0, DRAG_OFFSET_Y)
			
			emit_signal("piece_picked", self)

func _unhandled_input(event):
	# Обрабатываем движение (мышь или касание)
	if is_dragging:
		if event is InputEventMouseMotion:
			# Вычисляем изменение позиции мыши от начальной точки
			var current_mouse_pos = event.global_position
			var drag_delta = (current_mouse_pos - drag_start_pos) * DRAG_SENSITIVITY
			
			# НОВОЕ: Устанавливаем позицию с учетом смещения точки захвата
			# grab_offset сохраняет относительное положение центра фигуры от точки клика
			global_position = piece_start_pos + drag_delta + Vector2(0, DRAG_OFFSET_Y)
			
		elif event is InputEventScreenDrag:
			# Вычисляем изменение позиции касания от начальной точки
			var current_touch_pos = event.position
			var drag_delta = (current_touch_pos - drag_start_pos) * DRAG_SENSITIVITY
			
			# НОВОЕ: Устанавливаем позицию с учетом смещения точки захвата
			global_position = piece_start_pos + drag_delta + Vector2(0, DRAG_OFFSET_Y)
		
		# Обрабатываем отпускание (мышь или касание)
		if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) or \
		   (event is InputEventScreenTouch and not event.pressed):
			is_dragging = false
			grab_offset = Vector2.ZERO  # НОВОЕ: Сбрасываем смещение
			emit_signal("piece_dropped", self)

func return_to_origin():
	shadow_tilemap.visible = true
	is_dragging = false
	is_returning = true
	grab_offset = Vector2.ZERO  # НОВОЕ: Сбрасываем смещение при возврате
	modulate.a = 1.0  # Восстанавливаем прозрачность
	
	# Плавный возврат на место
	var tween = get_tree().create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "position", original_position, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2(0.5, 0.5), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	
	# Возвращаем z_index после анимации
	await tween.finished
	z_index = 0
	is_returning = false

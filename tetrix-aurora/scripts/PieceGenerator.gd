class_name PieceGenerator

# Определение всех кусков
const PIECES = {
	0: [Vector2i(0,0), Vector2i(-1,0), Vector2i(-2,0), Vector2i(1,0)],      # long_boy
	1: [Vector2i(0,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(1,1)],       # z_left
	2: [Vector2i(0,0), Vector2i(1,0), Vector2i(0,1), Vector2i(-1,1)],       # z_right
	3: [Vector2i(0,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(-1,1)],      # quad
	4: [Vector2i(0,0), Vector2i(-1,0), Vector2i(1,0), Vector2i(1,1)],       # l_left
	5: [Vector2i(0,0), Vector2i(-1,0), Vector2i(-1,1), Vector2i(1,0)],      # l_right
	6: [Vector2i(0,0), Vector2i(-1,0), Vector2i(1,0), Vector2i(0,1)]        # cross
}

var current_piece_id: int = -1
var current_piece_cells: Array = []
var next_piece_id: int = -1
var next_piece_cells: Array = []

# Переменные для удержанной фигуры
var hold_piece_id: int = -1
var hold_piece_cells: Array = []
var has_hold_piece: bool = false


func initialize():
	current_piece_id = GlobalStats.get_random_piece_number()
	current_piece_cells = [] + PIECES[current_piece_id]
	
	next_piece_id = GlobalStats.get_random_piece_number()
	next_piece_cells = [] + PIECES[next_piece_id]
	
	# Сбрасываем удержанную фигуру
	hold_piece_id = -1
	hold_piece_cells = []
	has_hold_piece = false


func get_current_piece() -> Dictionary:
	return {
		"id": current_piece_id,
		"cells": current_piece_cells
	}


# Возвращает ID и клетки следующей фигуры
func get_next_piece() -> Dictionary:
	return {
		"id": next_piece_id,
		"cells": next_piece_cells
	}


# Возвращает удержанную фигуру
func get_hold_piece() -> Dictionary:
	return {
		"id": hold_piece_id,
		"cells": hold_piece_cells,
		"has_piece": has_hold_piece
	}


func advance_queue():
	current_piece_id = next_piece_id
	current_piece_cells = [] + next_piece_cells
	
	# Генерируем новую next фигуру
	next_piece_id = GlobalStats.get_random_piece_number()
	next_piece_cells = [] + PIECES[next_piece_id]


# Обменять текущую фигуру с удержанной
func swap_with_hold() -> Dictionary:
	if has_hold_piece:
		# Если есть удержанная фигура - меняем местами
		var temp_id = current_piece_id
		var temp_cells = current_piece_cells
		
		current_piece_id = hold_piece_id
		current_piece_cells = [] + hold_piece_cells
		
		hold_piece_id = temp_id
		hold_piece_cells = [] + PIECES[temp_id]
		
		return get_current_piece()
	else:
		# Если нет удержанной фигуры - сохраняем текущую и берём следующую
		hold_piece_id = current_piece_id
		hold_piece_cells = [] + PIECES[current_piece_id]
		has_hold_piece = true
		
		advance_queue()
		return get_current_piece()


# Сбросить возможность использовать hold (вызывается когда фигура зафиксирована)
func reset_hold_availability():
	pass  # Флаг can_use_hold будет в TileMap

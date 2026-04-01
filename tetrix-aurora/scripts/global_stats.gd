extends Node

const SAVE_FILE_PATH: String = "user://save.json"
var best_score = 0

var lines = 0: set = setLines
var level = 0
var fall_time = 1.0
var score = 0
var global_scale: float
var b2b: bool = false
var combo_count: int = 0

var piece_bag = []

signal score_changed()

func _ready():
	load_game()


func setLines(amount):
	level = amount/10
	if amount > lines:
		calculate_score(amount-lines)
	lines = amount
	update_fall_time()


func add_score(amount):
	score += amount
	score_changed.emit()

	if score > best_score:
		best_score = score


func calculate_score(lines: int, is_perfect_clear: bool = false):
	var new_score = 0
	var base_score = 0
	
	# Базовые очки за линии
	match(lines):
		1: base_score = 100
		2: base_score = 300
		3: base_score = 500
		4: 
			base_score = 800
			if b2b:
				base_score = int(base_score * 1.5)
			b2b = true
		_:
			b2b = false
	
	new_score = base_score * (level + 1)
	
	# Perfect Clear бонусы
	if is_perfect_clear:
		var perfect_clear_bonus = 0
		match(lines):
			1: perfect_clear_bonus = 800
			2: perfect_clear_bonus = 1200
			3: perfect_clear_bonus = 1800
			4: perfect_clear_bonus = 2000
		new_score += perfect_clear_bonus * (level + 1)
	
	# Добавляем очки за комбо
	if combo_count > 0:
		new_score += 50 * combo_count * (level + 1)
	
	# Увеличиваем счетчик комбо
	combo_count += 1
	
	add_score(new_score)

func reset_combo():
	combo_count = 0

func reset_piece_bag():
	piece_bag = [0, 1, 2, 3, 4, 5, 6]
	piece_bag.shuffle()
	

func get_random_piece_number() -> int:
	if piece_bag.is_empty():
		reset_piece_bag()
	#print(piece_bag)
	return piece_bag.pop_front()
	
func update_fall_time():
	var speed_percent = percent_mobile(level)
	fall_time = 1.0 * (100.0 / speed_percent)

func percent_mobile(level: int, max_percent: float = 300.0, midpoint: float = 20.0, steepness: float = 0.12) -> float:
	var k = steepness
	var mid = float(midpoint)
	var L = func(x):
		return 1.0 / (1.0 + exp(-k * (float(x) - mid)))
	var L0 = L.call(0)
	var denom = 1.0 - L0
	if denom <= 0.0:
		return max_percent
	var s = (L.call(level) - L0) / denom
	return 100.0 + (max_percent - 100.0) * s



# Функция сохранения игры
func save_game():
	var save_data = {
		"best_score": best_score
	}
	
	var save_file = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if save_file:
		save_file.store_string(JSON.stringify(save_data))
		save_file.close()
		print("Game saved! Best score: ", best_score)
	else:
		print("Failed to save game")

# Функция загрузки игры
func load_game():
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		print("Save file not found")
		return
		
	var save_file = FileAccess.open(SAVE_FILE_PATH, FileAccess.READ)
	if save_file:
		var json_string = save_file.get_as_text()
		save_file.close()
		
		var json = JSON.new()
		var parse_result = json.parse(json_string)
		
		if parse_result == OK:
			var save_data = json.data
			if save_data.has("best_score"):
				best_score = int(save_data["best_score"])
				print("Game loaded! Best score: ", best_score)
			else:
				best_score = 0
		else:
			print("Failed to parse save file")
	else:
		print("Failed to open save file")

extends Node

var max_errors = 3
var seed = 0
var is_daily: bool = false
# control the difficulty of the game 
# i.e How many empty cells to keep
var difficulty = 50

const DIFFICULTS = {
	15: "Начинающий",
	20: "Легкий",
	30: "Средний",
	40: "Сложный",
	55: "Эксперт"
}

# Suggest whether to show user hint on their selection
var SHOW_HINTS = true


const SAVE_VERSION = "1.0"
const SAVE_PATH = "user://save.json"

# Сохранение игры
func save_game(game_data: Dictionary) -> bool:
	var save_dict = {
		"version": SAVE_VERSION,
		"difficulty": game_data.get("difficulty", difficulty),
		"max_errors": game_data.get("max_errors", max_errors),
		"errors_count": game_data.get("errors_count", 0),
		"elapsed_time": game_data.get("elapsed_time", 0.0),
		"puzzle": game_data.get("puzzle", []),
		"solution_grid": game_data.get("solution_grid", []),
		"player_numbers": game_data.get("player_numbers", []),
		"undo_history": game_data.get("undo_history", []),
		"pencil_marks": game_data.get("pencil_marks", []),
		"seed": game_data.get("seed", 0),
		"is_daily": game_data.get("is_daily", false)
	}
	
	var json_string = JSON.stringify(save_dict, "\t")  # "\t" для красивого форматирования
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	
	if file == null:
		print("Failed to save game: ", FileAccess.get_open_error())
		return false
	
	file.store_string(json_string)
	file.close()
	print("Game saved successfully to: ", SAVE_PATH)
	return true

# Загрузка игры
func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		print("No save file found")
		return {}
	
	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		print("Failed to load game: ", FileAccess.get_open_error())
		return {}
	
	var json_string = file.get_as_text()
	file.close()
	
	var json = JSON.new()
	var parse_result = json.parse(json_string)
	
	if parse_result != OK:
		print("Failed to parse save file: ", json.get_error_message())
		return {}
	
	var save_dict = json.get_data()
	
	# Проверка версии
	var saved_version = save_dict.get("version", "")
	if saved_version != SAVE_VERSION:
		print("Warning: Save file version mismatch. Saved: ", saved_version, " Current: ", SAVE_VERSION)
		# Здесь можно добавить миграцию между версиями если нужно
	
	print("Game loaded successfully from: ", SAVE_PATH)
	return save_dict

# Проверка наличия сохранения
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

# Удаление сохранения
func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
		print("Save file deleted")

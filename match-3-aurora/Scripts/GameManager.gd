extends Node

var level: int = 1
var target_score: int = 3000  # Исправил опечатку с targer_score

const SAVE_FILE_PATH = "user://match3.save"

func _ready():
	load_game()  # Убрал reset_game_progress(), чтобы всегда загружать сохранение

func save_game():
	var save_data = {
		"level": level,
		"version": "1.0"
	}
	
	var file = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(save_data))
		file.close()
	

func load_game():
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		reset_game_progress()
		return
	
	var file = FileAccess.open(SAVE_FILE_PATH, FileAccess.READ)
	if file:
		var json_string = file.get_as_text()
		file.close()
		
		var json = JSON.new()
		var parse_result = json.parse(json_string)
		
		if parse_result == OK:
			var save_data = json.data
			level = save_data.get("level", 1)
			calculate_target_score()
		else:
			reset_game_progress()
	else:
		reset_game_progress()

func complete_current_level():
	level += 1
	calculate_target_score()
	save_game()

func load_next_level():
	get_tree().reload_current_scene()

func calculate_target_score():
	target_score = int(3000 + 1600 * (level - 1))

func restart_current_level():
	# Для перезапуска уровня просто перезагружаем сцену
	get_tree().reload_current_scene()

func reset_game_progress():
	level = 1
	calculate_target_score()
	save_game()

# Новая функция для обработки game over
func game_over():
	reset_game_progress()

# Функция для получения текущего уровня (удобно для UI)
func get_current_level() -> int:
	return level

# Функция для получения целевого счета (удобно для UI)
func get_target_score() -> int:
	return target_score

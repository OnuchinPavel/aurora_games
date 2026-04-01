extends Node

# Синглтон для управления игрой
const MAX_HINTS: int = 9  # Максимум подсказок
const WORDS_PER_HINT: int = 3  # Слов для получения подсказки
const SAVE_PATH = "user://savegame.save"
const CURRENT_SAVE_VERSION: int = 4  # Текущая версия сохранений

var levels_list: Array = []  # Список всех уровней из levels.json
var current_level_index: int = 0  # Индекс текущего уровня в списке

@export var DEVELOPER_MODE: bool = false

var current_level: int = 1
var max_unlocked_level: int = 1
var hints_count: int = 5
var levels_data: Dictionary = {}  # Данные о прохождении уровней
var bonus_words_progress: int = 0  # Прогресс до следующей подсказки (0-4)


func _ready():
	load_levels_list()  # Загружаем список уровней
	load_game()

func load_levels_list():
	"""Загружает список уровней из levels.json"""
	var file_path = "res://levels.json"
	
	if not FileAccess.file_exists(file_path):
		# Fallback на стандартный список
		levels_list = ["level1.json", "level2.json", "level3.json"]
		return
	
	var file = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return
	
	var json_string = file.get_as_text()
	file.close()
	
	var json = JSON.new()
	var parse_result = json.parse(json_string)
	
	if parse_result != OK:
		return
	
	var data = json.data
	if data.has("levels"):
		levels_list = data["levels"]

func save_game():
	"""Сохраняет прогресс игры"""
	var save_file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if save_file == null:
		return
	
	var save_data = {
		"current_level": current_level,
		"current_level_index": current_level_index,
		"max_unlocked_level": max_unlocked_level,
		"levels_data": levels_data,
		"hints_count": hints_count,
		"bonus_words_progress": bonus_words_progress,
		"save_version": CURRENT_SAVE_VERSION
	}
	
	save_file.store_string(JSON.stringify(save_data))
	save_file.close()


func load_game():
	"""Загружает прогресс игры"""
	if DEVELOPER_MODE:
		print("[DEV] Загрузка сохранений отключена")
		current_level_index = 0
		current_level = 1
		hints_count = 3
		bonus_words_progress = 0
		return
		
	if not FileAccess.file_exists(SAVE_PATH):
		current_level_index = 0
		hints_count = 3
		bonus_words_progress = 0
		return
	
	var save_file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if save_file == null:
		return
	
	var json_string = save_file.get_as_text()
	save_file.close()
	
	var json = JSON.new()
	var parse_result = json.parse(json_string)
	
	if parse_result != OK:
		return
	
	var save_data = json.data
	
	# Проверяем версию сохранения
	var save_version = save_data.get("save_version", 1)
	
	# Загружаем данные
	current_level = save_data.get("current_level", 1)
	current_level_index = save_data.get("current_level_index", 0)
	max_unlocked_level = save_data.get("max_unlocked_level", 1)
	levels_data = save_data.get("levels_data", {})
	hints_count = save_data.get("hints_count", 3)
	bonus_words_progress = save_data.get("bonus_words_progress", 0)
	
	# Миграция со старых версий
	if save_version < 4:
		migrate_from_old_version()


func migrate_from_old_version():
	"""Миграция сохранений со старых версий"""
	print("[MIGRATION] Обнаружена старая версия сохранений, выполняется миграция...")
	
	# Если игрок прошел больше 50 уровней, сбрасываем до 50
	if current_level > 50:
		print("[MIGRATION] Уровень %d сброшен до 50" % current_level)
		current_level = 50
		current_level_index = 49  # Индекс на 1 меньше
	
	if max_unlocked_level > 50:
		print("[MIGRATION] Максимальный уровень %d сброшен до 50" % max_unlocked_level)
		max_unlocked_level = 50
	
	# Очищаем данные о прохождении уровней выше 50
	var keys_to_remove = []
	for key in levels_data.keys():
		var level_num = int(key)
		if level_num > 50:
			keys_to_remove.append(key)
	
	for key in keys_to_remove:
		levels_data.erase(key)
		print("[MIGRATION] Удалены данные уровня %s" % key)
	
	# Сохраняем с новой версией
	print("[MIGRATION] Миграция завершена, сохранение обновлено")
	save_game()


func complete_level(level_num: int, words_found: int, time_spent: float = 0.0):
	"""Отмечает уровень как пройденный"""
	# Сохраняем данные о прохождении уровня
	levels_data[str(level_num)] = {
		"completed": true,
		"words_found": words_found,
		"time_spent": time_spent,
		"completion_date": Time.get_unix_time_from_system()
	}
	
	# Обновляем максимальный открытый уровень
	if level_num >= max_unlocked_level:
		max_unlocked_level = level_num + 1
	
	save_game()

func get_next_level_path() -> String:
	"""Возвращает путь к следующему уровню"""
	current_level_index += 1
	
	if current_level_index >= levels_list.size():
		print("Все уровни пройдены!")
		reset_progress()
		# Можно вернуться к первому уровню или показать экран победы
		current_level_index = 0
	
	var level_name = levels_list[current_level_index]
	current_level += 1
	save_game()
	
	return "res://levels/" + level_name + ".json"
	
func get_level_path_by_index(index: int) -> String:
	"""Возвращает путь к уровню по индексу"""
	if index < 0 or index >= levels_list.size():
		return ""
	
	return "res://levels/" + levels_list[index] + ".json"

func reset_progress():
	"""Сбрасывает весь прогресс"""
	current_level = 1
	max_unlocked_level = 1
	levels_data.clear()
	save_game()


func use_hint() -> bool:
	"""Использует подсказку, возвращает true если успешно"""
	if hints_count > 0:
		hints_count -= 1
		save_game()
		return true
	return false

func get_hints_count() -> int:
	"""Возвращает количество оставшихся подсказок"""
	return hints_count

func add_hints(amount: int):
	"""Добавляет подсказки (для будущих покупок или наград)"""
	hints_count += amount
	save_game()

func add_bonus_word_progress() -> bool:
	"""Добавляет прогресс бонусного слова, возвращает true если получена подсказка"""
	bonus_words_progress += 1
	
	# Проверяем, получена ли подсказка
	if bonus_words_progress >= WORDS_PER_HINT:
		if hints_count < MAX_HINTS:
			hints_count += 1
			bonus_words_progress = 0
			save_game()
			return true
		else:
			# Максимум подсказок достигнут, оставляем прогресс заполненным
			bonus_words_progress = WORDS_PER_HINT
	
	save_game()
	return false

func get_bonus_progress() -> int:
	"""Возвращает текущий прогресс до следующей подсказки"""
	return bonus_words_progress

func get_bonus_progress_percent() -> float:
	"""Возвращает прогресс в процентах для прогресс-бара"""
	return float(bonus_words_progress) / float(WORDS_PER_HINT) * 100.0

extends Node
class_name WordsDictionary

# Синглтон для быстрого доступа к словарю
static var _instance: WordsDictionary = null
static var words_set: Dictionary = {}  # Используем Dictionary как HashSet для O(1) поиска
static var is_loaded: bool = false

static func get_instance() -> WordsDictionary:
	if _instance == null:
		_instance = WordsDictionary.new()
		_instance.load_dictionary()
	return _instance

func load_dictionary():
	"""Загружает словарь слов для быстрого поиска"""
	if is_loaded:
		return
	
	# Пробуем загрузить бинарный кэш
	#var cache_path = "user://words_cache.dat"
	#if FileAccess.file_exists(cache_path):
		#if load_from_cache(cache_path):
			#is_loaded = true
			#return


	# Загружаем из текстового файла
	var file_path = "res://russian_words.txt"
	if not FileAccess.file_exists(file_path):
		print("Словарь слов не найден!")
		return
	
	var file = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return
	
	while not file.eof_reached():
		var word = file.get_line().strip_edges().to_upper()
		if word.length() >= 2:  # Минимум 2 буквы
			words_set[word] = true
	
	file.close()
	
	# Сохраняем в кэш для быстрой загрузки в будущем
	#save_to_cache(cache_path)
	is_loaded = true
	print("Загружено слов: ", words_set.size())

func save_to_cache(path: String):
	"""Сохраняет словарь в бинарный файл для быстрой загрузки"""
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	
	# Создаем массив всех слов
	var words_array = words_set.keys()
	
	# Сохраняем как JSON для простоты
	var data = {
		"version": 1,
		"words": words_array
	}
	
	file.store_string(JSON.stringify(data))
	file.close()

func load_from_cache(path: String) -> bool:
	"""Загружает словарь из бинарного кэша"""
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	
	var json_string = file.get_as_text()
	file.close()
	
	var json = JSON.new()
	var parse_result = json.parse(json_string)
	
	if parse_result != OK:
		return false
	
	var data = json.data
	if not data.has("words"):
		return false
	
	words_set.clear()
	for word in data["words"]:
		words_set[word] = true
	
	print("Загружено из кэша слов: ", words_set.size())
	return true

static func check_word(word: String) -> bool:
	"""Проверяет, есть ли слово в словаре"""
	if not is_loaded:
		get_instance()
	return word.to_upper() in words_set

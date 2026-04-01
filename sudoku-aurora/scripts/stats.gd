extends Node

const STATS_PATH = "user://stats.json"

var _stats_data: Dictionary = {}

func _ready() -> void:
	load_stats()

func on_game_start(difficulty: int) -> void:
	var key = str(difficulty)
	_ensure_difficulty_exists(key)
	
	_stats_data[key]["started"] += 1
	_save_stats()
	print("Stats: Game started for difficulty ", key)

func on_game_win(difficulty: int, time_seconds: float) -> void:
	var key = str(difficulty)
	_ensure_difficulty_exists(key)
	
	var data = _stats_data[key]
	
	# 1. Увеличиваем счетчик побед
	data["wins"] += 1
	
	# 2. Обновляем лучшее время
	if data["best_time"] == 0.0 or time_seconds < data["best_time"]:
		data["best_time"] = time_seconds
	
	# Расчет среднего времени
	# Добавляем текущее время к общей сумме
	data["total_win_time"] += time_seconds
	
	# Считаем среднее (Общее время / Количество побед)
	if data["wins"] > 0:
		data["avg_time"] = data["total_win_time"] / data["wins"]
	# --------------------------------------
	
	data["current_streak"] += 1
	
	if data["current_streak"] > data["best_streak"]:
		data["best_streak"] = data["current_streak"]
		
	_save_stats()
	print("Stats: Win recorded. New Avg: ", data["avg_time"])

func on_game_loss(difficulty: int) -> void:
	var key = str(difficulty)
	_ensure_difficulty_exists(key)
	_stats_data[key]["losses"] += 1
	_stats_data[key]["current_streak"] = 0
	_save_stats()

func on_game_abandon(difficulty: int) -> void:
	var key = str(difficulty)
	_ensure_difficulty_exists(key)
	_stats_data[key]["abandoned"] += 1
	_save_stats()

func get_stats_for_difficulty(difficulty: int) -> Dictionary:
	var key = str(difficulty)
	if _stats_data.has(key):
		return _stats_data[key]
	return {}

func get_formatted_avg_time(difficulty: int) -> String:
	var stats = get_stats_for_difficulty(difficulty)
	if stats.is_empty() or stats.get("avg_time", 0) == 0:
		return "--:--"
	
	var total_seconds = int(stats["avg_time"])
	var minutes = total_seconds / 60
	var seconds = total_seconds % 60
	return "%02d:%02d" % [minutes, seconds]
# -----------------------------------------------------------------------------------

func _ensure_difficulty_exists(key: String) -> void:
	if not _stats_data.has(key):
		_stats_data[key] = {
			"started": 0,
			"wins": 0,
			"losses": 0,
			"abandoned": 0,
			"best_time": 0.0,
			"total_win_time": 0.0,
			"avg_time": 0.0,
			"current_streak": 0,
			"best_streak": 0
		}
	else:
		if not _stats_data[key].has("current_streak"):
			_stats_data[key]["current_streak"] = 0
		if not _stats_data[key].has("best_streak"):
			_stats_data[key]["best_streak"] = 0
		if not _stats_data[key].has("total_win_time"):
			_stats_data[key]["total_win_time"] = 0.0
		if not _stats_data[key].has("avg_time"):
			_stats_data[key]["avg_time"] = 0.0

func _save_stats() -> void:
	var file = FileAccess.open(STATS_PATH, FileAccess.WRITE)
	if file:
		var json_str = JSON.stringify(_stats_data, "\t")
		file.store_string(json_str)
		file.close()

func load_stats() -> void:
	if not FileAccess.file_exists(STATS_PATH):
		return
		
	var file = FileAccess.open(STATS_PATH, FileAccess.READ)
	if file:
		var content = file.get_as_text()
		var json = JSON.new()
		var error = json.parse(content)
		if error == OK:
			_stats_data = json.data
		file.close()

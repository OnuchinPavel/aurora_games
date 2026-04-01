## Manages game statistics for Solitaire.
## Saves match history to JSON file.
class_name SolitaireStatsManager
extends RefCounted


const STATS_FILE_PATH = "user://solitaire_stats.json"


## Save a completed game to statistics
static func save_game_result(game: SolitaireGame) -> bool:
	var stats = load_stats()

	var record = {
		"date": _get_formatted_date(),
		"timestamp": Time.get_unix_time_from_system(),
		"seed": game.game_seed,
		"result": _game_state_to_string(game.game_state),
		"won": game.game_state == SolitaireGame.GameState.WIN,
		"score": game.score,
		"moves": game.move_count,
		"undos": game.undo_count,
		"time": game.elapsed_time,
		"draw_count": game.draw_count
	}

	stats["games"].append(record)
	stats["total_games"] = stats["games"].size()
	stats["total_wins"] = _count_wins(stats["games"])
	stats["total_losses"] = stats["total_games"] - stats["total_wins"]

	if stats["total_games"] > 0:
		stats["win_rate"] = float(stats["total_wins"]) / float(stats["total_games"]) * 100.0
	else:
		stats["win_rate"] = 0.0

	# Update best scores
	if record["won"]:
		if stats["best_time"] == 0 or game.elapsed_time < stats["best_time"]:
			stats["best_time"] = game.elapsed_time
		if game.score > stats["best_score"]:
			stats["best_score"] = game.score
		if stats["fewest_moves"] == 0 or game.move_count < stats["fewest_moves"]:
			stats["fewest_moves"] = game.move_count

	return _save_stats(stats)


## Load statistics from file
static func load_stats() -> Dictionary:
	if not FileAccess.file_exists(STATS_FILE_PATH):
		return _create_empty_stats()

	var file = FileAccess.open(STATS_FILE_PATH, FileAccess.READ)
	if file == null:
		push_error("Failed to open stats file: %s" % FileAccess.get_open_error())
		return _create_empty_stats()

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	var parse_result = json.parse(json_string)
	if parse_result != OK:
		push_error("Failed to parse stats file: %s" % json.get_error_message())
		return _create_empty_stats()

	var data = json.data
	if not _validate_stats(data):
		return _create_empty_stats()

	return data


## Get summary statistics
static func get_summary() -> Dictionary:
	var stats = load_stats()
	return {
		"total_games": stats["total_games"],
		"total_wins": stats["total_wins"],
		"total_losses": stats["total_losses"],
		"win_rate": stats["win_rate"],
		"best_time": stats["best_time"],
		"best_score": stats["best_score"],
		"fewest_moves": stats["fewest_moves"]
	}


## Get recent games (last N games)
static func get_recent_games(count: int = 10) -> Array:
	var stats = load_stats()
	var games = stats["games"]
	var start_index = max(0, games.size() - count)
	var recent = []
	for i in range(start_index, games.size()):
		recent.append(games[i])
	recent.reverse()  # Most recent first
	return recent


## Clear all statistics
static func clear_stats() -> bool:
	return _save_stats(_create_empty_stats())


## Create empty stats structure
static func _create_empty_stats() -> Dictionary:
	return {
		"version": 1,
		"total_games": 0,
		"total_wins": 0,
		"total_losses": 0,
		"win_rate": 0.0,
		"best_time": 0,
		"best_score": 0,
		"fewest_moves": 0,
		"games": []
	}


## Save stats to file
static func _save_stats(stats: Dictionary) -> bool:
	var file = FileAccess.open(STATS_FILE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open stats file for writing: %s" % FileAccess.get_open_error())
		return false

	var json_string = JSON.stringify(stats, "\t")
	file.store_string(json_string)
	file.close()

	print("Stats saved: %d games, %d wins" % [stats["total_games"], stats["total_wins"]])
	return true


## Validate stats structure
static func _validate_stats(data: Dictionary) -> bool:
	var required_keys = ["version", "total_games", "total_wins", "games"]
	for key in required_keys:
		if not data.has(key):
			return false
	return true


## Count wins in games array
static func _count_wins(games: Array) -> int:
	var count = 0
	for game in games:
		if game.get("won", false):
			count += 1
	return count


## Convert game state to string
static func _game_state_to_string(state: SolitaireGame.GameState) -> String:
	match state:
		SolitaireGame.GameState.WIN:
			return "win"
		SolitaireGame.GameState.LOSE:
			return "lose"
		SolitaireGame.GameState.PLAYING:
			return "playing"
		_:
			return "unknown"


## Get formatted date string
static func _get_formatted_date() -> String:
	var datetime = Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d %02d:%02d:%02d" % [
		datetime["year"],
		datetime["month"],
		datetime["day"],
		datetime["hour"],
		datetime["minute"],
		datetime["second"]
	]

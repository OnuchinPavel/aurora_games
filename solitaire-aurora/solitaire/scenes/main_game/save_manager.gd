## Manages save/load functionality for Solitaire game.
## Saves game state to JSON file and restores it on load.
class_name SolitaireSaveManager
extends RefCounted


const SAVE_FILE_PATH = "user://solitaire_save.json"


## Save game state to JSON file
static func save_game_state(game: SolitaireGame) -> bool:
	var save_data = _create_save_data(game)

	var file = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open save file for writing: %s" % FileAccess.get_open_error())
		return false

	var json_string = JSON.stringify(save_data, "\t")
	file.store_string(json_string)
	file.close()

	print("Game saved successfully to: %s" % SAVE_FILE_PATH)
	return true


## Load game state from JSON file
## Returns null if no save exists or loading failed
static func load_game_state() -> Dictionary:
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		print("No save file found at: %s" % SAVE_FILE_PATH)
		return {}

	var file = FileAccess.open(SAVE_FILE_PATH, FileAccess.READ)
	if file == null:
		push_error("Failed to open save file for reading: %s" % FileAccess.get_open_error())
		return {}

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	var parse_result = json.parse(json_string)
	if parse_result != OK:
		push_error("Failed to parse save file: %s" % json.get_error_message())
		return {}

	var save_data = json.data
	if not _validate_save_data(save_data):
		push_error("Invalid save data structure")
		return {}

	print("Game loaded successfully from: %s" % SAVE_FILE_PATH)
	return save_data


## Check if save file exists
static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_FILE_PATH)


## Delete save file
static func delete_save() -> bool:
	if FileAccess.file_exists(SAVE_FILE_PATH):
		var err = DirAccess.remove_absolute(SAVE_FILE_PATH)
		if err != OK:
			push_error("Failed to delete save file: %s" % err)
			return false
		print("Save file deleted")
	return true


## Create save data dictionary from game state
static func _create_save_data(game: SolitaireGame) -> Dictionary:
	var save_data = {
		"version": 1,
		"game_seed": game.game_seed,
		"elapsed_time": game.elapsed_time,
		"move_count": game.move_count,
		"undo_count": game.undo_count,
		"score": game.score,
		"draw_count": game.draw_count,
		"game_state": game.game_state,
		"foundations": [],
		"tableaus": [],
		"waste": [],
		"stock": []
	}

	# Save foundations
	for foundation in game.foundations:
		var foundation_data = {
			"suit": _suit_to_string(foundation.suit),
			"cards": []
		}
		for card in foundation._held_cards:
			foundation_data["cards"].append(card.card_info["name"])
		save_data["foundations"].append(foundation_data)

	# Save tableaus
	for i in range(game.tableaus.size()):
		var tableau = game.tableaus[i]
		var tableau_data = {
			"index": i,
			"cards": []
		}
		for card in tableau._held_cards:
			tableau_data["cards"].append({
				"name": card.card_info["name"],
				"face_up": card.show_front
			})
		save_data["tableaus"].append(tableau_data)

	# Save waste
	for card in game.waste._held_cards:
		save_data["waste"].append(card.card_info["name"])

	# Save stock (only card names)
	for card_name in game.stock.card_names:
		save_data["stock"].append(card_name)

	return save_data


## Validate save data structure
static func _validate_save_data(data: Dictionary) -> bool:
	var required_keys = ["version", "game_seed", "elapsed_time", "move_count",
		"undo_count", "score", "draw_count", "game_state",
		"foundations", "tableaus", "waste", "stock"]

	for key in required_keys:
		if not data.has(key):
			push_error("Missing required key in save data: %s" % key)
			return false

	return true


## Convert suit enum to string for JSON
static func _suit_to_string(suit: SolitairePlayingCard.Suit) -> String:
	match suit:
		SolitairePlayingCard.Suit.HEART:
			return "heart"
		SolitairePlayingCard.Suit.SPADE:
			return "spade"
		SolitairePlayingCard.Suit.DIAMOND:
			return "diamond"
		SolitairePlayingCard.Suit.CLUB:
			return "club"
		_:
			return "none"


## Convert string to suit enum for loading
static func string_to_suit(suit_str: String) -> SolitairePlayingCard.Suit:
	match suit_str.to_lower():
		"heart":
			return SolitairePlayingCard.Suit.HEART
		"spade":
			return SolitairePlayingCard.Suit.SPADE
		"diamond":
			return SolitairePlayingCard.Suit.DIAMOND
		"club":
			return SolitairePlayingCard.Suit.CLUB
		_:
			return SolitairePlayingCard.Suit.NONE

extends Node

const FILE_PATH: String = "user://save.json"

var data: SaveData = SaveData.new()

func _init():
	load_data()

func save_data() -> void:
	var file = FileAccess.open(FILE_PATH, FileAccess.WRITE)
	if not file:
		push_error("Failed to save data: %s" % FileAccess.get_open_error())
		return
	
	var json_data = JSON.stringify(data.to_dict(), "\t")
	file.store_string(json_data)
	file.close()

func load_data() -> void:
	if not FileAccess.file_exists(FILE_PATH):
		push_warning("Save file not found, using default values")
		return
	
	var file = FileAccess.open(FILE_PATH, FileAccess.READ)
	if not file:
		push_error("Failed to load data: %s" % FileAccess.get_open_error())
		return
	
	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	if error != OK:
		push_error("JSON Parse Error: %s" % json.get_error_message())
		return
	
	data = SaveData.from_dict(json.data)
	file.close()

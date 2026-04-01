class_name SaveData

var best_score: int = 0

func to_dict() -> Dictionary:
	return {
		"best_score": best_score,
	}

static func from_dict(dictionary: Dictionary) -> SaveData:
	var new_data = SaveData.new()
	new_data.best_score = dictionary.get("best_score", 0)
	return new_data

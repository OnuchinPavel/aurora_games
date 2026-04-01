class_name SaveData

var best_score: int = 0
var best_score_font_size: int = 54

func to_dict() -> Dictionary:
	return {
		"best_score": best_score,
		"best_score_font_size": best_score_font_size
	}

static func from_dict(dictionary: Dictionary) -> SaveData:
	var new_data = SaveData.new()
	new_data.best_score = dictionary.get("best_score", 0)
	new_data.best_score_font_size = dictionary.get("best_score_font_size", 54)
	return new_data

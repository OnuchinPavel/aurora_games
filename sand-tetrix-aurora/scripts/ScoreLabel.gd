extends Node2D

@onready var score_label = $Score
@onready var lines_label = $LinesCount
@onready var level_label = $LevelCount


func _ready():
	GlobalStats.score_changed.connect(_on_score_changed)
	GlobalStats.lines_changed.connect(_on_lines_changed)
	_on_score_changed()

func _on_score_changed():
	score_label.text = format_score(GlobalStats.score)
	
func _on_lines_changed():
	lines_label.text = "%03d" % GlobalStats.lines
	level_label.text = "%03d" % GlobalStats.level

func format_score(score: int) -> String:
	var score_str = str(score)
	var result = ""
	var count = 0
	
	# Проходим по строке справа налево
	for i in range(score_str.length() - 1, -1, -1):
		if count == 3:
			result = "," + result
			count = 0
		result = score_str[i] + result
		count += 1
	
	return result

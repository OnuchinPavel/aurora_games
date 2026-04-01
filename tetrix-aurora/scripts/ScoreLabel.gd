extends Node2D

@onready var score: Label = $ScoreLabel
@onready var lines: Label = $LinesLabel
@onready var level: Label = $LevelLabel

func _ready():
	GlobalStats.score_changed.connect(_on_score_changed)
	_on_score_changed()

func _on_score_changed():
	score.text = str(GlobalStats.score)
	lines.text = str(GlobalStats.lines)
	level.text = str(GlobalStats.level)

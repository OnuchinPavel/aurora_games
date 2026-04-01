extends Node2D

@onready var score_label: Label = $Score
@onready var level_label: Label = $Level
@onready var score_progress_bar: TextureProgressBar = $ScoreProgressBar

func _ready():
	var grid = get_node("../Grid")
	grid.score_changed.connect(_on_score_changed)
	#grid.level_changed.connect(_on_level_changed) # Больше не нужно
	
	# Сразу показываем текущий уровень из GameManager
	level_label.text = "Уровень " + str(GameManager.level)
	_on_score_changed(0)

func _on_score_changed(new_score: int):
	score_label.text = str(new_score)
	score_progress_bar.value = float(new_score) / float(GameManager.target_score) * 100

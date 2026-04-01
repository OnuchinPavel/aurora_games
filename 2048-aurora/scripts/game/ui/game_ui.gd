extends Node

const InputAction = preload("res://scripts/game/controls/input_action.gd").InputAction
const sound_on_icon: Texture2D = preload("res://assets/textures/sound_on.png")
const sound_off_icon: Texture2D = preload("res://assets/textures/sound_off.png")

@onready var score_label: Label = $ScorePanel/Score
@onready var best_score_label: Label = $BestScorePanel/BestScore
@onready var restart_button: Button = $Restart
@onready var new_game_button: Button = $GameOver/NewGameButton
@onready var game_over_panel: Control = $GameOver
@onready var mute_button: Button = $Mute

@onready var fps_label: Label = $FPS

var _prev_text_length: int = -1


func _ready():
	game_over_panel.visible = false
	update_best_score(SaveSystem.data.best_score)
	GameEvents.score_changed.connect(update_score)
	GameEvents.best_score_changed.connect(update_best_score)
	GameEvents.game_over.connect(on_game_over)
	GameEvents.game_start.connect(on_game_start)
	restart_button.pressed.connect(func(): GameEvents.input.emit(InputAction.Restart))
	new_game_button.pressed.connect(func(): GameEvents.input.emit(InputAction.Restart))
	mute_button.pressed.connect(mute)

func mute() -> void:
	if SoundManager.toggle_sound():
		mute_button.icon = sound_on_icon
	else:
		mute_button.icon = sound_off_icon

func update_score(score: int, change: int) -> void:
	var new_text := str(score)
	var current_length := new_text.length()
	
	score_label.text = new_text
	
	if current_length != _prev_text_length:
		_prev_text_length = current_length
		
		var max_font_size := 64
		var min_font_size := 1
		var target_size := max_font_size
		
		while target_size > min_font_size:
			var text_width: float = score_label.label_settings.font.get_string_size(
				new_text,
				score_label.horizontal_alignment,
				-1,
				target_size
			).x
			
			if text_width <= score_label.size.x:
				break
				
			target_size -= 1
		
		score_label.label_settings.font_size = target_size

	if change < 2:
		return

#func _process(delta: float) -> void:
	#var screen_size = get_viewport().get_visible_rect().size
	#var scale_factor = screen_size.x / 720
	#fps_label.text = str(int(Engine.get_frames_per_second())) + " " + str(screen_size) + "\n" + str(scale_factor) +  " " + str(720 * (scale_factor - 1) * scale_factor / 2)

func update_best_score(best_score: int) -> void:
	best_score_label.text = str(best_score)
	SaveSystem.data.best_score_font_size = int(score_label.label_settings.font_size)

func on_game_over() -> void:
	game_over_panel.visible = true

func on_game_start() -> void:
	game_over_panel.visible = false

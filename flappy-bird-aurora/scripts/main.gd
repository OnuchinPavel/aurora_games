extends Node

const SAVE_FILE_PATH: String = "user://save.json"

const BASE_SCREEN = Vector2(640, 960)
const PIPE_DELAY: int = 100
const SCROLL_SPEED: int = 4        
const PIPE_RANGE: int = 200        

@export var camera: Camera2D
@export var score_node: Node2D
@export var score_label: Label
@export var bird: Bird
@export var ground: Area2D
@export var game_over_layer: Node2D 
@export var pipe_timer: Timer 
@export var pipe_scene: PackedScene
@export var start_screen: Node2D
@export var flash: ColorRect

var game_running: bool
var game_over: bool
var scroll: float
var score: int = 0
var best_score: int = 0
var screen_size: Vector2i
var ground_height: int = 168
var pipes: Array
var ground_width: float
var top_killbox: int = 0

func _notification(what):
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		PycoLog.log_event_by_type("pause", {})
		Engine.max_fps = 1
		pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		PycoLog.log_event_by_type("resume", {})
		Engine.max_fps = 75
		resume()

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 75
	
	screen_size = get_viewport().get_visible_rect().size
	var screen_width = screen_size.x
	var screen_height = screen_size.y
	
	# Вычисляем соотношения сторон
	var base_aspect = float(BASE_SCREEN.x) / float(BASE_SCREEN.y)
	var screen_aspect = float(screen_width) / float(screen_height)
	
	# Вычисляем коэффициенты масштабирования
	var width_scale = screen_width / BASE_SCREEN.x
	var height_scale = screen_height / BASE_SCREEN.y
	
	# Выбираем минимальный масштаб, чтобы вся игра поместилась на экране
	var zoom_factor = width_scale #min(width_scale, height_scale)
	
	# Применяем зум к камере
	camera.zoom = Vector2(zoom_factor, zoom_factor)
	#camera.position.x = screen_width / 2
	camera.position.x = BASE_SCREEN.x / 2
	
	top_killbox = camera.position.y - (screen_width / 2)
	
	#ground_height = ground.get_node("Sprite2D").texture.get_height()
	ground_width = ground.get_node("Sprite2D").texture.get_width()# * 2
	
	var visible_height = screen_height / camera.zoom.y
	var camera_top = camera.position.y - (visible_height / 2)
	
	score_node.position.x = BASE_SCREEN.x / 2
	score_node.position.y = camera_top + 64
	
	load_game()
	
	new_game()

func pause():
	get_tree().paused = true
	
func resume():
	get_tree().paused = false

func new_game():
	#reset variables
	game_running = false
	game_over = false
	score = 0
	scroll = 0
	score_label.text = str(score)
	game_over_layer.hide()
	get_tree().call_group("pipes", "queue_free")
	pipes.clear()
	#generate starting pipes
	generate_pipes()
	bird.reset()
	start_screen.show()
	$GameOver/Screen/Medal/Bronze.hide()
	$GameOver/Screen/Medal/Silver.hide()
	$GameOver/Screen/Medal/Gold.hide()
	$GameOver/Screen/Medal/Platinum.hide()
	$GameOver/Screen/New.hide()
	
func _unhandled_input(event: InputEvent) -> void:
	if game_over == false:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				if game_running == false:
					start_game()
				else:
					if bird.flying:
						bird.flap()
						check_top()

func start_game():
	game_running = true
	bird.flying = true
	bird.flap()
	#start pipe timer
	start_screen.hide()
	pipe_timer.start()
	score_node.show()

func _process(delta: float) -> void:
	#score_label.text = str(Engine.get_frames_per_second())
	if game_running:
		# Используем delta для плавного движения независимо от FPS
		var move_amount = SCROLL_SPEED * delta * 60  # Умножаем на 60 для сохранения скорости
		
		scroll += move_amount
		#reset scroll
		if scroll >= ground_width:
			scroll = fmod(scroll, ground_width)
		
		var all_pipes = get_tree().get_nodes_in_group("pipes")
		
		#move ground node
		ground.position.x = -scroll
		#move pipes
		for pipe in all_pipes:
			pipe.position.x -= move_amount
			if pipe.position.x < -100:  # Ушла за экран
				pipe.queue_free()

func _on_pipe_timer_timeout():
	generate_pipes()
	
func generate_pipes():
	var pipe = pipe_scene.instantiate()
	pipe.position.x = BASE_SCREEN.x + PIPE_DELAY
	pipe.position.y = (BASE_SCREEN.y - ground_height) / 2  + randi_range(-PIPE_RANGE, PIPE_RANGE)
	pipe.hit.connect(bird_hit)
	pipe.scored.connect(scored)
	pipe.add_to_group("pipes")
	$Pipes.add_child(pipe)
	pipes.append(pipe)

#for test PIPE_RANGE
#var pipe_position_top = true
#func generate_pipes():
	#var pipe = pipe_scene.instantiate()
	#pipe.position.x = BASE_SCREEN.x + PIPE_DELAY
	#
	## Чередуем позицию: сверху или снизу
	#if pipe_position_top:
		## Труба сверху
		#pipe.position.y = (BASE_SCREEN.y - ground_height) / 2 - PIPE_RANGE
	#else:
		## Труба снизу
		#pipe.position.y = (BASE_SCREEN.y - ground_height) / 2 + PIPE_RANGE
	#
	## Переключаем для следующей трубы
	#pipe_position_top = !pipe_position_top
	#
	#pipe.hit.connect(bird_hit)
	#pipe.scored.connect(scored)
	#pipe.add_to_group("pipes")
	#$Pipes.add_child(pipe)
	#pipes.append(pipe)

func scored():
	score += 1
	score_label.text = str(score)

func check_top():
	if bird.position.y < top_killbox:
		bird.falling = true
		stop_game()

func stop_game():
	if game_over == false:
		show_flash()
	pipe_timer.stop()
	game_over_layer.show()
	if score > best_score:
		best_score = score
		save_game()
		$GameOver/Screen/New.show()
	$GameOver/Screen/Score.text = str(score)
	$GameOver/Screen/Best.text = str(best_score)
	bird.flying = false
	game_running = false
	game_over = true
	if score > 10:
		$GameOver/Screen/Medal/Bronze.show()
	elif score > 20: 
		$GameOver/Screen/Medal/Silver.show()
	elif score > 30: 
		$GameOver/Screen/Medal/Gold.show()
	elif score > 40: 
		$GameOver/Screen/Medal/Platinum.show()
	score_node.hide()

func bird_hit():
	bird.falling = true
	stop_game()

func _on_ground_hit():
	bird.falling = false
	stop_game()
	
func show_flash():
	flash.show()
	flash.modulate.a = 0.0
	
	var tween = create_tween()
	tween.set_ease(Tween.EASE_OUT)  # Плавное затухание
	tween.set_trans(Tween.TRANS_QUAD)
	
	tween.tween_property(flash, "modulate:a", 0.5, 0.08)
	tween.tween_property(flash, "modulate:a", 0.0, 0.25)
	tween.tween_callback(flash.hide)

func _on_restart_button_pressed() -> void:
	new_game()

# Функция сохранения игры
func save_game():
	var save_data = {
		"best_score": best_score
	}
	
	var save_file = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if save_file:
		save_file.store_string(JSON.stringify(save_data))
		save_file.close()
	else:
		print("Failed to save game")

# Функция загрузки игры
func load_game():
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		print("Save file not found")
		return
		
	var save_file = FileAccess.open(SAVE_FILE_PATH, FileAccess.READ)
	if save_file:
		var json_string = save_file.get_as_text()
		save_file.close()
		
		var json = JSON.new()
		var parse_result = json.parse(json_string)
		
		if parse_result == OK:
			var save_data = json.data
			if save_data.has("best_score"):
				best_score = save_data["best_score"]
				print("Game loaded! Best score: ", best_score)
			else:
				best_score = 0
		else:
			print("Failed to parse save file")
	else:
		print("Failed to open save file")


func _on_resume_button_pressed() -> void:
	resume()

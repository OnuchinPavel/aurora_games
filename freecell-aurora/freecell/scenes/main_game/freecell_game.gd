class_name FreecellGame
extends Node

const BASE_SCREEN = Vector2(1264, 1920)


enum GameState {WIN = 1, LOSE = 2, PLAYING = 3}


const suits = ["Heart", "Spade", "Diamond", "Club"]
const auto_move_timer_wating_time = 0.2
const game_generating_timer_waiting_time = 0.05


var freecells := []
var foundations := []
var tableaus := []
var all_cards := []
var card_factory: FreecellCardFactory
var game_seed := 0
var is_creating_new_game := false
var auto_move_timer: Timer
var auto_move_target := {}
var auto_moving_map := {}
var game_generating_timer: Timer
var elapsed_time := 0
var game_timer: Timer
var move_count := 0
var undo_count := 0
var score := 0
var game_state := GameState.PLAYING
var is_game_running := false
var record_manager: RecordManager
var menu_scene = load("res://freecell/scenes/menu/menu.tscn")
var record_manager_scene = preload("res://freecell/scenes/local_db/record_manager.tscn")


@onready var card_manager = $CardManager
@onready var game_generator = $GameGenerator
@onready var start_position = $CardManager/StartPosition
@onready var time_display = $Time
@onready var score_display = $Score
@onready var moves_display = $Moves
@onready var restart_game_dialog = $RestartGameDialog
@onready var go_to_menu_dialog = $GoToMenuDialog
@onready var information = $Information
@onready var camera = $Camera2D


const SAVE_FILE_PATH = "user://save.json"


## Сохраняет текущее состояние игры в файл save.json
func save_game() -> bool:
	# Проверяем, что игра запущена
	if not is_game_running:
		push_error("Cannot save game: game is not running")
		return false
	
	# Собираем данные для сохранения
	var save_data = {
		"version": "1.0",  # Версия формата сохранения
		"game_seed": game_seed,
		"elapsed_time": elapsed_time,
		"move_count": move_count,
		"undo_count": undo_count,
		"score": score,
		"game_state": game_state,
		"is_game_running": is_game_running,
		"freecells": _serialize_container_array(freecells),
		"foundations": _serialize_container_array(foundations),
		"tableaus": _serialize_container_array(tableaus)
	}
	
	# Преобразуем в JSON
	var json_string = JSON.stringify(save_data, "\t")
	
	# Сохраняем в файл
	var file = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open save file for writing: " + str(FileAccess.get_open_error()))
		return false
	
	file.store_string(json_string)
	file.close()
	
	print("Game saved successfully to: " + SAVE_FILE_PATH)
	return true



## Загружает сохраненное состояние игры из файла save.json
func load_game() -> bool:
	# Проверяем существование файла
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		push_error("Save file does not exist: " + SAVE_FILE_PATH)
		return false
	
	# Читаем файл
	var file = FileAccess.open(SAVE_FILE_PATH, FileAccess.READ)
	if file == null:
		push_error("Failed to open save file for reading: " + str(FileAccess.get_open_error()))
		return false
	
	var json_string = file.get_as_text()
	file.close()
	
	# Парсим JSON
	var json = JSON.new()
	var parse_result = json.parse(json_string)
	if parse_result != OK:
		push_error("Failed to parse save file JSON: " + json.get_error_message())
		return false
	
	var save_data = json.data
	if save_data == null or typeof(save_data) != TYPE_DICTIONARY:
		push_error("Invalid save data format")
		return false
	
	# Останавливаем текущую игру если она запущена
	if is_game_running:
		game_state = GameState.LOSE
		_end_game()
	
	# Предотвращаем создание новой игры
	is_creating_new_game = true
	
	# Останавливаем таймер
	if game_timer != null:
		game_timer.stop()
	
	# Очищаем все карты
	_reset_cards_in_game()
	
	# Восстанавливаем состояние игры
	game_seed = save_data.get("game_seed", 0)
	elapsed_time = save_data.get("elapsed_time", 0)
	_set_elapsed_time(elapsed_time)
	move_count = save_data.get("move_count", 0)
	undo_count = save_data.get("undo_count", 0)
	score = save_data.get("score", 0)
	game_state = save_data.get("game_state", GameState.PLAYING)
	is_game_running = save_data.get("is_game_running", false)
	
	## Сохраняем значения перед размещением карт
	#var saved_move_count = move_count
	#var saved_undo_count = undo_count
	#var saved_score = score
	
	# Восстанавливаем карты в контейнерах
	await _deserialize_and_place_cards(save_data)
	
	# Восстанавливаем правильные значения счетчиков
	#move_count = saved_move_count
	#undo_count = saved_undo_count
	#score = saved_score
	
	# Обновляем UI
	_update_score()
	_update_information()
	
	# Обновляем состояние карт в таблицах
	for tableau in tableaus:
		tableau.is_initializing = false
		_update_cards_can_be_interactwith(tableau)
	
	# Запускаем таймер если игра была запущена
	if is_game_running:
		game_timer.start()
	
	is_creating_new_game = false
	
	print("Game loaded successfully from: " + SAVE_FILE_PATH)
	return true


## Сериализует массив контейнеров в массив массивов имен карт
func _serialize_container_array(containers: Array) -> Array:
	var result = []
	for container in containers:
		var card_names = []
		for card in container._held_cards:
			card_names.append(card.card_name)
		result.append(card_names)
	return result


## Десериализует данные сохранения и размещает карты в контейнерах
func _deserialize_and_place_cards(save_data: Dictionary) -> void:
	# Отключаем инициализацию для tableaus
	for tableau in tableaus:
		tableau.is_initializing = true
	
	# Создаем все необходимые карты в start_position
	var all_card_names = []
	
	# Собираем все имена карт из всех контейнеров
	for freecell_data in save_data.get("freecells", []):
		all_card_names.append_array(freecell_data)
	
	for foundation_data in save_data.get("foundations", []):
		all_card_names.append_array(foundation_data)
	
	for tableau_data in save_data.get("tableaus", []):
		all_card_names.append_array(tableau_data)
	
	# Создаем все карты
	for card_name in all_card_names:
		var card = card_factory.create_card(card_name, start_position)
		all_cards.append(card)
	
	# Небольшая задержка для инициализации карт
	await get_tree().create_timer(0.05).timeout
	
	# Размещаем карты в freecells
	var freecells_data = save_data.get("freecells", [])
	for i in range(min(freecells_data.size(), freecells.size())):
		var card_names = freecells_data[i]
		for card_name in card_names:
			var card = _find_card_by_name(card_name)
			if card != null:
				freecells[i].init_move_cards([card], false)
				#freecells[i].move_cards([card], -1, false)
	
	# Размещаем карты в foundations
	var foundations_data = save_data.get("foundations", [])
	for i in range(min(foundations_data.size(), foundations.size())):
		var card_names = foundations_data[i]
		for card_name in card_names:
			var card = _find_card_by_name(card_name)
			if card != null:
				foundations[i].init_move_cards([card], false)
				#foundations[i].move_cards([card], -1, false)
	
	# Размещаем карты в tableaus
	var tableaus_data = save_data.get("tableaus", [])
	for i in range(min(tableaus_data.size(), tableaus.size())):
		var card_names = tableaus_data[i]
		for card_name in card_names:
			var card = _find_card_by_name(card_name)
			if card != null:
				tableaus[i].init_move_cards([card], false)
				#tableaus[i].move_cards([card], -1, false)
				await get_tree().create_timer(0.02).timeout  # Небольшая задержка для плавности


## Вспомогательная функция для поиска карты по имени
func _find_card_by_name(card_name: String) -> Card:
	for card in all_cards:
		if card.card_name == card_name:
			return card
	return null


func _notification(what):
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		PycoLog.log_event_by_type("pause", {})
		Engine.max_fps = 1
		if is_game_running and game_state == GameState.PLAYING:
			save_game()
		#pause
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		PycoLog.log_event_by_type("resume", {})
		Engine.max_fps = 60
		#resumes

func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 60
	
	var screen_size = get_viewport().get_visible_rect().size
	var screen_width = screen_size.x
	var screen_height = screen_size.y
	
	# Вычисляем соотношения сторон
	var base_aspect = float(BASE_SCREEN.x) / float(BASE_SCREEN.y)
	var screen_aspect = float(screen_width) / float(screen_height)
	
	# Вычисляем коэффициенты масштабирования
	var width_scale = screen_width / BASE_SCREEN.x
	var height_scale = screen_height / BASE_SCREEN.y
	
	# Выбираем минимальный масштаб, чтобы вся игра поместилась на экране
	var zoom_factor = min(width_scale, height_scale)
	camera.position.x = BASE_SCREEN.x / 2
	camera.position.y = BASE_SCREEN.y / 2
	
	# Применяем зум к камере
	camera.zoom = Vector2(zoom_factor, zoom_factor)
	
	_ensure_record_manager()
	_set_record_manager()
	_set_containers()
	_set_ui_buttons()
	_set_auto_mover()
	_set_game_generating_timer()
	_set_game_timer()
	_update_information()
	
	# Автозапуск новой игры
	_autostart_game()



func _ensure_record_manager() -> void:
	# Проверяем есть ли RecordManager, если нет - создаем
	var existing_manager = get_tree().root.get_node_or_null("RecordManager")
	if existing_manager == null:
		var record_manager_instance = record_manager_scene.instantiate()
		get_tree().root.add_child(record_manager_instance)



## Замените функцию _autostart_game() на эту версию:
func _autostart_game() -> void:
	# Проверяем наличие сохранения
	if FileAccess.file_exists(SAVE_FILE_PATH):
		print("Found save file, attempting to load...")
		var load_success = await load_game()
		if load_success:
			print("Save loaded successfully!")
			return
		else:
			print("Failed to load save, starting new game...")
	else:
		print("No save file found, starting new game...")
	
	# Если сохранения нет или загрузка не удалась - создаем новую игру
	game_seed = randi() % 1000000 + 1
	new_game()


func maximum_number_of_super_move(tableau: Tableau) -> int:
	var empty_freecells = _count_remaining_freecell()
	var empty_tableaus = _count_remaining_tableaus()
	var result = pow(2, empty_tableaus) * (empty_freecells + 1)
	if tableau != null and tableau.is_empty():
		@warning_ignore("integer_division")
		result = result / 2
	return result


func hold_multiple_cards(card: Card, tableau: Tableau) -> void:
	var current_card: Card = null
	var holding_card_list := []
	var max_super_move = maximum_number_of_super_move(null)
	for i in range(tableau._held_cards.size() - 1, -1, -1):
		var target_card = tableau._held_cards[i]
		if current_card == null:
			current_card = target_card
			holding_card_list.append(current_card)
		elif holding_card_list.size() >= max_super_move:
			holding_card_list.clear()
			return 
		elif current_card.is_next_number(target_card) and current_card.is_different_color(target_card):
			current_card = target_card
			holding_card_list.append(current_card)
			if current_card == card:
				break
		else:
			holding_card_list.clear()
			return
		if current_card == card:
			break
	
	for target_card in holding_card_list:
		if target_card != card:
			# Transition to HOLDING state via State Machine
			target_card.change_state(DraggableObject.DraggableState.HOLDING)
	return


func update_all_tableaus_cards_can_be_interactwith(use_auto_move: bool = true) -> void:
	for tableau in tableaus:
		if tableau.is_initializing:
			continue
		_update_cards_can_be_interactwith(tableau)
		if use_auto_move:
			_check_auto_move(tableau)
	for freecell in freecells:
		if use_auto_move:
			_check_auto_move(freecell)

	_update_score()
	game_state = _get_game_state()
	
	match game_state:
		GameState.WIN:
			_show_result_popup(true)
			_end_game()
		GameState.LOSE:
			_show_result_popup(false)
			_end_game()
		GameState.PLAYING:
			pass
	_update_information()


func new_game() -> void:
	PycoLog.log_event_by_type("new_game", {
		"moves": move_count,
		"undo": undo_count,
		"score": score,
		"time": elapsed_time,
		"seed": seed,
	})
	
	if is_game_running:
		game_state = GameState.LOSE
		_end_game()
	if is_creating_new_game:
		return
	is_creating_new_game = true
	if game_timer != null:
		game_timer.stop()

	move_count = 0
	undo_count = 0
	score = 0
	_set_elapsed_time(0)
	_reset_cards_in_game()
	await _generate_cards()
	_start_game()
	is_creating_new_game = false
	is_game_running = true


func _get_game_state() -> GameState:
	var win_condition = _check_win_condition()
	if win_condition:
		return GameState.WIN
	
	var lose_condition = _check_lose_condition()
	if lose_condition:
		return GameState.LOSE
	
	return GameState.PLAYING


func _update_cards_can_be_interactwith(tableau: Tableau) -> void:
	var current_card: Card = null
	var count := 0
	var max_super_move = maximum_number_of_super_move(null)
	for card in tableau._held_cards:
		card.can_be_interacted_with = false
	for i in range(tableau._held_cards.size() - 1, -1, -1):
		var target_card = tableau._held_cards[i]
		if current_card == null:
			current_card = target_card
			target_card.can_be_interacted_with = true
			count += 1
		elif count >= max_super_move:
			return
		elif current_card.is_next_number(target_card) and current_card.is_different_color(target_card):
			current_card = target_card
			target_card.can_be_interacted_with = true
			count += 1
		else:
			return
		if current_card.number == PlayingCard.Number._K:
			return


func _get_foundation(suit: PlayingCard.Suit) -> Foundation:
	match suit:
		PlayingCard.Suit.SPADE:
			return foundations[1]
		PlayingCard.Suit.HEART:
			return foundations[0]
		PlayingCard.Suit.DIAMOND:
			return foundations[2]
		PlayingCard.Suit.CLUB:
			return foundations[3]
		_:
			return null


func _get_minimum_number(a: Foundation, b: Foundation) -> int:
	var a_top_card = a.get_top_card()
	var b_top_card = b.get_top_card()
	var a_top_number = 0
	var b_top_number = 0
	if a_top_card != null:
		a_top_number = a_top_card.number
	if b_top_card != null:
		b_top_number = b_top_card.number
	return min(a_top_number, b_top_number)
	

func _get_minimum_number_in_foundation(card_color: PlayingCard.CardColor) -> int:
	if card_color == PlayingCard.CardColor.BLACK:
		return _get_minimum_number(_get_foundation(PlayingCard.Suit.SPADE), _get_foundation(PlayingCard.Suit.CLUB))
	elif card_color == PlayingCard.CardColor.RED:
		return _get_minimum_number(_get_foundation(PlayingCard.Suit.HEART), _get_foundation(PlayingCard.Suit.DIAMOND))
	else:
		return -1


func _check_auto_move(container) -> void:
	if container._held_cards.is_empty():
		return
	var top_card = container._held_cards.back()
	var suit = top_card.suit
	var card_color = top_card.card_color
	var opposite_color := PlayingCard.CardColor.NONE
	if card_color == PlayingCard.CardColor.BLACK:
		opposite_color = PlayingCard.CardColor.RED
	elif card_color == PlayingCard.CardColor.RED:
		opposite_color = PlayingCard.CardColor.BLACK
	
	var foundation = _get_foundation(suit)
	var top_card_of_foundation = foundation.get_top_card()
	
	var result := false
	if top_card_of_foundation == null:
		if top_card.number == 1:
			result = true
	else:
		var min_other_color_number = _get_minimum_number_in_foundation(opposite_color)
		if top_card_of_foundation.is_next_number(top_card) and top_card.number <= min_other_color_number + 1:
			result = true
	
	if result:
		auto_move_target = {
			"card": top_card,
			"foundation": foundation
		}
		if auto_moving_map.find_key(top_card):
			return
		auto_moving_map[top_card] = foundation
		_set_all_card_control(true)
		auto_move_timer.start(auto_move_timer_wating_time)


func _set_containers() -> void:
	for i in range(1, 5):
		var freecell = card_manager.get_node("Freecell_%d" % i)
		freecells.append(freecell)
		freecell.freecell_game = self
		
	for suit in suits:
		var foundation = card_manager.get_node("Foundation_%s" % suit)
		foundations.append(foundation)
		foundation.freecell_game = self
		
	for i in range(1, 9):
		var tableau = card_manager.get_node("Tableau_%d" % i)
		tableaus.append(tableau)
		tableau.freecell_game = self


func _set_auto_mover() -> void:
	auto_move_timer = Timer.new()
	auto_move_timer.wait_time = auto_move_timer_wating_time
	auto_move_timer.one_shot = true
	auto_move_timer.timeout.connect(_on_timeout)
	add_child(auto_move_timer)


func _set_game_generating_timer() -> void:
	game_generating_timer = Timer.new()
	game_generating_timer.wait_time = game_generating_timer_waiting_time
	game_generating_timer.one_shot = true
	add_child(game_generating_timer)


func _set_elapsed_time(time) -> void:
	elapsed_time = time
	var total_seconds = int(elapsed_time)
	var minutes = total_seconds / 60
	var seconds = total_seconds % 60
	if time_display:
		time_display.text = "%02d:%02d" % [minutes, seconds]



func _set_game_timer() -> void:
	if game_timer == null:
		game_timer = Timer.new()
		game_timer.wait_time = 1.0
		game_timer.one_shot = false
		game_timer.timeout.connect(_on_game_timer_timeout)
		add_child(game_timer)
	_set_elapsed_time(0)


func _on_game_timer_timeout() -> void:
	_set_elapsed_time(elapsed_time + 1)
	_update_information()


func _start_game() -> void:
	move_count = 0
	undo_count = 0
	score = 0
	_set_elapsed_time(0)
	game_timer.start()
	_update_information()


func _end_game() -> void:
	game_timer.stop()
	#record_manager.make_record(game_seed, move_count, undo_count, elapsed_time, score, game_state)
	print("move: %d, undo: %d, score: %d, time: %d" % [move_count, undo_count, score, elapsed_time])
	PycoLog.log_event_by_type("end_game", {
		"moves": move_count,
		"undo": undo_count,
		"score": score,
		"time": elapsed_time,
		"seed": seed,
	})
	is_game_running = false


func _update_score() -> void:
	score = 0
	for foundation in foundations:
		score += foundation._held_cards.size() * 10
	score -= move_count
	score -= undo_count * 3
	score_display.text = str(score)
	
	moves_display.text = str(move_count)
	_update_information()


func _set_record_manager() -> void:
	var record_manager_instance = record_manager_scene.instantiate()
	get_tree().root.add_child.call_deferred(record_manager_instance)
	var node = get_tree().root.get_node("RecordManager")
	record_manager = node as RecordManager


func _on_button_restart_game_pressed() -> void:
	if is_game_running:
		restart_game_dialog.popup_centered()
	else:
		# Генерируем новый seed для новой игры
		game_seed = randi() % 1000000 + 1
		new_game()


func _on_button_undo_pressed() -> void:
	if is_game_running:
		card_manager.undo()


func _on_button_menu_pressed() -> void:
	if is_game_running:
		go_to_menu_dialog.popup_centered()
	else:
		_new_game()


func _set_ui_buttons() -> void:
	var button_restart_game = $ButtonRestart
	button_restart_game.connect("pressed", _on_button_restart_game_pressed)
	var button_undo = $ButtonUndo
	button_undo.connect("pressed", _on_button_undo_pressed)
	var button_new_game = $ButtonNewGame
	button_new_game.connect("pressed", _on_button_new_game_pressed)
	go_to_menu_dialog.connect("confirmed", _new_game)

	
	restart_game_dialog.connect("confirmed", _on_restart_confirmed)

func _on_button_new_game_pressed() -> void:
	if is_game_running:
		go_to_menu_dialog.popup_centered()
	else:
		# Генерируем новый seed для новой игры
		game_seed = randi() % 1000000 + 1
		new_game()


func _on_restart_confirmed() -> void:
	# Рестарт с тем же seed
	new_game()


func _on_timeout() -> void:
	var target_card = auto_move_target["card"]
	var target_foundation = auto_move_target["foundation"]
	target_foundation.auto_move_cards([target_card])
	auto_moving_map.erase(target_card)
	if auto_moving_map.size() == 0:
		_set_all_card_control(false)
	_update_information()


func _reset_cards_in_game() -> void:
	for freecell in freecells:
		freecell.clear_cards()
	for foundation in foundations:
		foundation.clear_cards()
	for tableau in tableaus:
		tableau.clear_cards()
	start_position.clear_cards()
	all_cards.clear()
	auto_moving_map.clear()
	card_manager.reset_history()
	
	if card_factory == null:
		card_factory = $CardManager/FreecellCardFactory


func _count_remaining_freecell() -> int:
	var count = 0
	for freecell in freecells:
		if freecell.is_empty():
			count += 1
	return count


func _count_remaining_tableaus() -> int:
	var count = 0
	for tableau in tableaus:
		if tableau.is_empty():
			count += 1
	return count


func _generate_cards() -> void:
	var deck = game_generator.deal(game_seed)
	var cards_str = game_generator.generate_cards(deck)
	
	for tableau in tableaus:
		tableau.is_initializing = true
	
	for i in range(cards_str.size() - 1, -1, -1):
		var card_name = cards_str[i]
		var card = card_factory.create_card(card_name, start_position)
		all_cards.append(card)

	var current_index := 0
	var offset := tableaus.size()
	for i in range(start_position._held_cards.size() - 1, -1, -1):
		var card = start_position._held_cards[i]
		var tableau = tableaus[current_index]
		tableau.init_move_cards([card], false)
		current_index = (current_index + 1) % offset
		game_generating_timer.start(game_generating_timer_waiting_time)
		await game_generating_timer.timeout
		
	for tableau in tableaus:
		tableau.is_initializing = false
		_update_cards_can_be_interactwith(tableau)


func _new_game() -> void:
	game_seed = randi() % 1000000 + 1
	new_game()
	#print("NEWGA<ME")
	#if is_game_running:
		#game_state = GameState.LOSE
		#_end_game()
	#var menu_instance = menu_scene.instantiate()
	#get_tree().root.add_child(menu_instance)
	#get_node("/root/FreecellGame").queue_free()
	

func _set_all_card_control(disable: bool) -> void:
	for card in all_cards:
		card.is_stop_control = disable


func _check_win_condition() -> bool:
	for foundation in foundations:
		if foundation._held_cards.size() != 13:
			return false
	return true


func _check_card_can_be_anywhere(card: Card) -> bool:
	for tableau in tableaus:
		if tableau._card_can_be_added([card]):
			return true
	for freecell in freecells:
		if freecell._card_can_be_added([card]):
			return true
	for foundation in foundations:
		if foundation._card_can_be_added([card]):
			return true
	return false


func _check_lose_condition() -> bool:
	for tableau in tableaus:
		var top_card = tableau.get_top_card()
		if top_card == null:
			return false
		if _check_card_can_be_anywhere(top_card):
			return false
	
	for freecell in freecells:
		if freecell.is_empty():
			return false
		if _check_card_can_be_anywhere(freecell.get_top_card()):
			return false
	
	return true


func _update_information() -> void:
	var text = "seed: " + str(game_seed) + \
		",  move: " + str(move_count) + \
		",  undo: " + str(undo_count) + \
		",  time: " + str(elapsed_time) + \
		",  score: " + str(score)
	
	match game_state:
		GameState.WIN:
			text += ",  state: win"
		GameState.LOSE:
			text += ",  state: lose"
		GameState.PLAYING:
			text += ",  state: playing"
	
	information.text = text
	#record_manager.save_running_game_info(game_seed, move_count, undo_count, elapsed_time, score, game_state)


func _show_result_popup(is_win: bool) -> void:
	var dialog = $ResultDialog  # The AcceptDialog node
	var body_text = dialog.get_node("BodyText") as RichTextLabel
	
	if is_win:
		dialog.title = "Поздравляем!"
	else:
		dialog.title = "Игра окончена"

	body_text.bbcode_enabled = true
	body_text.clear()

	var win_text = ""
	if is_win:
		win_text = "[color=green]Win[/color]"
	else:
		win_text = "[color=red]Lose[/color]"
	
	var text_body = ""
	#text_body += "\t\t%s\n" % win_text
	#text_body += "Seed:\t\t\t%d\n" % game_seed
	text_body += "Время:\t\t\t%d\n" % elapsed_time
	text_body += "Счет:\t\t\t%d\n" % score
	text_body += "Ходов:\t\t\t%d\n" % move_count
	text_body += "Отменено:\t\t\t%d\n" % undo_count

	body_text.bbcode_text = text_body

	dialog.popup_centered()

extends Node2D

const BASE_SCREEN = Vector2(1080, 1920)

@export var continue_button: TextureButton
@export var continue_text: Label
@export var choose_difficult_modal: Node2D
@export var camera: Camera2D
@export var max_errors_new: Label
@export var max_errors_slider: HSlider
@export var current_day: Label
@export var stats_modal: Node2D

var current_difficult: int = 30

@export var games_count: Label
@export var win_count: Label
@export var win_rate: Label
@export var best_time: Label
@export var mean_time: Label
@export var curr_win_streak: Label
@export var best_win_streak: Label

var current_difficulty_index: int = 3 # Индекс для Settings.DIFFICULTS.keys(). [15, 20, 30, 40, 50] -> 30 is index 2. 40 is index 3 in the key list.
var difficulty_keys: Array # Отсортированные ключи сложности: [15, 20, 30, 40, 50]
@export var diff_label: Label # Добавим @export, чтобы привязать к Diff label в StatsScreen

var tween: Tween 

var selected_max_errors: int = 3

func _notification(what):
	if what == NOTIFICATION_APPLICATION_PAUSED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or \
		 what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		PycoLog.log_event_by_type("pause", {})
		Engine.max_fps = 1
	elif what == NOTIFICATION_APPLICATION_RESUMED or \
		 what == NOTIFICATION_WM_WINDOW_FOCUS_IN or \
		 what == NOTIFICATION_APPLICATION_FOCUS_IN:
		PycoLog.log_event_by_type("resume", {})
		Engine.max_fps = 60
		


func _ready():
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Engine.max_fps = 60
	 
	difficulty_keys = Settings.DIFFICULTS.keys()
	difficulty_keys.sort()
	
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
	
	# Применяем зум к камере
	camera.zoom = Vector2(zoom_factor, zoom_factor)
	
	# Инициализируем состояние меню
	_update_continue_button()
	
	# Скрываем модальное окно выбора сложности при старте
	choose_difficult_modal.visible = false
	stats_modal.visible = false
	
	max_errors_new.text = str(int(max_errors_slider.value))
	
	var datetime = Time.get_datetime_dict_from_system()

	var day = datetime["day"]
	var month = datetime["month"]
	current_day.text = "%02d.%02d" % [day, month]

func _on_new_game_pressed() -> void:
	# Показываем модальное окно с анимацией
	choose_difficult_modal.visible = true
	choose_difficult_modal.modulate.a = 0.5  # Начинаем с прозрачности 0.5
	
	# Создаём анимацию появления
	if tween:
		tween.kill()  # Останавливаем предыдущую анимацию если она есть
	
	tween = create_tween()
	tween.tween_property(choose_difficult_modal, "modulate:a", 1.0, 0.2)  # 0.2 секунды анимация

func _on_continue_pressed() -> void:
	# Просто запускаем главную сцену
	# Main сама загрузит сохранение в своём _ready()
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

func _update_continue_button():
	# Проверяем есть ли сохранение
	if Settings.has_save():
		# Загружаем данные сохранения
		var save_data = Settings.load_game()
		
		if not save_data.is_empty():
			# Показываем кнопку
			continue_button.visible = true
			
			# Получаем время и сложность
			var elapsed_time = save_data.get("elapsed_time", 0.0)
			var difficulty = save_data.get("difficulty", 30)
			
			# Форматируем время в MM:SS
			var total_seconds = int(elapsed_time)
			var minutes = total_seconds / 60
			var seconds = total_seconds % 60
			var time_str = "%02d:%02d" % [minutes, seconds]
			
			# Получаем название сложности из словаря
			var difficulty_name = Settings.DIFFICULTS.get(int(difficulty), "Неизвестно")
			
			# Обновляем текст
			continue_text.text = "%s - %s" % [time_str, difficulty_name]
		else:
			# Если загрузка не удалась, скрываем кнопку
			continue_button.visible = false
	else:
		# Сохранения нет - скрываем кнопку
		continue_button.visible = false


func _start_new_game(difficulty: int):
	# Удаляем старое сохранение
	Settings.delete_save()
	
	Settings.difficulty = difficulty
	Settings.max_errors = selected_max_errors
	Settings.seed = -1
	Settings.is_daily = false
	
	# Запускаем главную сцену
	# Main создаст новую игру с выбранной сложностью
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

func _on_very_easy_pressed() -> void:
	_start_new_game(15)

func _on_easy_pressed() -> void:
	_start_new_game(20)

func _on_normal_pressed() -> void:
	_start_new_game(30)

func _on_hard_pressed() -> void:
	_start_new_game(40)

func _on_very_hard_pressed() -> void:
	_start_new_game(55)

func _on_close_choose_difficult_pressed() -> void:
	choose_difficult_modal.visible = false

func _on_max_errors_slider_value_changed(value: float) -> void:
	selected_max_errors = int(value)
	if value <= 0:
		max_errors_new.text = "Бесконечно"
	else:
		max_errors_new.text = str(selected_max_errors)


func get_daily_seed() -> int:
	# Получаем текущую дату
	var datetime = Time.get_datetime_dict_from_system()
	var day = datetime["day"]
	var month = datetime["month"]
	var year = datetime["year"]
	
	# Создаем уникальный seed на основе даты
	# Формула: год * 10000 + месяц * 100 + день
	var daily_seed = year * 10000 + month * 100 + day
	
	print("Daily seed for %d.%02d.%d: %d" % [day, month, year, daily_seed])
	return daily_seed

func _on_daily_button_pressed() -> void:
	PycoLog.log_event_by_type("daily_start", {})
	# Удаляем старое сохранение
	Settings.delete_save()
	
	# Устанавливаем параметры для ежедневного задания
	Settings.difficulty = 40  # Сложная сложность
	Settings.max_errors = 3   # Всегда 3 ошибки
	Settings.seed = get_daily_seed()  # Устанавливаем seed дня
	Settings.is_daily = true
	
	# Запускаем игру
	get_tree().change_scene_to_file("res://scenes/Main.tscn")


func _on_close_stats_pressed() -> void:
	stats_modal.visible = false


func _on_open_stats_pressed() -> void:
	PycoLog.log_event_by_type("show_stats", {})
	# Инициализируем массив ключей сложности при первом открытии
	if difficulty_keys.is_empty():
		difficulty_keys = Settings.DIFFICULTS.keys()
		difficulty_keys.sort()
	
	# Убедимся, что текущий индекс сложности корректен
	if current_difficulty_index < 0 or current_difficulty_index >= difficulty_keys.size():
		current_difficulty_index = difficulty_keys.size() - 1 # Начнем с самой высокой
		
	# Обновляем статистику перед показом
	_update_stats_display() 
	
	stats_modal.visible = true
	stats_modal.modulate.a = 0.5  # Начинаем с прозрачности 0.5
	
	# Создаём анимацию появления
	if tween:
		tween.kill()  # Останавливаем предыдущую анимацию если она есть
	
	tween = create_tween()
	tween.tween_property(stats_modal, "modulate:a", 1.0, 0.2)  # 0.2 секунды анимация


func _on_prev_diff_pressed() -> void:
	if difficulty_keys.is_empty():
		return
		
	# Уменьшаем индекс, переходя к предыдущей сложности
	current_difficulty_index -= 1
	
	# Если дошли до начала, переходим на последнюю (циклический переход)
	if current_difficulty_index < 0:
		current_difficulty_index = difficulty_keys.size() - 1 
		
	_update_stats_display()


func _on_next_diff_pressed() -> void:
	if difficulty_keys.is_empty():
		return
		
	# Увеличиваем индекс, переходя к следующей сложности
	current_difficulty_index += 1
	
	# Если дошли до конца, переходим на первую (циклический переход)
	if current_difficulty_index >= difficulty_keys.size():
		current_difficulty_index = 0
		
	_update_stats_display()


# Обновление полей статистики для текущей сложности
func _update_stats_display() -> void:
	if difficulty_keys.is_empty():
		return
		
	# Получаем текущий код сложности (15, 20, 30, 40, 50)
	var current_diff_code: int = difficulty_keys[current_difficulty_index]
	
	# Получаем название сложности (Начинающий, Легкий, ...)
	var difficulty_name: String = Settings.DIFFICULTS.get(current_diff_code, "Неизвестно")
	
	# Обновляем заголовок с названием сложности
	# NOTE: Предполагая, что ты привязал @export var diff_label: Label
	if is_instance_valid(diff_label):
		diff_label.text = difficulty_name
	
	# Получаем статистику из глобального скрипта Stats
	var stats_data: Dictionary = Stats.get_stats_for_difficulty(current_diff_code)
	
	# Извлекаем и форматируем данные. Если данных нет, используем дефолтные значения.
	var total_games: int = stats_data.get("started", 0)
	var wins: int = stats_data.get("wins", 0)
	var win_rate_val: float = 0.0
	if total_games > 0:
		win_rate_val = float(wins) / total_games * 100.0
	
	var best_time_seconds: float = stats_data.get("best_time", 0.0)
	var mean_time_seconds: float = stats_data.get("avg_time", 0.0)
	
	# Форматирование времени
	var best_time_str: String = _format_time(best_time_seconds)
	var mean_time_str: String = _format_time(mean_time_seconds)
	
	# Заполняем Label-поля
	games_count.text = str(int(total_games))
	win_count.text = str(int(wins))
	win_rate.text = "%d%%" % float(win_rate_val)
	best_time.text = best_time_str
	mean_time.text = mean_time_str
	curr_win_streak.text = str(int(stats_data.get("current_streak", 0)))
	best_win_streak.text = str(int(stats_data.get("best_streak", 0)))

# Вспомогательная функция для форматирования времени
func _format_time(time_seconds: float) -> String:
	if time_seconds <= 0.0:
		return "--:--"
	var total_seconds: int = int(time_seconds)
	var minutes: int = total_seconds / 60
	var seconds: int = total_seconds % 60
	return "%02d:%02d" % [minutes, seconds]

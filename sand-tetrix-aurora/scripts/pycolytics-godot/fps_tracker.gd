extends Node

class_name FPSTracker

var session_start_time: float
var total_frames: int = 0
var fps_samples: Array[float] = []
var frame_times: Array[float] = []

# Настройки сбора данных
var sample_interval: float = 10.0
var max_samples: int = 1000  # ограничиваем количество образцов
var last_sample_time: float = 0.0

# Статистика
var average_fps: float = 0.0
var min_fps: float = 999.0
var max_fps: float = 0.0
var fps_variance: float = 0.0
var frame_drops: int = 0  # количество кадров с FPS < 30

func _ready():
	session_start_time = Time.get_ticks_msec() / 1000.0
	last_sample_time = session_start_time
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta):
	total_frames += 1
	
	var current_time = Time.get_ticks_msec() / 1000.0
	var frame_time = delta
	
	if frame_times.size() < 100:  # Уменьшено с 1000
		frame_times.append(delta)
	else:
		# Заменяем старые значения циклично
		frame_times[total_frames % 100] = delta
	
	# Собираем образцы FPS
	if current_time - last_sample_time >= sample_interval:
		var current_fps = Engine.get_frames_per_second()
		collect_fps_sample(current_fps)
		last_sample_time = current_time

func collect_fps_sample(fps: float):
	fps_samples.append(fps)
	
	# Ограничиваем количество образцов
	if fps_samples.size() > max_samples:
		fps_samples.pop_front()
	
	# Обновляем статистику
	min_fps = min(min_fps, fps)
	max_fps = max(max_fps, fps)
	
	# Считаем дропы кадров
	if fps < 30:
		frame_drops += 1
	
	calculate_statistics()

func calculate_statistics():
	if fps_samples.size() == 0:
		return
	
	# Среднее значение
	var sum = 0.0
	for fps in fps_samples:
		sum += fps
	average_fps = sum / fps_samples.size()
	
	# Дисперсия FPS
	var variance_sum = 0.0
	for fps in fps_samples:
		variance_sum += pow(fps - average_fps, 2)
	fps_variance = variance_sum / fps_samples.size()

func get_session_stats() -> Dictionary:
	var session_duration = (Time.get_ticks_msec() / 1000.0) - session_start_time
	
	return {
		"session_duration": session_duration,
		"total_frames": total_frames,
		"average_fps": average_fps,
		"min_fps": min_fps,
		"max_fps": max_fps,
		"fps_variance": fps_variance,
		"frame_drops": frame_drops,
		"samples_collected": fps_samples.size(),
		"overall_fps": total_frames / session_duration if session_duration > 0 else 0,
		"model": OS.get_model_name()
	}

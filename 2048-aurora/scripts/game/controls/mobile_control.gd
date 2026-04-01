extends Node

const InputAction = preload("res://scripts/game/controls/input_action.gd").InputAction

@export var min_swipe_distance: float = 100.0:
	set(value):
		min_swipe_distance = value
		min_swipe_distance_squared = value * value

@export var max_diagonal_angle: float = 45.0:
	set(value):
		max_diagonal_angle = value
		max_diagonal_tan = tan(deg_to_rad(value))

@export var min_swipe_speed: float = 500.0

var active_swipes: Dictionary = {}
var min_swipe_distance_squared: float = 10000.0
var max_diagonal_tan: float = tan(deg_to_rad(45.0))

func _ready():
	min_swipe_distance_squared = min_swipe_distance * min_swipe_distance
	max_diagonal_tan = tan(deg_to_rad(max_diagonal_angle))

func _input(event: InputEvent):
	if event is InputEventScreenTouch:
		handle_touch_event(event)
	elif event is InputEventScreenDrag:
		handle_drag_event(event)

func handle_touch_event(event: InputEventScreenTouch):
	var index = event.index
	if event.pressed:
		var current_time = Time.get_ticks_usec()
		active_swipes[index] = {
			"start_position": event.position,
			"start_time": current_time,
			"last_position": event.position,
			"last_time": current_time
		}
	else:
		var swipe_data = active_swipes.get(index)
		if swipe_data:
			process_swipe(swipe_data)
			active_swipes.erase(index)

func handle_drag_event(event: InputEventScreenDrag):
	var index = event.index
	var swipe_data = active_swipes.get(index)
	if swipe_data:
		var prev_position = swipe_data["last_position"]
		var prev_time = swipe_data["last_time"]
		
		swipe_data["last_position"] = event.position
		swipe_data["last_time"] = Time.get_ticks_usec()
		
		# Расчет мгновенной скорости
		var delta = event.position - prev_position
		var dt = (swipe_data["last_time"] - prev_time) / 1_000_000.0
		if dt > 0:
			swipe_data["instant_speed"] = delta.length() / dt
		else:
			swipe_data["instant_speed"] = 0.0

func process_swipe(swipe_data: Dictionary):
	var total_delta = swipe_data["last_position"] - swipe_data["start_position"]
	var total_time = (swipe_data["last_time"] - swipe_data["start_time"]) / 1_000_000.0
	
	if total_time <= 0:
		return
	
	# Проверка общей дистанции
	if total_delta.length_squared() < min_swipe_distance_squared:
		return
	
	# Расчет средней скорости
	var average_speed = total_delta.length() / total_time
	var instant_speed = swipe_data.get("instant_speed", 0.0)
	
	if max(average_speed, instant_speed) < min_swipe_speed:
		return
	
	var direction = total_delta.normalized()
	var abs_x = abs(direction.x)
	var abs_y = abs(direction.y)
	
	if abs_y <= abs_x * max_diagonal_tan:
		GameEvents.input.emit(InputAction.SlideRight if direction.x > 0 else InputAction.SlideLeft)
	elif abs_x <= abs_y * max_diagonal_tan:
		GameEvents.input.emit(InputAction.SlideDown if direction.y > 0 else InputAction.SlideUp)

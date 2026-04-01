## Stock pile (deck) for Solitaire - the draw pile.
## Click to draw cards to Waste. When empty, click to recycle Waste back to Stock.
## Stores only card names, creates actual cards on demand.
class_name SolitaireStock
extends Control


## Number of cards to draw at once (1 = easy, 3 = classic)
@export var draw_count: int = 1


var solitaire_game  # SolitaireGame reference (set at runtime)
var card_names: Array[String] = []  # Only stores card names, not actual cards
var sensor: TextureRect  # Reference to the sensor node


func _ready() -> void:
	sensor = $Sensor
	_update_sensor_visibility()


func is_empty() -> bool:
	return card_names.is_empty()


func get_string() -> String:
	return "Stock: %d cards" % card_names.size()


## Initialize stock with card names (not actual cards)
func set_card_names(names: Array) -> void:
	card_names.clear()
	for name in names:
		card_names.append(name)
	_update_sensor_visibility()


## Draw card names from stock (actual cards will be created in game)
func draw_card_names() -> Array[String]:
	if is_empty():
		return []

	var names_to_draw: Array[String] = []
	var count = min(draw_count, card_names.size())

	# Take card names from top of stock
	for i in range(count):
		if not card_names.is_empty():
			var name = card_names.pop_back()
			names_to_draw.append(name)

	_update_sensor_visibility()
	return names_to_draw


## Reset stock from waste pile (receive card names back)
func recycle_from_waste(names: Array[String]) -> void:
	# Cards come in top-to-bottom order from waste
	# Reverse them so the order is preserved
	for i in range(names.size() - 1, -1, -1):
		card_names.append(names[i])

	_update_sensor_visibility()


## Update sensor visibility based on whether stock has cards
func _update_sensor_visibility() -> void:
	if sensor:
		sensor.visible = not card_names.is_empty()


## Handle click on stock (called by ClickArea button)
func _on_stock_clicked() -> void:
	if solitaire_game:
		solitaire_game.on_stock_clicked()

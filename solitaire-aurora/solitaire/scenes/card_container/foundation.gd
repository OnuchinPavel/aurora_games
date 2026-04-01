## Foundation pile for Solitaire - builds up from Ace to King by suit.
## Cards must match the foundation's suit and be placed in ascending order.
class_name SolitaireFoundation
extends Pile


## The suit this foundation accepts (Heart, Spade, Diamond, Club)
@export var suit := SolitairePlayingCard.Suit.NONE

## Texture to display on the Sensor (background image for empty foundation)
@export var sensor_card: Texture2D:
	set(value):
		sensor_card = value
		_update_sensor_texture()


var solitaire_game  # SolitaireGame reference (set at runtime)

@onready var sensor_node: TextureRect = $Sensor


func _ready() -> void:
	super._ready()
	# Cards in Foundation cannot be dragged out - only undo can remove them
	allow_card_movement = false
	# Apply sensor texture if set
	_update_sensor_texture()


## Update the Sensor node's texture
func _update_sensor_texture() -> void:
	if sensor_node and sensor_card:
		sensor_node.texture = sensor_card


func get_string() -> String:
	var card_info := ""
	var card = get_top_card()
	if card != null:
		card_info = card.get_string()
	var suit_str = SolitairePlayingCard.get_suit_as_string(suit)
	return "Foundation: %s, Top Card: %s" % [suit_str, card_info]


func move_cards(cards: Array, index: int = -1, with_history: bool = true) -> bool:
	# Record to our history manager before the move
	if with_history and solitaire_game.history_manager:
		var from = cards[0].card_container if not cards.is_empty() else null
		var from_indices: Array = []
		if from:
			for card in cards:
				from_indices.append(from._held_cards.find(card))
		solitaire_game.history_manager.record_card_move(cards, from, from_indices)

	# Move without using card_manager's history
	var result = super.move_cards(cards, index, false)
	if result:
		solitaire_game.move_count += 1
		# Don't check win condition yet - wait for card animation to complete
		solitaire_game.update_game_state(true, false)
	return result


func auto_move_cards(cards: Array) -> void:
	# Record auto-move to history manager (will be chained to previous action)
	if solitaire_game.history_manager and not cards.is_empty():
		var card = cards[0]
		var from = card.card_container
		var from_index = from._held_cards.find(card) if from else -1
		solitaire_game.history_manager.record_auto_move(card, from, from_index)

	# Move without recording to card_manager's history
	super.move_cards(cards, -1, false)
	# Don't check win condition yet - wait for card animation to complete
	solitaire_game.update_game_state(true, false)


func undo(cards: Array, from_indices: Array = []) -> void:
	super.undo(cards, from_indices)
	solitaire_game.update_game_state(false)


func get_top_card() -> SolitairePlayingCard:
	if _held_cards.is_empty():
		return null
	return _held_cards.back() as SolitairePlayingCard


func on_card_move_done(_card: Card):
	_update_target_z_index()
	# Check for win condition after card animation completes
	solitaire_game.check_win_after_card_animation()


## Validation: only single card of matching suit, starting with Ace, ascending order
func _card_can_be_added(cards: Array) -> bool:
	if cards.size() != 1:
		return false

	var _card = cards[0]
	var target_card = _card as SolitairePlayingCard
	if target_card == null:
		return false

	# Must match foundation suit
	if target_card.suit != suit:
		return false

	# If empty, must start with Ace
	if _held_cards.is_empty():
		return target_card.number == SolitairePlayingCard.Number._A

	# Otherwise, must be next number in sequence
	var current_top_card = _held_cards.back() as SolitairePlayingCard
	return current_top_card.is_next_number(target_card)


func _update_target_z_index() -> void:
	for i in range(_held_cards.size()):
		var card = _held_cards[i]
		# Cards in MOVING or HOLDING state need high z-index to appear above other cards
		if card.current_state == DraggableObject.DraggableState.MOVING or \
		   card.current_state == DraggableObject.DraggableState.HOLDING:
			card.stored_z_index = CardFrameworkSettings.VISUAL_PILE_Z_INDEX + i
		else:
			card.stored_z_index = i

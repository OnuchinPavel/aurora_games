## Tableau pile for Solitaire - descending order, alternating colors.
## Supports face-down cards that flip when revealed.
## Only Kings can be placed in empty tableaus.
class_name SolitaireTableau
extends Pile


## Maximum length (in pixels) that the card stack can occupy.
@export var max_stack_length: int
## Gap between face-down cards (smaller than face-up for compact display)
@export var face_down_gap: int = 10


var solitaire_game  # SolitaireGame reference (set at runtime)
var is_initializing := false


func _ready() -> void:
	super._ready()
	restrict_to_top_card = false


func is_empty() -> bool:
	return _held_cards.is_empty()


func on_card_pressed(card: Card):
	solitaire_game.hold_multiple_cards(card, self)


func get_string() -> String:
	var card_info := ""
	var card = get_top_card()
	if card != null:
		card_info = card.get_string()
	var held_card_size = _held_cards.size()
	return "Tableau: %d, Top Card: %s, Size: %d" % [unique_id, card_info, held_card_size]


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
		solitaire_game.update_game_state()
	return result


func init_move_cards(cards: Array) -> void:
	# During initialization, don't record history
	super.move_cards(cards, -1, false)


func undo(cards: Array, from_indices: Array = []) -> void:
	super.undo(cards, from_indices)
	solitaire_game.update_game_state(false)


func get_top_card() -> SolitairePlayingCard:
	if _held_cards.size() == 0:
		return null
	return _held_cards.back() as SolitairePlayingCard


## Called when a card finishes its move animation.
## Re-updates z_index to correct values now that all cards are in IDLE state.
func on_card_move_done(_card: Card):
	_update_target_z_index()


## Get the number of face-down cards in this tableau
func get_face_down_count() -> int:
	var count = 0
	for card in _held_cards:
		if not card.show_front:
			count += 1
	return count


## Flip the top face-down card if needed (called after a card is removed)
func reveal_top_card() -> void:
	if _held_cards.is_empty():
		return
	var top_card = _held_cards.back()
	if not top_card.show_front:
		top_card.show_front = true
		top_card.can_be_interacted_with = true
		if solitaire_game:
			solitaire_game.on_card_revealed(top_card)


## Validation: descending order, alternating colors, Kings on empty
func _card_can_be_added(_cards: Array) -> bool:
	# During initialization, accept any card
	if is_initializing:
		return true

	if _cards.is_empty():
		return false

	# CRITICAL: Validate the entire sequence being moved, not just the bottom card
	# The _cards array is ordered [top_card, ..., bottom_card] where bottom_card will be placed first
	# We need to ensure the sequence itself is valid (descending order, alternating colors)
	if _cards.size() > 1:
		for i in range(_cards.size() - 1):
			var upper_card = _cards[i] as SolitairePlayingCard
			var lower_card = _cards[i + 1] as SolitairePlayingCard

			if upper_card == null or lower_card == null:
				return false

			# Check descending order: upper card + 1 must equal lower card
			# Example: if upper=10, lower=J (11), then 10.is_next_number(J) should be true
			if not upper_card.is_next_number(lower_card):
				return false

			# Check alternating colors
			if not upper_card.is_different_color(lower_card):
				return false

	# Get the bottom card of the incoming sequence (first to be placed)
	var card = _cards[-1]
	var target_card = card as SolitairePlayingCard
	if target_card == null:
		return false

	# Empty tableau: only accept Kings
	if is_empty():
		return target_card.number == SolitairePlayingCard.Number._K

	var current_top_card = _held_cards.back() as SolitairePlayingCard

	# Can't place on face-down card
	if not current_top_card.show_front:
		return false

	# Can't place on Ace (lowest card)
	if current_top_card.number == SolitairePlayingCard.Number._A:
		return false

	# Must be different color
	if not current_top_card.is_different_color(target_card):
		return false

	# Target must be one less than current (descending order)
	if target_card.is_next_number(current_top_card):
		return true

	return false


## Custom position calculation with different gaps for face-down and face-up cards.
## Face-down cards use smaller gap (face_down_gap), face-up cards use stack_display_gap.
func _calculate_offset(index: int) -> Vector2:
	if index <= 0 or _held_cards.is_empty():
		return Vector2.ZERO

	# Calculate cumulative offset based on each card's face-up/face-down status
	var cumulative_offset: float = 0.0
	var cards_counted: int = 0

	for i in range(index):
		if cards_counted >= max_stack_display - 1:
			break

		var card = _held_cards[i]
		if card.show_front:
			cumulative_offset += stack_display_gap
		else:
			cumulative_offset += face_down_gap
		cards_counted += 1

	# Apply max_stack_length constraint if set
	if max_stack_length > 0:
		var total_natural_offset = _calculate_total_natural_offset()
		if total_natural_offset > max_stack_length and total_natural_offset > 0:
			# Scale down proportionally
			cumulative_offset = cumulative_offset * max_stack_length / total_natural_offset

	var offset = Vector2()
	match layout:
		PileDirection.UP:
			offset.y -= cumulative_offset
		PileDirection.DOWN:
			offset.y += cumulative_offset
		PileDirection.RIGHT:
			offset.x += cumulative_offset
		PileDirection.LEFT:
			offset.x -= cumulative_offset

	return offset


## Calculate total natural offset without max_stack_length constraint.
## Used to determine if scaling is needed.
func _calculate_total_natural_offset() -> float:
	var total: float = 0.0
	var cards_counted: int = 0

	for i in range(_held_cards.size() - 1):  # -1 because last card doesn't add gap
		if cards_counted >= max_stack_display - 1:
			break

		var card = _held_cards[i]
		if card.show_front:
			total += stack_display_gap
		else:
			total += face_down_gap
		cards_counted += 1

	return total


## Override z-index management to properly handle MOVING and HOLDING cards.
## Cards being moved or held should have high z-index to appear above all other cards.
func _update_target_z_index() -> void:
	for i in range(_held_cards.size()):
		var card = _held_cards[i]
		# Cards in MOVING or HOLDING state need high z-index to appear above other cards
		if card.current_state == DraggableObject.DraggableState.MOVING or \
		   card.current_state == DraggableObject.DraggableState.HOLDING:
			card.stored_z_index = CardFrameworkSettings.VISUAL_PILE_Z_INDEX + i
		else:
			card.stored_z_index = i


## Override to handle face-up/face-down cards individually
func _update_target_positions() -> void:
	var last_index = _held_cards.size() - 1
	if last_index < 0:
		last_index = 0
	var last_offset = _calculate_offset(last_index)

	if enable_drop_zone and align_drop_zone_with_top_card:
		drop_zone.change_sensor_position_with_offset(last_offset)

	for i in range(_held_cards.size()):
		var card = _held_cards[i]
		var offset = _calculate_offset(i)
		# Use global_position instead of position for correct positioning
		# when container uses layout_mode = 1 (anchors/offsets)
		var target_pos = global_position + offset

		# Don't override card's show_front here - let it be controlled elsewhere
		card.move(target_pos, 0)

		# Only face-up cards can be interacted with
		if not card.show_front:
			card.can_be_interacted_with = false
		elif not allow_card_movement:
			card.can_be_interacted_with = false
		else:
			# Face-up cards are interactable (restrict_to_top_card = false for Tableau)
			card.can_be_interacted_with = true

	# Auto-reveal top card if it's face-down (after cards are removed)
	if not is_initializing and solitaire_game:
		reveal_top_card()

## Waste pile for Solitaire - cards drawn from Stock.
## Only the top card can be moved to Tableau or Foundation.
class_name SolitaireWaste
extends Pile


## How many cards to show spread out (for draw-3 mode)
@export var visible_spread: int = 3
## Gap between visible cards in spread
@export var spread_gap: int = 30
## Minimum animation duration for card shifts (in seconds)
@export var shift_animation_duration: float = 0.15


var solitaire_game  # SolitaireGame reference (set at runtime)
var _animating_new_cards: Array = []  # Cards currently flying from Stock


func _ready() -> void:
	super._ready()
	card_face_up = true
	restrict_to_top_card = true


func is_empty() -> bool:
	return _held_cards.is_empty()


func get_string() -> String:
	var card_info := ""
	var card = get_top_card()
	if card != null:
		card_info = card.get_string()
	return "Waste: %d cards, Top: %s" % [_held_cards.size(), card_info]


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


func undo(cards: Array, from_indices: Array = []) -> void:
	super.undo(cards, from_indices)
	solitaire_game.update_game_state(false)


func get_top_card() -> SolitairePlayingCard:
	if is_empty():
		return null
	return _held_cards.back() as SolitairePlayingCard


## Add cards from stock (face-up)
func add_from_stock(cards: Array) -> void:
	for card in cards:
		card.show_front = true
		card.card_container = self
		_held_cards.append(card)

	_update_target_positions()
	solitaire_game.move_count += 1


## Add cards from stock by card names (creates cards internally)
func add_from_stock_by_names(card_names_to_add: Array[String], card_factory, all_cards_array: Array) -> void:
	if cards_node == null:
		push_error("Cards node is null in Waste!")
		return

	# Get Stock position for animation start point
	var stock_position := Vector2.ZERO
	if solitaire_game and solitaire_game.stock:
		stock_position = solitaire_game.stock.global_position

	var new_cards: Array = []

	for card_name in card_names_to_add:
		# Create card without validation by passing a temporary dummy container
		var info = card_factory._load_card_info(card_name)
		if info == null or info.is_empty():
			push_error("Card info not found for: %s" % card_name)
			continue

		var front_image_path = card_factory.card_asset_dir + "/" + info["front_image"]
		var front_image = card_factory._load_image(front_image_path)
		if front_image == null:
			push_error("Card image not found: %s" % front_image_path)
			continue

		# Generate card instance
		var card = card_factory._generate_card(info)
		if card == null:
			push_error("Failed to generate card: %s" % card_name)
			continue

		# Configure card properties BEFORE adding to scene
		card.card_info = info
		card.card_size = card_factory.card_size
		card.card_container = self

		# IMPORTANT: Add to scene tree BEFORE calling set_faces()
		# This ensures @onready vars are initialized when set_faces() is called
		cards_node.add_child(card)
		_held_cards.append(card)
		all_cards_array.append(card)
		new_cards.append(card)

		# Now set textures and visibility (after card is in tree)
		card.card_name = card_name
		card.set_faces(front_image, card_factory.back_image)
		card.show_front = true

		# Set initial position at Stock for fly-in animation
		card.global_position = stock_position

	# Track new cards for animation completion
	_animating_new_cards = new_cards.duplicate()

	# Animate all cards to their positions (new cards fly from Stock, existing cards shift)
	_update_target_positions()
	if solitaire_game:
		solitaire_game.move_count += 1


## Get all cards for recycling back to stock
func get_all_cards_for_recycle() -> Array:
	var cards = _held_cards.duplicate()
	_held_cards.clear()
	_update_target_positions()
	return cards


## Get all card names for recycling back to stock (for new architecture)
## Also removes cards from all_cards_array to prevent stale references
func get_all_card_names_for_recycle(all_cards_array: Array = []) -> Array[String]:
	var result_card_names: Array[String] = []
	for card in _held_cards:
		result_card_names.append(card.card_info["name"])
		# Remove from all_cards array to prevent stale references
		var idx = all_cards_array.find(card)
		if idx != -1:
			all_cards_array.remove_at(idx)

	# Remove all cards from scene
	for card in _held_cards:
		card.queue_free()

	_held_cards.clear()
	_update_target_positions()
	return result_card_names


## Waste doesn't accept dropped cards directly
func _card_can_be_added(_cards: Array) -> bool:
	return false


## Override z-index management to properly handle MOVING and HOLDING cards.
func _update_target_z_index() -> void:
	for i in range(_held_cards.size()):
		var card = _held_cards[i]
		# Cards in MOVING or HOLDING state need high z-index to appear above other cards
		if card.current_state == DraggableObject.DraggableState.MOVING or \
		   card.current_state == DraggableObject.DraggableState.HOLDING:
			card.stored_z_index = CardFrameworkSettings.VISUAL_PILE_Z_INDEX + i
		else:
			card.stored_z_index = i + 1  # +1 for consistent layering with Stock


## Custom positioning to show spread of cards (for draw-3)
func _update_target_positions() -> void:
	# Update z_index first since we call _animate_card_to_position directly (not through move())
	_update_target_z_index()

	var last_index = _held_cards.size() - 1
	if last_index < 0:
		last_index = 0
	var last_offset = _calculate_spread_offset(last_index)

	if enable_drop_zone and align_drop_zone_with_top_card:
		drop_zone.change_sensor_position_with_offset(last_offset)

	for i in range(_held_cards.size()):
		var card = _held_cards[i]
		var offset = _calculate_spread_offset(i)
		# Use global_position for correct animation with move()
		var target_pos = global_position + offset

		card.show_front = true

		# Check if this is a new card flying from Stock
		var is_new_card = _animating_new_cards.has(card)

		# Use custom animation for smooth shifting
		_animate_card_to_position(card, target_pos, is_new_card)

		# Cards flying from Stock can't be interacted with until animation completes
		if is_new_card:
			card.can_be_interacted_with = false
		# Only top card is interactable (for non-animating cards)
		elif not allow_card_movement:
			card.can_be_interacted_with = false
		elif i == _held_cards.size() - 1:
			card.can_be_interacted_with = true
		else:
			card.can_be_interacted_with = false


## Animate card to target position with minimum duration for smooth shifts
func _animate_card_to_position(card: Card, target_pos: Vector2, is_new_card: bool = false) -> void:
	# Always update original_destination immediately so return_to_original works
	# even if the animation is interrupted by rapid clicks
	card.target_destination = target_pos
	card.target_rotation = 0
	card.original_destination = target_pos
	card.original_rotation = 0

	# Skip animation if already at target position
	if card.global_position == target_pos:
		# If this is a new card that arrived instantly, enable interaction
		if is_new_card:
			_enable_top_card_interaction()
		return

	# Calculate distance-based duration
	var distance = card.global_position.distance_to(target_pos)
	var duration = distance / card.moving_speed

	# Use minimum duration for small movements (shift animations)
	duration = max(duration, shift_animation_duration)

	# Stop any existing move tween on this card
	if card.move_tween and card.move_tween.is_valid():
		card.move_tween.kill()

	# Create smooth animation
	card.move_tween = card.create_tween()
	card.move_tween.set_ease(Tween.EASE_OUT)
	card.move_tween.set_trans(Tween.TRANS_QUAD)
	card.move_tween.tween_property(card, "global_position", target_pos, duration)

	# For new cards flying from Stock, enable interaction only after animation completes
	if is_new_card:
		card.move_tween.tween_callback(_enable_top_card_interaction)


## Enable interaction for the top card after animation completes
func _enable_top_card_interaction() -> void:
	# Clear animating cards tracking (animation done)
	_animating_new_cards.clear()

	# Enable interaction for top card only
	if not _held_cards.is_empty() and allow_card_movement:
		var top_card = _held_cards.back()
		top_card.can_be_interacted_with = true


## Calculate offset for spread display (only last few cards visible)
func _calculate_spread_offset(index: int) -> Vector2:
	var total = _held_cards.size()
	var visible_start = max(0, total - visible_spread)
	var offset = Vector2()

	if index >= visible_start:
		var spread_index = index - visible_start
		offset.x = spread_index * spread_gap

	return offset

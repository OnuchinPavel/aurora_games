## Manages action history for Solitaire undo functionality.
## Tracks card movements, stock/waste operations, and card reveals.
class_name SolitaireHistoryManager
extends RefCounted


## Action types for different operations
enum ActionType {
	CARD_MOVE,        ## Regular card move between containers
	STOCK_DRAW,       ## Draw cards from stock to waste
	STOCK_RECYCLE,    ## Recycle waste back to stock
	AUTO_MOVE         ## Automatic move to foundation
}


## Represents a single action that can be undone
class HistoryAction:
	var action_type: ActionType
	var cards: Array = []  ## Cards involved (for CARD_MOVE, AUTO_MOVE)
	var card_names: Array[String] = []  ## Card names (for STOCK_DRAW, STOCK_RECYCLE)
	var from_container: CardContainer  ## Source container
	var to_container: CardContainer  ## Destination container
	var from_indices: Array = []  ## Original indices in source container
	var revealed_card: Card = null  ## Card that was revealed after this move
	var chained_action: HistoryAction = null  ## For auto-moves that follow player moves

	func get_string() -> String:
		var type_str = ActionType.keys()[action_type]
		var cards_str = ""
		if not cards.is_empty():
			for c in cards:
				if c and is_instance_valid(c):
					cards_str += c.card_name + ", "
		elif not card_names.is_empty():
			cards_str = ", ".join(card_names)
		var revealed_str = ""
		if revealed_card and is_instance_valid(revealed_card):
			revealed_str = ", revealed: " + revealed_card.card_name
		var chained_str = ""
		if chained_action:
			chained_str = ", chained: [" + chained_action.get_string() + "]"
		return "%s: %s%s%s" % [type_str, cards_str, revealed_str, chained_str]


## History stack
var history: Array[HistoryAction] = []
## Reference to the game
var solitaire_game: SolitaireGame
## Flag to prevent recording during undo operations
var is_undoing: bool = false


func _init(game: SolitaireGame) -> void:
	solitaire_game = game


## Clears all history
func clear() -> void:
	history.clear()


## Returns true if there are actions to undo
func can_undo() -> bool:
	return not history.is_empty()


## Records a card move action
func record_card_move(cards: Array, from: CardContainer, from_indices: Array) -> void:
	if is_undoing:
		return
	var action = HistoryAction.new()
	action.action_type = ActionType.CARD_MOVE
	action.cards = cards.duplicate()
	action.from_container = from
	action.from_indices = from_indices.duplicate()
	history.append(action)


## Records a stock draw action (stock -> waste)
func record_stock_draw(card_names: Array[String]) -> void:
	if is_undoing:
		return
	var action = HistoryAction.new()
	action.action_type = ActionType.STOCK_DRAW
	action.card_names = card_names.duplicate()
	history.append(action)


## Records a stock recycle action (waste -> stock)
func record_stock_recycle(card_names: Array[String]) -> void:
	if is_undoing:
		return
	var action = HistoryAction.new()
	action.action_type = ActionType.STOCK_RECYCLE
	action.card_names = card_names.duplicate()
	history.append(action)


## Records an auto-move action (card automatically moved to foundation)
func record_auto_move(card: Card, from: CardContainer, from_index: int) -> void:
	if is_undoing:
		return
	var action = HistoryAction.new()
	action.action_type = ActionType.AUTO_MOVE
	action.cards = [card]
	action.from_container = from
	action.from_indices = [from_index]

	# Chain auto-moves to the previous action if it exists and was recent
	if not history.is_empty():
		var last_action = history.back()
		# Chain to the last action (either regular move or another auto-move)
		if last_action.chained_action == null:
			last_action.chained_action = action
		else:
			# Find the end of the chain
			var current = last_action
			while current.chained_action != null:
				current = current.chained_action
			current.chained_action = action
	else:
		# No previous action, add as standalone
		history.append(action)


## Records that a card was revealed after a move
func record_card_revealed(card: Card) -> void:
	if is_undoing:
		return
	if not history.is_empty():
		var last_action = history.back()
		# Find the deepest chained action
		while last_action.chained_action != null:
			last_action = last_action.chained_action
		last_action.revealed_card = card


## Undoes the last action and returns true if successful
func undo() -> bool:
	if history.is_empty():
		return false

	is_undoing = true
	var action = history.pop_back()
	_undo_action(action)
	is_undoing = false

	# Update score display
	solitaire_game._update_score()
	return true


## Internal: Undoes a single action (and its chain)
func _undo_action(action: HistoryAction) -> void:
	# First undo any chained actions (in reverse order)
	if action.chained_action != null:
		_undo_action(action.chained_action)

	# Restore revealed card to face-down state and subtract score
	if action.revealed_card != null and is_instance_valid(action.revealed_card):
		action.revealed_card.show_front = false
		action.revealed_card.can_be_interacted_with = false
		# Subtract the 5 points that were awarded for revealing
		solitaire_game.score -= 5

	match action.action_type:
		ActionType.CARD_MOVE:
			_undo_card_move(action)
			# Decrement move count for regular moves
			solitaire_game.move_count -= 1
		ActionType.STOCK_DRAW:
			_undo_stock_draw(action)
		ActionType.STOCK_RECYCLE:
			_undo_stock_recycle(action)
		ActionType.AUTO_MOVE:
			_undo_card_move(action)
			# Auto-moves don't count as player moves, so don't decrement


## Undoes a card move action
func _undo_card_move(action: HistoryAction) -> void:
	if action.from_container == null or not is_instance_valid(action.from_container):
		push_error("Cannot undo: source container is invalid")
		return

	var valid_cards: Array = []
	for card in action.cards:
		if card != null and is_instance_valid(card):
			valid_cards.append(card)

	if valid_cards.is_empty():
		push_error("Cannot undo: no valid cards")
		return

	# Move cards back to original container without recording history
	action.from_container.undo(valid_cards, action.from_indices)


## Undoes a stock draw action (move cards from waste back to stock)
func _undo_stock_draw(action: HistoryAction) -> void:
	if action.card_names.is_empty():
		return

	var waste = solitaire_game.waste
	var stock = solitaire_game.stock

	# Remove the drawn cards from waste and destroy them
	var cards_to_remove: Array = []
	for card_name in action.card_names:
		for card in waste._held_cards:
			if card.card_name == card_name:
				cards_to_remove.append(card)
				break

	for card in cards_to_remove:
		var idx = solitaire_game.all_cards.find(card)
		if idx != -1:
			solitaire_game.all_cards.remove_at(idx)
		waste._held_cards.erase(card)
		card.queue_free()

	waste.update_card_ui()

	# Put card names back in stock (in reverse order since they were popped)
	for i in range(action.card_names.size() - 1, -1, -1):
		stock.card_names.append(action.card_names[i])

	stock._update_sensor_visibility()

	# Decrement move count (was incremented when drawing)
	solitaire_game.move_count -= 1

	# Update game state without auto-moves
	solitaire_game.update_game_state(false)


## Undoes a stock recycle action (move cards from stock back to waste)
func _undo_stock_recycle(action: HistoryAction) -> void:
	var waste = solitaire_game.waste
	var stock = solitaire_game.stock
	var card_factory = solitaire_game.card_factory

	# Remove card names from stock that were recycled
	for card_name in action.card_names:
		var idx = stock.card_names.find(card_name)
		if idx != -1:
			stock.card_names.remove_at(idx)

	stock._update_sensor_visibility()

	# Recreate cards in waste (in order they were before recycle)
	# card_names are in the order they were in waste (top to bottom)
	var waste_card_names: Array[String] = []
	for name in action.card_names:
		waste_card_names.append(name)

	waste.add_from_stock_by_names(waste_card_names, card_factory, solitaire_game.all_cards)

	# Don't count this as a move (add_from_stock_by_names increments move_count)
	solitaire_game.move_count -= 1

	# Update game state without auto-moves
	solitaire_game.update_game_state(false)


## Gets the count of actions in history
func get_history_count() -> int:
	return history.size()

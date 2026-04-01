## Main game orchestrator for Solitaire (Klondike).
## Manages game state, card movement, win/lose conditions, and UI.
class_name SolitaireGame
extends Node

const BASE_SCREEN = Vector2(1144, 1920)

enum GameState {WIN = 1, LOSE = 2, PLAYING = 3}


const SUITS = ["Heart", "Spade", "Diamond", "Club"]
const AUTO_MOVE_TIMER_WAIT = 0.2
const GAME_GENERATING_TIMER_WAIT = 0.05


var foundations: Array = []
var tableaus: Array = []
var stock: SolitaireStock
var waste: SolitaireWaste
var all_cards: Array = []
var card_factory: SolitaireCardFactory

var game_seed: int = 0
var is_creating_new_game: bool = false
var auto_move_timer: Timer
var auto_move_target: Dictionary = {}
var auto_moving_map: Dictionary = {}
var game_generating_timer: Timer

var elapsed_time: int = 0
var game_timer: Timer
var move_count: int = 0
var undo_count: int = 0
var score: int = 0
var game_state: GameState = GameState.PLAYING
var is_game_running: bool = false

## Draw count: 1 = easy mode, 3 = classic mode
var draw_count: int = 1

## History manager for undo functionality
var history_manager: SolitaireHistoryManager

@onready var card_manager = $CardManager
@onready var game_generator: SolitaireGameGenerator = $GameGenerator
@onready var time_display = $Displays/Time
@onready var score_display = $Displays/Score
@onready var moves_display: Label = $Displays/Moves
@onready var restart_game_dialog = $RestartGameDialog
@onready var new_game_dialog = $NewGameDialog
@onready var no_moves_dialog = $NoMovesDialog
@onready var result_dialog = $ResultDialog
#@onready var information = $Information
@onready var camera: Camera2D = $Camera2D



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
		#resume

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
	#camera.position.x = BASE_SCREEN.x / 2
	#camera.position.y = BASE_SCREEN.y / 2
	#
	# Применяем зум к камере
	camera.zoom = Vector2(zoom_factor, zoom_factor)

	# Initialize history manager
	history_manager = SolitaireHistoryManager.new(self)

	_set_containers()
	_set_ui_buttons()
	_set_auto_mover()
	_set_game_generating_timer()
	_set_game_timer()

	# Reset displays to default values before loading/generating game
	_reset_displays()

	# Try to load from save, otherwise start new game
	if SolitaireSaveManager.has_save():
		_try_load_or_new_game()
	else:
		new_game()


func _try_load_or_new_game() -> void:
	var loaded = await load_game()
	if not loaded:
		new_game()

## Allow multiple cards to be held from a tableau (valid sequence)
func hold_multiple_cards(card: Card, tableau: SolitaireTableau) -> void:
	var current_card: Card = null
	var holding_card_list: Array = []

	for i in range(tableau._held_cards.size() - 1, -1, -1):
		var target_card = tableau._held_cards[i]

		# Skip face-down cards
		if not target_card.show_front:
			holding_card_list.clear()
			return

		if current_card == null:
			current_card = target_card
			holding_card_list.append(current_card)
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
			target_card.change_state(DraggableObject.DraggableState.HOLDING)


## Update game state after any move
## @param use_auto_move: Whether to trigger auto-moves to foundations
## @param check_win: Whether to check for win condition (false when card animation is in progress)
func update_game_state(use_auto_move: bool = true, check_win: bool = true) -> void:
	# Update tableau card interactivity and reveal face-down cards
	for tableau in tableaus:
		if tableau.is_initializing:
			continue
		# IMPORTANT: reveal_top_card must be called BEFORE _update_tableau_interactivity
		# so that the newly revealed card can be marked as interactable
		tableau.reveal_top_card()
		_update_tableau_interactivity(tableau)
		if use_auto_move:
			_check_auto_move(tableau)

	# Check waste for auto-move
	if use_auto_move and not waste.is_empty():
		_check_auto_move(waste)

	_update_score()

	# Only check game state if requested (skip during card animations)
	if check_win:
		game_state = _get_game_state()

		match game_state:
			GameState.WIN:
				_show_win_popup()
				_end_game()
			GameState.LOSE:
				_show_no_moves_popup()
			GameState.PLAYING:
				pass

	#_update_information()


## Called when a card is revealed (flipped face-up)
func on_card_revealed(card: SolitairePlayingCard) -> void:
	# Award points for revealing a card
	score += 5
	_update_score()

	# Record the reveal in history so it can be undone
	if history_manager:
		history_manager.record_card_revealed(card)


## Try to auto-move a card when clicked. Returns true if move was successful.
## Priority: 1) Foundation 2) Tableau (prefer ones with hidden cards) 3) Empty tableau for Kings
func try_click_auto_move(card: SolitairePlayingCard) -> bool:
	if not is_game_running:
		return false

	var source_container = card.card_container
	if source_container == null:
		return false

	# CRITICAL: Foundation cards cannot be moved out - only Undo can retrieve them
	if source_container in foundations:
		return false

	# Get all cards that would move with this card (for tableau sequences)
	var cards_to_move: Array = _get_cards_to_move(card)
	if cards_to_move.is_empty():
		return false

	# 1) Try Foundation first (only for single cards from top)
	if cards_to_move.size() == 1:
		var foundation = _get_foundation(card.suit)
		if foundation and foundation._card_can_be_added(cards_to_move):
			foundation.move_cards(cards_to_move)
			return true

	# 2) Try Tableaus (prefer ones with more hidden cards, or that continue a sequence)
	var best_tableau = _find_best_tableau_for_cards(cards_to_move, source_container)
	if best_tableau != null:
		best_tableau.move_cards(cards_to_move)
		return true

	# 3) For Kings (bottom card of sequence), try empty tableau
	var bottom_card = cards_to_move.back() as SolitairePlayingCard
	if bottom_card and bottom_card.number == SolitairePlayingCard.Number._K:
		# Don't move King from bottom of source tableau to empty tableau (pointless)
		if source_container in tableaus:
			var source_tableau = source_container as SolitaireTableau
			if source_tableau._held_cards.find(bottom_card) == 0:
				# King is already at the bottom, skip
				return false
		for tableau in tableaus:
			if tableau == source_container:
				continue
			if tableau.is_empty():
				tableau.move_cards(cards_to_move)
				return true

	return false


## Get all cards that would move with the clicked card (for tableau sequences)
## Returns array in order: [top_card, ..., bottom_card] where bottom_card is the clicked card
func _get_cards_to_move(card: SolitairePlayingCard) -> Array:
	var container = card.card_container
	if container == null:
		return []

	# For waste - only top card
	if container == waste:
		if waste.get_top_card() == card:
			return [card]
		return []

	# For tableau - get the clicked card and all cards on top of it
	# Array order: [top_card, ..., clicked_card] - top first, bottom (clicked) last
	if container in tableaus:
		var card_index = container._held_cards.find(card)
		if card_index == -1:
			return []

		var cards: Array = []
		# Iterate from top of pile down to clicked card (reverse order)
		for i in range(container._held_cards.size() - 1, card_index - 1, -1):
			var c = container._held_cards[i]
			if c.show_front:
				cards.append(c)
			else:
				# Face-down card encountered - shouldn't happen for valid sequences
				return []
		return cards

	# For foundation - cards CANNOT be moved out (only undo can remove them)
	if container in foundations:
		return []  # Foundation cards are locked - only Undo can retrieve them

	return []


## Find the best tableau to move cards to
## Prefers: 1) Tableaus that continue a valid sequence 2) Tableaus with hidden cards
func _find_best_tableau_for_cards(cards: Array, source_container) -> SolitaireTableau:
	if cards.is_empty():
		return null

	var best_tableau: SolitaireTableau = null
	var best_score: int = -1

	for tableau in tableaus:
		if tableau == source_container:
			continue

		if not tableau._card_can_be_added(cards):
			continue

		# Calculate score for this tableau
		var score_value: int = 0

		# Prefer tableaus with hidden cards underneath (we're helping reveal them)
		score_value += tableau.get_face_down_count() * 10

		# Prefer tableaus that have cards (continuing a sequence is better than starting fresh)
		if not tableau.is_empty():
			score_value += 5

		if score_value > best_score:
			best_score = score_value
			best_tableau = tableau

	return best_tableau


## Handle stock click - draw cards or recycle
func on_stock_clicked() -> void:
	if not is_game_running:
		return

	if stock.is_empty():
		# Recycle waste back to stock
		if not waste.is_empty():
			var card_names = waste.get_all_card_names_for_recycle(all_cards)
			# Record recycle action BEFORE modifying state
			history_manager.record_stock_recycle(card_names)
			stock.recycle_from_waste(card_names)
			_update_score()
	else:
		# Draw card names from stock
		var card_names = stock.draw_card_names()
		if not card_names.is_empty():
			# Record draw action
			history_manager.record_stock_draw(card_names)
			# Waste will create cards internally from names
			waste.add_from_stock_by_names(card_names, card_factory, all_cards)
			# Update moves display after drawing
			_update_moves_display()

	#_update_information()


## Start a new game with a new seed
func new_game() -> void:
	game_seed = Time.get_unix_time_from_system()
	await _start_game_with_seed(game_seed)


## Restart the current game with the same seed
func restart_game() -> void:
	if game_seed == 0:
		# No game has been started yet, start a new one
		await new_game()
		return
	await _start_game_with_seed(game_seed)


## Internal function to start/restart game with a specific seed
func _start_game_with_seed(seed_value: int) -> void:
	if is_game_running:
		game_state = GameState.LOSE
		_end_game()
	if is_creating_new_game:
		return

	is_creating_new_game = true

	# Delete old save when starting new game
	SolitaireSaveManager.delete_save()

	if game_timer != null:
		game_timer.stop()

	game_seed = seed_value
	_set_elapsed_time(0)
	_reset_cards_in_game()
	await _generate_cards()
	_start_game()
	is_creating_new_game = false
	is_game_running = true


func _get_game_state() -> GameState:
	if _check_win_condition():
		return GameState.WIN

	# In Solitaire, you can rarely truly lose - game continues until win or give up
	# But we can check if no moves are possible
	if _check_lose_condition():
		return GameState.LOSE

	return GameState.PLAYING


## Update which cards in a tableau can be interacted with
func _update_tableau_interactivity(tableau: SolitaireTableau) -> void:
	var current_card: Card = null
	var count: int = 0

	for card in tableau._held_cards:
		card.can_be_interacted_with = false

	for i in range(tableau._held_cards.size() - 1, -1, -1):
		var target_card = tableau._held_cards[i]

		# Face-down cards cannot be interacted with
		if not target_card.show_front:
			return

		if current_card == null:
			current_card = target_card
			target_card.can_be_interacted_with = true
			count += 1
		elif current_card.is_next_number(target_card) and current_card.is_different_color(target_card):
			current_card = target_card
			target_card.can_be_interacted_with = true
			count += 1
		else:
			return

		if current_card.number == SolitairePlayingCard.Number._K:
			return


## Get foundation for a specific suit
func _get_foundation(suit: SolitairePlayingCard.Suit) -> SolitaireFoundation:
	match suit:
		SolitairePlayingCard.Suit.SPADE:
			return foundations[1]
		SolitairePlayingCard.Suit.HEART:
			return foundations[0]
		SolitairePlayingCard.Suit.DIAMOND:
			return foundations[2]
		SolitairePlayingCard.Suit.CLUB:
			return foundations[3]
		_:
			return null


func _get_minimum_number(a: SolitaireFoundation, b: SolitaireFoundation) -> int:
	var a_top_card = a.get_top_card()
	var b_top_card = b.get_top_card()
	var a_top_number = 0
	var b_top_number = 0
	if a_top_card != null:
		a_top_number = a_top_card.number
	if b_top_card != null:
		b_top_number = b_top_card.number
	return min(a_top_number, b_top_number)


func _get_minimum_number_in_foundation(card_color: SolitairePlayingCard.CardColor) -> int:
	if card_color == SolitairePlayingCard.CardColor.BLACK:
		return _get_minimum_number(
			_get_foundation(SolitairePlayingCard.Suit.SPADE),
			_get_foundation(SolitairePlayingCard.Suit.CLUB)
		)
	elif card_color == SolitairePlayingCard.CardColor.RED:
		return _get_minimum_number(
			_get_foundation(SolitairePlayingCard.Suit.HEART),
			_get_foundation(SolitairePlayingCard.Suit.DIAMOND)
		)
	else:
		return -1


## Check if a card should be auto-moved to foundation
func _check_auto_move(container) -> void:
	# CRITICAL: Never auto-move FROM foundations (only TO foundations)
	if container in foundations:
		return

	if container._held_cards.is_empty():
		return

	var top_card = container._held_cards.back()

	# Safety check: ensure top_card is a valid Card object
	if top_card == null or not is_instance_valid(top_card):
		return
	if not top_card is SolitairePlayingCard:
		return

	# Skip face-down cards
	if not top_card.show_front:
		return

	var suit = top_card.suit
	var card_color = top_card.card_color
	var opposite_color: SolitairePlayingCard.CardColor = SolitairePlayingCard.CardColor.NONE

	if card_color == SolitairePlayingCard.CardColor.BLACK:
		opposite_color = SolitairePlayingCard.CardColor.RED
	elif card_color == SolitairePlayingCard.CardColor.RED:
		opposite_color = SolitairePlayingCard.CardColor.BLACK

	var foundation = _get_foundation(suit)
	var top_card_of_foundation = foundation.get_top_card()

	var result: bool = false
	if top_card_of_foundation == null:
		if top_card.number == 1:  # Ace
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
		auto_move_timer.start(AUTO_MOVE_TIMER_WAIT)


func _set_containers() -> void:
	# Get stock and waste
	if card_manager.has_node("Stock"):
		stock = card_manager.get_node("Stock")
		stock.solitaire_game = self
		stock.draw_count = draw_count
	else:
		push_error("Stock node not found in CardManager. Please add it to the scene.")

	if card_manager.has_node("Waste"):
		waste = card_manager.get_node("Waste")
		waste.solitaire_game = self
	else:
		push_error("Waste node not found in CardManager. Please add it to the scene.")

	# Get foundations
	for suit in SUITS:
		var node_name = "Foundation_%s" % suit
		if card_manager.has_node(node_name):
			var foundation = card_manager.get_node(node_name)
			foundations.append(foundation)
			foundation.solitaire_game = self
		else:
			push_error("Foundation node '%s' not found in CardManager. Please add it to the scene." % node_name)

	# Get tableaus (7 columns)
	for i in range(1, 8):
		var node_name = "Tableau_%d" % i
		if card_manager.has_node(node_name):
			var tableau = card_manager.get_node(node_name)
			tableaus.append(tableau)
			tableau.solitaire_game = self
		else:
			push_error("Tableau node '%s' not found in CardManager. Please add it to the scene." % node_name)


func _set_auto_mover() -> void:
	auto_move_timer = Timer.new()
	auto_move_timer.wait_time = AUTO_MOVE_TIMER_WAIT
	auto_move_timer.one_shot = true
	auto_move_timer.timeout.connect(_on_auto_move_timeout)
	add_child(auto_move_timer)


func _set_game_generating_timer() -> void:
	game_generating_timer = Timer.new()
	game_generating_timer.wait_time = GAME_GENERATING_TIMER_WAIT
	game_generating_timer.one_shot = true
	add_child(game_generating_timer)


func _set_elapsed_time(time: int) -> void:
	elapsed_time = time
	time_display.text = _format_time(elapsed_time)


## Format time as MM:SS
func _format_time(seconds: int) -> String:
	var minutes = seconds / 60
	var secs = seconds % 60
	return "%02d:%02d" % [minutes, secs]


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
	#_update_information()


func _start_game() -> void:
	move_count = 0
	undo_count = 0
	score = 0
	_set_elapsed_time(0)
	_update_score()  # Update score display (resets to 0)
	game_timer.start()
	#_update_information()


func _end_game() -> void:
	game_timer.stop()
	# Save game statistics
	SolitaireStatsManager.save_game_result(self)
	# Delete save when game ends (no need to restore finished games)
	SolitaireSaveManager.delete_save()
	print("Game ended - Move: %d, Undo: %d, Score: %d, Time: %d" % [move_count, undo_count, score, elapsed_time])
	is_game_running = false


func _update_score() -> void:
	# Base score from cards in foundations (10 points per card)
	var foundation_score = 0
	for foundation in foundations:
		foundation_score += foundation._held_cards.size() * 10

	# Total score = foundation points + accumulated bonuses
	# 'score' variable holds bonuses like +5 for revealed cards
	# We don't modify 'score' here - just calculate display value
	var total_score = max(0, foundation_score + score)
	score_display.text = str(total_score)

	# Update moves display
	_update_moves_display()


func _update_moves_display() -> void:
	if moves_display:
		moves_display.text = str(move_count)


## Reset all displays to initial values (before game loads/generates)
func _reset_displays() -> void:
	if time_display:
		time_display.text = "00:00"
	if score_display:
		score_display.text = "0"
	if moves_display:
		moves_display.text = "0"


func _on_button_restart_game_pressed() -> void:
	if is_game_running:
		restart_game_dialog.popup_centered()
	else:
		new_game()


func _on_button_undo_pressed() -> void:
	if is_game_running and history_manager.can_undo():
		history_manager.undo()
		undo_count += 1
		# Undo action counts as a move (penalty for using undo)
		move_count += 1
		_update_moves_display()


func _on_button_new_game_pressed() -> void:
	if is_game_running:
		new_game_dialog.popup_centered()
	else:
		_new_game()


func _set_ui_buttons() -> void:
	# Connect dialog signals
	no_moves_dialog.confirmed.connect(_on_no_moves_restart)
	restart_game_dialog.confirmed.connect(_on_restart_confirmed)
	result_dialog.confirmed.connect(_on_result_dialog_confirmed)

	var button_restart = $RestartButton
	button_restart.connect("pressed", _on_button_restart_game_pressed)
	var button_undo = $UndoButton
	button_undo.connect("pressed", _on_button_undo_pressed)
	var button_menu = $NewGameButton
	button_menu.connect("pressed", _on_button_new_game_pressed)
	new_game_dialog.connect("confirmed", _new_game)


func _on_no_moves_restart() -> void:
	_end_game()
	new_game()


func _on_restart_confirmed() -> void:
	restart_game()


func _on_result_dialog_confirmed() -> void:
	new_game()


func _on_auto_move_timeout() -> void:
	# Safety check: ensure auto_move_target is valid
	if auto_move_target.is_empty():
		return
	if not auto_move_target.has("card") or not auto_move_target.has("foundation"):
		return

	var target_card = auto_move_target["card"]
	var target_foundation = auto_move_target["foundation"]

	# Safety check: ensure card is still valid and in the game
	if target_card == null or not is_instance_valid(target_card):
		auto_moving_map.clear()
		_set_all_card_control(false)
		return

	target_foundation.auto_move_cards([target_card])
	auto_moving_map.erase(target_card)

	if auto_moving_map.size() == 0:
		_set_all_card_control(false)

	#_update_information()


func _reset_cards_in_game() -> void:
	# Stop auto-move timer to prevent stale card access
	if auto_move_timer != null:
		auto_move_timer.stop()
	auto_move_target.clear()
	auto_moving_map.clear()

	for foundation in foundations:
		foundation.clear_cards()
	for tableau in tableaus:
		tableau.clear_cards()

	if stock:
		# Stock now only stores card names, clear them
		stock.card_names.clear()
		stock._update_sensor_visibility()
	if waste:
		waste.clear_cards()

	all_cards.clear()
	card_manager.reset_history()

	# Clear our solitaire-specific history
	if history_manager:
		history_manager.clear()

	if card_factory == null:
		if card_manager.has_node("SolitaireCardFactory"):
			card_factory = $CardManager/SolitaireCardFactory
			print("Card factory found: ", card_factory)
		else:
			push_error("SolitaireCardFactory not found in CardManager!")
			return


func _generate_cards() -> void:
	# Wait for layout system to calculate Control positions
	# This is necessary because Tableau uses layout_mode = 1 (anchors/offsets)
	# and global_position may return (0, 0) before the first frame
	await get_tree().process_frame

	if card_factory == null:
		push_error("Card factory is null! Cannot generate cards.")
		return

	if tableaus.is_empty():
		push_error("No tableaus found! Cannot deal cards.")
		return

	if stock == null:
		push_error("Stock is null! Cannot deal cards.")
		return

	var deck = game_generator.deal(game_seed)
	var card_names = game_generator.generate_cards(deck)
	var distribution = game_generator.distribute_for_solitaire(card_names)

	# Mark tableaus as initializing
	for tableau in tableaus:
		tableau.is_initializing = true

	# Deal to tableaus
	for tableau_index in range(7):
		var tableau = tableaus[tableau_index]
		var cards_for_tableau = distribution["tableaus"][tableau_index]

		for card_index in range(cards_for_tableau.size()):
			var card_name = cards_for_tableau[card_index]
			var card = card_factory.create_card(card_name, tableau)

			if card == null:
				push_error("Failed to create card: %s" % card_name)
				continue

			all_cards.append(card)

			# Only the last card in each tableau is face-up
			if card_index == cards_for_tableau.size() - 1:
				card.show_front = true
			else:
				card.show_front = false

			game_generating_timer.start(GAME_GENERATING_TIMER_WAIT)
			await game_generating_timer.timeout

	# End tableau initialization
	for tableau in tableaus:
		tableau.is_initializing = false
		_update_tableau_interactivity(tableau)

	# Set card names in stock (no actual cards created yet)
	stock.set_card_names(distribution["stock"])

	print("Game initialized: %d cards dealt to tableaus, %d cards in stock" % [28, distribution["stock"].size()])


## Called when user confirms starting a new game from dialog
func _new_game() -> void:
	new_game()


func _set_all_card_control(disable: bool) -> void:
	for card in all_cards:
		card.is_stop_control = disable


func _check_win_condition() -> bool:
	for foundation in foundations:
		if foundation._held_cards.size() != 13:
			return false
	return true


## Called when a card finishes moving to a foundation - checks for win condition
func check_win_after_card_animation() -> void:
	if not is_game_running:
		return

	game_state = _get_game_state()

	match game_state:
		GameState.WIN:
			_show_win_popup()
			_end_game()
		GameState.LOSE:
			_show_no_moves_popup()
		GameState.PLAYING:
			pass


func _check_card_can_be_anywhere(card: Card) -> bool:
	for tableau in tableaus:
		if tableau._card_can_be_added([card]):
			return true
	for foundation in foundations:
		if foundation._card_can_be_added([card]):
			return true
	return false


func _check_lose_condition() -> bool:
	# Check if stock has cards or can be recycled
	if stock and waste:
		if not stock.is_empty() or not waste.is_empty():
			return false

	# Check all face-up cards in tableaus (not just top cards)
	# In Solitaire, you can move sequences of face-up cards
	for tableau in tableaus:
		if tableau._held_cards.is_empty():
			# Empty tableau can accept Kings - check if any King is available
			if _has_movable_king():
				return false
			continue

		# Check all face-up cards in this tableau
		for card in tableau._held_cards:
			if not card.show_front:
				continue
			# Check if this card can go to a foundation
			for foundation in foundations:
				if foundation._card_can_be_added([card]):
					return false
			# Check if this card can go to another tableau
			for other_tableau in tableaus:
				if other_tableau == tableau:
					continue
				if other_tableau._card_can_be_added([card]):
					return false

	return true


## Check if there's a movable King (not at the bottom of a non-empty tableau)
func _has_movable_king() -> bool:
	for tableau in tableaus:
		for i in range(tableau._held_cards.size()):
			var card = tableau._held_cards[i]
			if card.show_front and card.number == SolitairePlayingCard.Number._K:
				# King is movable if it's not at index 0 (bottom of the pile)
				# because moving a King from bottom to empty tableau is pointless
				if i > 0:
					return true
	return false


#func _update_information() -> void:
	#var text = "seed: %d, move: %d, undo: %d, time: %d, score: %d" % [
		#game_seed, move_count, undo_count, elapsed_time, score
	#]
#
	#match game_state:
		#GameState.WIN:
			#text += ", state: WIN"
		#GameState.LOSE:
			#text += ", state: LOSE"
		#GameState.PLAYING:
			#text += ", state: playing"
#
	#information.text = text


func _show_win_popup() -> void:
	var body_text = result_dialog.get_node("BodyText") as RichTextLabel

	result_dialog.title = "Победа!"

	body_text.bbcode_enabled = true
	body_text.clear()

	# Calculate total score same as _update_score() displays
	var foundation_score = 0
	for foundation in foundations:
		foundation_score += foundation._held_cards.size() * 10
	var total_score = max(0, foundation_score + score)

	var text_body = ""
	text_body += "Сид:\t%d\n" % game_seed
	text_body += "Время:\t%s\n" % _format_time(elapsed_time)
	text_body += "Счет:\t%d\n" % total_score
	text_body += "Ходов:\t%d\n" % move_count
	text_body += "Отменено:\t%d\n" % undo_count

	body_text.text = text_body
	result_dialog.popup_centered()


func _show_no_moves_popup() -> void:
	no_moves_dialog.popup_centered()


## Save current game state to file
func save_game() -> bool:
	if game_state != GameState.PLAYING:
		print("Cannot save: game is not in PLAYING state")
		return false

	return SolitaireSaveManager.save_game_state(self)


## Load game state from save file
func load_game() -> bool:
	var save_data = SolitaireSaveManager.load_game_state()
	if save_data.is_empty():
		return false

	# Only load if game was in PLAYING state
	if save_data["game_state"] != GameState.PLAYING:
		print("Save file contains finished game, starting new game")
		SolitaireSaveManager.delete_save()
		return false

	is_creating_new_game = true

	if game_timer != null:
		game_timer.stop()

	_reset_cards_in_game()

	# Restore game metrics
	game_seed = save_data["game_seed"]
	draw_count = save_data["draw_count"]
	move_count = save_data["move_count"]
	undo_count = save_data["undo_count"]
	score = save_data["score"]
	game_state = save_data["game_state"]

	# Update stock draw count
	if stock:
		stock.draw_count = draw_count

	await _restore_cards_from_save(save_data)

	# Restore elapsed time and start timer
	_set_elapsed_time(save_data["elapsed_time"])
	_update_score()
	_update_moves_display()
	game_timer.start()

	is_creating_new_game = false
	is_game_running = true

	# Update game state without auto-move on load
	update_game_state(false)

	print("Game restored: seed=%d, time=%d, moves=%d, score=%d" % [
		game_seed, elapsed_time, move_count, score
	])
	return true


## Restore all cards from save data
func _restore_cards_from_save(save_data: Dictionary) -> void:
	# Wait for layout system to calculate Control positions
	await get_tree().process_frame

	if card_factory == null:
		if card_manager.has_node("SolitaireCardFactory"):
			card_factory = $CardManager/SolitaireCardFactory
		else:
			push_error("SolitaireCardFactory not found!")
			return

	# Mark tableaus as initializing to bypass rule checks
	for tableau in tableaus:
		tableau.is_initializing = true

	# Restore foundations
	for foundation_data in save_data["foundations"]:
		var suit = SolitaireSaveManager.string_to_suit(foundation_data["suit"])
		var foundation = _get_foundation(suit)
		if foundation == null:
			push_error("Foundation not found for suit: %s" % foundation_data["suit"])
			continue

		for card_name in foundation_data["cards"]:
			var card = card_factory.create_card(card_name, foundation)
			if card:
				all_cards.append(card)
				card.show_front = true

			game_generating_timer.start(GAME_GENERATING_TIMER_WAIT)
			await game_generating_timer.timeout

	# Restore tableaus
	for tableau_data in save_data["tableaus"]:
		var tableau_index = tableau_data["index"]
		if tableau_index < 0 or tableau_index >= tableaus.size():
			push_error("Invalid tableau index: %d" % tableau_index)
			continue

		var tableau = tableaus[tableau_index]

		for card_data in tableau_data["cards"]:
			var card_name = card_data["name"]
			var face_up = card_data["face_up"]

			var card = card_factory.create_card(card_name, tableau)
			if card:
				all_cards.append(card)
				card.show_front = face_up

			game_generating_timer.start(GAME_GENERATING_TIMER_WAIT)
			await game_generating_timer.timeout

	# End tableau initialization
	for tableau in tableaus:
		tableau.is_initializing = false
		_update_tableau_interactivity(tableau)

	# Restore waste
	var waste_card_names: Array[String] = []
	for card_name in save_data["waste"]:
		waste_card_names.append(card_name)

	if not waste_card_names.is_empty():
		waste.add_from_stock_by_names(waste_card_names, card_factory, all_cards)

	# Restore stock (just card names)
	stock.set_card_names(save_data["stock"])

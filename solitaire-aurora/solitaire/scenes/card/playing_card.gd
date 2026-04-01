## PlayingCard for Solitaire - extends base Card with suit, number, and color properties.
## Identical to FreeCell version.
class_name SolitairePlayingCard
extends Card


enum Suit {SPADE = 1, HEART = 2, DIAMOND = 3, CLUB = 4, NONE = 0}
enum Number {_2 = 2, _3 = 3, _4 = 4, _5 = 5, _6 = 6, _7 = 7, _8 = 8, _9 = 9, _10 = 10, _J = 11, _Q = 12, _K = 13, _A = 1, _OTHER = 0}
enum CardColor {BLACK = 1, RED = 2, NONE = 0}


var suit: Suit :
	get():
		return _get_suit_from_string(card_info["suit"])

var number: Number :
	get():
		return _get_number_from_string(card_info["value"])

var card_color: CardColor :
	get():
		match suit:
			Suit.SPADE:
				return CardColor.BLACK
			Suit.HEART:
				return CardColor.RED
			Suit.DIAMOND:
				return CardColor.RED
			Suit.CLUB:
				return CardColor.BLACK
			_:
				return CardColor.NONE

var is_stop_control := false

## For click detection (to distinguish from drag)
var _click_start_time: int = 0
var _click_start_position: Vector2 = Vector2.ZERO
const CLICK_TIME_THRESHOLD: int = 300  ## Max time in ms for a click
const CLICK_DISTANCE_THRESHOLD: float = 10.0  ## Max distance in pixels for a click


static func get_suit_as_string(_suit: Suit) -> String:
	var suit_str: String
	match _suit:
		Suit.SPADE:
			suit_str = "spade"
		Suit.HEART:
			suit_str = "heart"
		Suit.DIAMOND:
			suit_str = "diamond"
		Suit.CLUB:
			suit_str = "club"
		_:
			suit_str = "none"
	return suit_str


static func get_number_as_string(_number: Number) -> String:
	var number_str: String
	match _number:
		SolitairePlayingCard.Number._A:
			number_str = "A"
		SolitairePlayingCard.Number._2:
			number_str = "2"
		SolitairePlayingCard.Number._3:
			number_str = "3"
		SolitairePlayingCard.Number._4:
			number_str = "4"
		SolitairePlayingCard.Number._5:
			number_str = "5"
		SolitairePlayingCard.Number._6:
			number_str = "6"
		SolitairePlayingCard.Number._7:
			number_str = "7"
		SolitairePlayingCard.Number._8:
			number_str = "8"
		SolitairePlayingCard.Number._9:
			number_str = "9"
		SolitairePlayingCard.Number._10:
			number_str = "10"
		SolitairePlayingCard.Number._J:
			number_str = "J"
		SolitairePlayingCard.Number._Q:
			number_str = "Q"
		SolitairePlayingCard.Number._K:
			number_str = "K"
		SolitairePlayingCard.Number._OTHER:
			number_str = "other"
	return number_str


static func get_card_name(_suit: Suit, _number: Number) -> String:
	var suit_str = get_suit_as_string(_suit)
	var number_str = get_number_as_string(_number)
	return suit_str + "_" + number_str


func _init() -> void:
	hover_scale = 1.0
	hover_rotation = 0.0


## Check if this card's number is immediately followed by target_card's number (A->2->3...->K)
func is_next_number(target_card: SolitairePlayingCard) -> bool:
	var current_number = int(number)
	var target_number = int(target_card.number)
	var next_number = (current_number % 13) + 1
	return next_number == target_number


## Check if this card has different color from other card
func is_different_color(other: SolitairePlayingCard) -> bool:
	return card_color != other.card_color


func _get_suit_from_string(_str: String) -> Suit:
	if _str == "spade":
		return Suit.SPADE
	elif _str == "heart":
		return Suit.HEART
	elif _str == "diamond":
		return Suit.DIAMOND
	elif _str == "club":
		return Suit.CLUB
	else:
		return Suit.NONE


func _get_number_from_string(_str: String) -> Number:
	if _str == "2":
		return Number._2
	elif _str == "3":
		return Number._3
	elif _str == "4":
		return Number._4
	elif _str == "5":
		return Number._5
	elif _str == "6":
		return Number._6
	elif _str == "7":
		return Number._7
	elif _str == "8":
		return Number._8
	elif _str == "9":
		return Number._9
	elif _str == "10":
		return Number._10
	elif _str == "J":
		return Number._J
	elif _str == "Q":
		return Number._Q
	elif _str == "K":
		return Number._K
	elif _str == "A":
		return Number._A
	else:
		return Number._OTHER


func _on_mouse_enter() -> void:
	if is_stop_control:
		return
	super._on_mouse_enter()


func _on_mouse_exit() -> void:
	if is_stop_control:
		return
	super._on_mouse_exit()


func _on_gui_input(event: InputEvent) -> void:
	if is_stop_control:
		return

	# Track mouse button for click detection
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.is_pressed():
			_click_start_time = Time.get_ticks_msec()
			_click_start_position = event.global_position
		elif event.is_released():
			# Check if this was a click (quick release without much movement)
			var elapsed = Time.get_ticks_msec() - _click_start_time
			var distance = event.global_position.distance_to(_click_start_position)

			if elapsed < CLICK_TIME_THRESHOLD and distance < CLICK_DISTANCE_THRESHOLD:
				# This is a click - try auto-move
				if _try_click_auto_move():
					# Auto-move succeeded, don't process as normal drag
					return

	super._on_gui_input(event)


## Try to auto-move this card on click. Returns true if move was successful.
func _try_click_auto_move() -> bool:
	if not show_front or not can_be_interacted_with:
		return false

	# Get the solitaire game reference from the container
	var container = card_container
	if container == null:
		return false

	var solitaire_game = container.get("solitaire_game")
	if solitaire_game == null:
		return false

	# Try auto-move through the game
	return solitaire_game.try_click_auto_move(self)

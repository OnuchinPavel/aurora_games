## Game Generator for Solitaire - seed-based deterministic shuffling.
## Deals 28 cards to tableaus (1+2+3+4+5+6+7), remaining 24 to stock.
class_name SolitaireGameGenerator
extends Node


## Use Linear Congruential Generator for deterministic randomness
func random_generator(game_seed: int = 1, count: int = 1) -> Array:
	var max_int32 = (1 << 31) - 1
	game_seed = game_seed & max_int32
	var rnd_numbers = []
	for i in range(count):
		game_seed = (game_seed * 214013 + 2531011) & max_int32
		rnd_numbers.append(game_seed >> 16)
	return rnd_numbers


## Fisher-Yates shuffle with seed
func deal(game_seed: int) -> Array:
	var nc = 52
	var cards = []
	for i in range(nc - 1, -1, -1):
		cards.append(i)
	var rnd_numbers = random_generator(game_seed, nc)
	for i in range(nc):
		var r = rnd_numbers[i]
		var j = (nc - 1) - r % (nc - i)
		var temp = cards[i]
		cards[i] = cards[j]
		cards[j] = temp
	return cards


## Convert card indices to card names
func generate_cards(cards: Array) -> Array:
	var results = []
	for c in cards:
		var suit = _get_suit(c)
		var number = _get_number(c)
		var card_name = SolitairePlayingCard.get_card_name(suit, number)
		results.append(card_name)
	return results


## Distribute cards for Solitaire:
## - First 28 cards go to tableaus (1, 2, 3, 4, 5, 6, 7 cards each)
## - Remaining 24 cards go to stock
func distribute_for_solitaire(card_names: Array) -> Dictionary:
	var tableau_cards: Array = []  # Array of Arrays, one per tableau
	var stock_cards: Array = []

	# Initialize 7 empty arrays for tableaus
	for i in range(7):
		tableau_cards.append([])

	# Deal to tableaus: tableau 0 gets 1 card, tableau 1 gets 2, etc.
	var card_index = 0
	for tableau_index in range(7):
		for card_count in range(tableau_index + 1):
			tableau_cards[tableau_index].append(card_names[card_index])
			card_index += 1

	# Remaining cards go to stock
	while card_index < card_names.size():
		stock_cards.append(card_names[card_index])
		card_index += 1

	return {
		"tableaus": tableau_cards,
		"stock": stock_cards
	}


func print_log(cards: Array) -> void:
	var l = []
	var numbers = "A23456789TJQK"
	var suits = "CDHS"
	for c in cards:
		@warning_ignore("integer_division")
		var number = numbers[c / 4]
		var suit = suits[c % 4]
		l.append(number + suit)
	for i in range(0, l.size(), 8):
		var line = " ".join(l.slice(i, i + 8))
		print(line)


func _get_number(card: int) -> SolitairePlayingCard.Number:
	@warning_ignore("integer_division")
	var num = card / 4
	match num:
		0:
			return SolitairePlayingCard.Number._A
		1:
			return SolitairePlayingCard.Number._2
		2:
			return SolitairePlayingCard.Number._3
		3:
			return SolitairePlayingCard.Number._4
		4:
			return SolitairePlayingCard.Number._5
		5:
			return SolitairePlayingCard.Number._6
		6:
			return SolitairePlayingCard.Number._7
		7:
			return SolitairePlayingCard.Number._8
		8:
			return SolitairePlayingCard.Number._9
		9:
			return SolitairePlayingCard.Number._10
		10:
			return SolitairePlayingCard.Number._J
		11:
			return SolitairePlayingCard.Number._Q
		12:
			return SolitairePlayingCard.Number._K
		_:
			push_error("Wrong card number within the game generating process")
			return SolitairePlayingCard.Number._OTHER


func _get_suit(card: int) -> SolitairePlayingCard.Suit:
	var num = card % 4
	match num:
		0:
			return SolitairePlayingCard.Suit.CLUB
		1:
			return SolitairePlayingCard.Suit.DIAMOND
		2:
			return SolitairePlayingCard.Suit.HEART
		3:
			return SolitairePlayingCard.Suit.SPADE
		_:
			push_error("Wrong card suit within the game generating process")
			return SolitairePlayingCard.Suit.NONE

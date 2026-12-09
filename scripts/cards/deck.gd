class_name Deck
extends RefCounted
## Moves physical card copies between hand, draw and discard zones.

signal changed
signal reshuffled(card_count: int)

const HAND_SIZE: int = 4
const REFILL_DELAY_SECONDS: float = 1.0
const STARTING_CARD_IDS: Array[StringName] = [
	&"slash", &"slash", &"slash",
	&"shield", &"shield", &"shield",
	&"roll", &"roll",
	&"dash_slash", &"front_kick",
	&"cursor_blink",
]

var hand: Array[CardData] = []
var draw_pile: Array[CardData] = []
var discard_pile: Array[CardData] = []
var refill_time_left: Array[float] = []
var reshuffle_count: int = 0
## Multiplier for empty-slot refill progress; values below 1 slow each timer.
var refill_rate_multiplier: float = 1.0

var _catalog: Array[CardData] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Builds a deck from the card catalog and deals an initial hand.
## Args:
##   card_catalog: authored card resources indexed by their stable IDs.
## Side effects: initializes all card zones and chooses a random draw order.
func _init(card_catalog: Array[CardData]) -> void:
	_catalog = card_catalog.duplicate()
	reset()


## Rebuilds the eleven-card starting deck and deals four cards.
## Args:
##   seed_value: deterministic random seed, or a negative value for a random seed.
## Side effects: clears piles, shuffles by random draws, and emits changed.
func reset(seed_value: int = -1) -> void:
	hand.clear()
	draw_pile.clear()
	discard_pile.clear()
	refill_time_left.clear()
	reshuffle_count = 0
	refill_rate_multiplier = 1.0
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	for card_id: StringName in STARTING_CARD_IDS:
		var card: CardData = _find_card(card_id)
		if card == null:
			push_error("Deck catalog is missing starting card '%s'." % card_id)
			continue
		draw_pile.append(card)
	for slot: int in range(HAND_SIZE):
		hand.append(null)
		refill_time_left.append(0.0)
	for slot: int in range(HAND_SIZE):
		draw_to_slot(slot)
	changed.emit()


## Advances independent empty-slot refill timers.
## Args:
##   delta: elapsed time in seconds.
## Side effects: draws into slots whose one-second timer has elapsed.
func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	for slot: int in range(HAND_SIZE):
		if hand[slot] != null:
			continue
		refill_time_left[slot] = maxf(0.0, refill_time_left[slot] - delta)
		if is_zero_approx(refill_time_left[slot]):
			draw_to_slot(slot)


## Returns the card currently occupying a hand slot.
## Args:
##   slot: zero-based visible hand slot.
## Returns: the card resource, or null for an invalid or empty slot.
func card_in_slot(slot: int) -> CardData:
	if slot < 0 or slot >= hand.size():
		return null
	return hand[slot]


## Moves a card from a valid hand slot to the discard pile.
## Args:
##   slot: zero-based visible hand slot.
## Returns: the discarded card, or null if the slot is invalid or empty.
## Side effects: empties the slot, starts its refill timer, and emits changed.
func discard_slot(slot: int) -> CardData:
	if slot < 0 or slot >= hand.size() or hand[slot] == null:
		return null
	var card: CardData = hand[slot]
	hand[slot] = null
	discard_pile.append(card)
	refill_time_left[slot] = REFILL_DELAY_SECONDS
	changed.emit()
	return card


## Draws one random card into an empty hand slot.
## Args:
##   slot: zero-based visible hand slot.
## Returns: true when a card was drawn, otherwise false.
## Side effects: draws without replacement and shuffles discard only on demand.
func draw_to_slot(slot: int) -> bool:
	if slot < 0 or slot >= hand.size() or hand[slot] != null:
		return false
	if draw_pile.is_empty():
		if discard_pile.is_empty():
			return false
		draw_pile.append_array(discard_pile)
		discard_pile.clear()
		_shuffle_draw_pile()
		reshuffle_count += 1
		reshuffled.emit(draw_pile.size())
	if draw_pile.is_empty():
		return false
	var draw_index: int = _rng.randi_range(0, draw_pile.size() - 1)
	hand[slot] = draw_pile.pop_at(draw_index)
	refill_time_left[slot] = 0.0
	changed.emit()
	return true


## Locates a card resource by ID without copying shared resource data.
## Args:
##   card_id: stable ID stored in the deck list.
## Returns: the matching resource, or null if the catalog is incomplete.
func _find_card(card_id: StringName) -> CardData:
	for card: CardData in _catalog:
		if card.card_id == card_id:
			return card
	return null


## Randomizes only cards already moved from discard back into the draw pile.
## Side effects: swaps draw-pile entries using the deck's seeded random source.
func _shuffle_draw_pile() -> void:
	for index: int in range(draw_pile.size() - 1, 0, -1):
		var other_index: int = _rng.randi_range(0, index)
		var temporary: CardData = draw_pile[index]
		draw_pile[index] = draw_pile[other_index]
		draw_pile[other_index] = temporary

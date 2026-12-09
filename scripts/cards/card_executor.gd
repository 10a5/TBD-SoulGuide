class_name CardExecutor
extends RefCounted
## Applies the energy and deck side effects of a successful card play.


## Spends energy and discards a card only when every play check passes.
## Args:
##   slot: zero-based hand slot requested by input or UI.
##   deck: deck containing the physical card.
##   energy: current energy pool.
##   action_locked: whether an action state currently rejects new cards.
## Returns: true if the card was accepted, otherwise false with no card or energy loss.
static func try_play(slot: int, deck: Deck, energy: EnergyPool, action_locked: bool = false) -> bool:
	if action_locked:
		return false
	var card: CardData = deck.card_in_slot(slot)
	if card == null or not energy.can_spend(float(card.energy_cost)):
		return false
	if not energy.try_spend(float(card.energy_cost)):
		return false
	var discarded_card: CardData = deck.discard_slot(slot)
	if discarded_card == null:
		energy.restore(float(card.energy_cost))
		return false
	return true

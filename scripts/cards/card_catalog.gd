class_name CardCatalog
extends RefCounted
## Provides the authored card resources to deck and UI systems.

const CARD_RESOURCES: Array[CardData] = [
	preload("res://data/cards/punch.tres"),
	preload("res://data/cards/slash.tres"),
	preload("res://data/cards/front_kick.tres"),
	preload("res://data/cards/sweep.tres"),
	preload("res://data/cards/shot.tres"),
	preload("res://data/cards/charged_slash.tres"),
	preload("res://data/cards/shield.tres"),
	preload("res://data/cards/roll.tres"),
	preload("res://data/cards/blink.tres"),
	preload("res://data/cards/cursor_blink.tres"),
	preload("res://data/cards/jet_jump.tres"),
	preload("res://data/cards/dash_slash.tres"),
	preload("res://data/cards/airborne_slash.tres"),
	preload("res://data/cards/dive_slash.tres"),
]


## Returns all card resources in stable catalog order.
## Returns: a typed copy so callers cannot change the catalog array.
static func all_cards() -> Array[CardData]:
	return CARD_RESOURCES.duplicate()


## Finds one card by its stable gameplay identifier.
## Args:
##   card_id: identifier to look up.
## Returns: the matching resource, or null if it is not in the catalog.
static func find_by_id(card_id: StringName) -> CardData:
	for card: CardData in CARD_RESOURCES:
		if card.card_id == card_id:
			return card
	return null

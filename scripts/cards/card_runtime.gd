class_name CardRuntime
extends Node
## Wires deck, energy, card input and hand presentation into the main scene.

signal card_played(card: CardData, slot: int)
signal card_play_requested(card: CardData, slot: int, aim_screen_position: Vector2)
signal card_targeting_requested(card: CardData, slot: int)

@onready var _hand_view: HandView = $HandView

var deck: Deck
var energy: EnergyPool
var action_locked: bool = false
var shield_points: float = 0.0
var _status_message: String = ""


## Initializes the starting deck and connects the hand UI to card logic.
## Side effects: creates deck and energy state and renders the first hand.
func _ready() -> void:
	deck = Deck.new(CardCatalog.all_cards())
	energy = EnergyPool.new()
	deck.changed.connect(_refresh_hand)
	energy.changed.connect(_on_energy_changed)
	_hand_view.card_requested.connect(_try_play_card)
	_hand_view.target_selection_requested.connect(_try_begin_targeting)
	_refresh_hand()


## Advances deck refill and energy regeneration using frame time.
## Args:
##   delta: elapsed time in seconds.
## Side effects: updates the deck and energy pool.
func _process(delta: float) -> void:
	deck.tick(delta * deck.refill_rate_multiplier)
	energy.tick(delta)


## Sets the current card-slot refill multiplier from a temporary enemy effect.
## Args:
##   multiplier: refill rate in the range 0..1; 1 restores the normal timer speed.
## Side effects: updates the Deck timer scale without resetting active slot timers.
func set_refill_rate_multiplier(multiplier: float) -> void:
	if deck == null:
		return
	deck.refill_rate_multiplier = clampf(multiplier, 0.0, 1.0)


## Handles number-key input for the first nine hand slots.
## Args:
##   event: key event forwarded by Godot's unhandled input stage.
## Side effects: requests a play and marks recognized key presses handled.
func _unhandled_key_input(event: InputEvent) -> void:
	for slot: int in range(9):
		var action: StringName = StringName("play_card_%d" % (slot + 1))
		if event.is_action_pressed(action, false):
			var card: CardData = deck.card_in_slot(slot)
			if card != null and card.activation_mode == CardData.ActivationMode.GROUND_TARGET:
				_try_begin_targeting(slot)
			else:
				_try_play_card(slot, get_viewport().get_mouse_position())
			get_viewport().set_input_as_handled()
			return


## Requests one card play from the action router or commits it in a standalone hand.
## Args:
##   slot: zero-based hand slot selected by keyboard or mouse.
##   aim_screen_position: viewport position used to aim the attack, normally the current mouse.
## Side effects: validates local resources, routes the action request, and updates the HUD.
func _try_play_card(slot: int, aim_screen_position: Vector2 = Vector2(-1.0, -1.0)) -> void:
	var card: CardData = deck.card_in_slot(slot)
	if card == null:
		_status_message = "No card in that slot"
	elif action_locked:
		_status_message = "Action locked"
	elif not energy.can_spend(float(card.energy_cost)):
		_status_message = "Not enough energy"
	elif card_play_requested.get_connections().is_empty():
		commit_card_play(card, slot)
	else:
		card_play_requested.emit(card, slot, aim_screen_position)
		return
	_refresh_hand()


## Checks a selected ground-target card before showing its target cursor.
## Args:
##   slot: zero-based hand slot selected by mouse or number key.
## Side effects: reports local rejection or asks the action router to approve targeting.
func _try_begin_targeting(slot: int) -> void:
	var card: CardData = deck.card_in_slot(slot)
	if card == null:
		_status_message = "No card in that slot"
	elif action_locked:
		_status_message = "Action locked"
	elif not energy.can_spend(float(card.energy_cost)):
		_status_message = "Not enough energy"
	elif card.activation_mode != CardData.ActivationMode.GROUND_TARGET:
		_status_message = "Card does not need a target"
	elif card_targeting_requested.get_connections().is_empty():
		begin_card_targeting(card, slot)
	else:
		card_targeting_requested.emit(card, slot)
		return
	_refresh_hand()


## Opens the target cursor after the action router has checked the player state.
## Args:
##   requested_card: ground-target card selected by the player.
##   slot: zero-based hand slot that must still contain that card.
## Returns: true when the hand view entered targeting mode.
## Side effects: displays a destination prompt and hides the system pointer.
func begin_card_targeting(requested_card: CardData, slot: int) -> bool:
	if requested_card == null or deck.card_in_slot(slot) != requested_card:
		reject_card_play("Card unavailable")
		return false
	if requested_card.activation_mode != CardData.ActivationMode.GROUND_TARGET:
		reject_card_play("Card does not need a target")
		return false
	if not energy.can_spend(float(requested_card.energy_cost)):
		reject_card_play("Not enough energy")
		return false
	_status_message = "Choose a destination · Esc cancels"
	_refresh_hand()
	return _hand_view.begin_targeting(slot)


## Commits a play that has already passed the character action preflight.
## Args:
##   requested_card: card resource approved by the action router.
##   slot: zero-based hand slot that must still contain that card.
## Returns: true when energy and discard changes are committed.
## Side effects: spends energy, discards the card, and emits card_played.
func commit_card_play(requested_card: CardData, slot: int) -> bool:
	if requested_card == null or deck.card_in_slot(slot) != requested_card:
		reject_card_play("Card unavailable")
		return false
	if not energy.can_spend(float(requested_card.energy_cost)):
		reject_card_play("Not enough energy")
		return false
	if not CardExecutor.try_play(slot, deck, energy, action_locked):
		reject_card_play("Card unavailable")
		return false
	_status_message = "%s played" % requested_card.display_name
	card_played.emit(requested_card, slot)
	_refresh_hand()
	return true


## Reports an action preflight rejection without changing deck or energy state.
## Args:
##   reason: short message shown in the hand status line.
## Side effects: updates the visible status message.
func reject_card_play(reason: String) -> void:
	_status_message = reason
	_refresh_hand()


## Stores the latest shield amount sent by PlayerController and refreshes the HUD.
## Args:
##   current_points: current stackable shield amount, in points.
## Side effects: updates the hand view's shield lantern and affordability display.
func set_shield_points(current_points: float) -> void:
	shield_points = maxf(0.0, current_points)
	_refresh_hand()


## Keeps the hand view synchronized with the current deck and energy state.
## Side effects: updates visible cards, energy values and status feedback.
func _refresh_hand() -> void:
	if not is_instance_valid(_hand_view) or deck == null or energy == null:
		return
	_hand_view.render(
		deck.hand,
		energy.current_energy,
		energy.max_energy,
		_status_message,
		shield_points
	)


## Refreshes the hand view when energy regenerates or is spent.
## Args:
##   _current_energy: current energy points, already stored in EnergyPool.
##   _maximum_energy: maximum energy points, already stored in EnergyPool.
## Side effects: refreshes affordability and the energy display.
func _on_energy_changed(_current_energy: float, _maximum_energy: float) -> void:
	_refresh_hand()

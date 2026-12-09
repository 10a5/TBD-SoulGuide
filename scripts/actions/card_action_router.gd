class_name CardActionRouter
extends Node
## Coordinates the card transaction between CardRuntime and PlayerController.

@export var player_path: NodePath
@export var card_runtime_path: NodePath

var _player: PlayerController
var _card_runtime: CardRuntime


## Resolves the scene-owned systems and connects card-play and shield signals.
## Side effects: routes card requests and forwards the player's shield amount to the HUD.
func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_card_runtime = get_node_or_null(card_runtime_path) as CardRuntime
	if _player == null:
		push_error("CardActionRouter requires a PlayerController at %s" % player_path)
		return
	if _card_runtime == null:
		push_error("CardActionRouter requires a CardRuntime at %s" % card_runtime_path)
		return
	_card_runtime.card_play_requested.connect(_on_card_play_requested)
	_card_runtime.card_targeting_requested.connect(_on_card_targeting_requested)
	_player.shield_changed.connect(_card_runtime.set_shield_points)
	_card_runtime.set_shield_points(_player.action_state_machine.shield_points)


## Validates the character action before allowing energy and deck changes.
## Args:
##   card: requested card resource.
##   slot: zero-based hand slot requested by input or UI.
##   aim_screen_position: viewport position where the mouse released the card.
## Side effects: commits the runtime transaction, then starts the accepted action.
func _on_card_play_requested(card: CardData, slot: int, aim_screen_position: Vector2) -> void:
	if not _player.can_accept_card(card):
		_card_runtime.reject_card_play("Action locked")
		return
	if not _player.can_accept_card_at_screen_position(card, aim_screen_position):
		_card_runtime.reject_card_play("Invalid target")
		return
	if not _card_runtime.commit_card_play(card, slot):
		return
	if not _player.begin_card_action(card, aim_screen_position):
		push_error("Card action preflight changed during a synchronous play transaction")


## Approves a ground-target card without committing its cost or discard yet.
## Args:
##   card: ground-target card selected by the hand.
##   slot: zero-based hand slot that must still contain the selected card.
## Side effects: opens the target cursor only while the current action state accepts the card.
func _on_card_targeting_requested(card: CardData, slot: int) -> void:
	if not _player.can_accept_card(card):
		_card_runtime.reject_card_play("Action locked")
		return
	_card_runtime.begin_card_targeting(card, slot)

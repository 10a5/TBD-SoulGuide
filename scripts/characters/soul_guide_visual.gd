class_name SoulGuideVisual
extends Node3D
## Presentation of the skeletal Soul Guide: picks and layers animation clips.
##
## The AnimationTree is built here in code (docs/soul_guide_rig_and_actions.md §3):
##   locomotion (idle / walk / jump_rise / jump_fall)
##     -> full_a -> full_b   full-body one-shots, alternated so actions cross-fade
##     -> upper              chest, arms and props over walking or a full-body action
## PlayerController calls set_motion_state() every physics frame and forwards card
## actions to play_card_action() / finish_card_action(). Clip choice and timing rules
## live in SoulGuideClipLibrary; the lantern pendulum lives in SoulGuideSecondaryMotion.
## This node never moves the character body.

const Library = preload("res://scripts/characters/soul_guide_clip_library.gd")

## Cross-fade between locomotion clips (s).
@export var locomotion_xfade_s: float = 0.15
## Fade-in / fade-out of full-body actions (s).
@export var full_fade_in_s: float = 0.06
@export var full_fade_out_s: float = 0.15
## Fade-in / fade-out of upper-body actions (s).
@export var upper_fade_in_s: float = 0.04
@export var upper_fade_out_s: float = 0.12
## Smoothing rate of the speed ratio (1/s). Higher = reacts faster to speed changes.
@export var speed_smoothing_rate: float = 15.0

# Bones the upper layer overrides (everything from the chest up, plus the props).
const UPPER_BONES: Array[StringName] = [
	&"chest", &"neck", &"head", &"hood_tail", &"hood_edge", &"wrap_flap",
	&"upper_arm.L", &"lower_arm.L", &"hand.L", &"thread",
	&"upper_arm.R", &"lower_arm.R", &"hand.R", &"lantern_pole", &"lantern", &"lantern_tassel",
	&"pot_cord", &"pot",
]
const FULL_SLOTS: Array[StringName] = [&"full_a", &"full_b"]

@onready var _tree: AnimationTree = $Rig/AnimationTree
@onready var _player: AnimationPlayer = $Rig/AnimationPlayer

# _speed_ratio: smoothed horizontal speed / walk speed (0 = still, 1 = walk, 1.8 = burst).
# _vertical_speed: latest world vertical velocity (m/s).
# _airborne: true while off the floor.
# _locomotion: current locomotion clip name.
var _speed_ratio: float = 0.0
var _vertical_speed: float = 0.0
var _airborne: bool = false
var _locomotion: StringName = &"idle"
# _full_slot: index into FULL_SLOTS of the slot that plays the current full-body clip.
# _full_clip: current full-body clip (&"" when none); _full_time_left: its remaining
#   playback time (s), INF for looping clips.
# _queued_full_clip: clip to start when the current one ends (dive_hop -> dive_fall).
# _yield_on_move: the action ended in gameplay; fade its recovery out once the player moves.
var _full_slot: int = 1
var _full_clip: StringName = &""
var _full_time_left: float = 0.0
var _queued_full_clip: StringName = &""
var _yield_on_move: bool = false
# _upper_clip / _upper_time_left: current upper-body clip and remaining time (s).
var _upper_clip: StringName = &""
var _upper_time_left: float = 0.0
var _blend: AnimationNodeBlendTree


## Builds the layered AnimationTree and starts in idle.
## Side effects: assigns the tree root and activates the AnimationTree.
func _ready() -> void:
	_blend = _build_tree()
	_tree.tree_root = _blend
	_tree.active = true
	_tree.set("parameters/loco/transition_request", String(_locomotion))


## Updates the motion inputs that choose the locomotion clip.
## Args:
##   world_velocity: the character's velocity in world space (m/s).
##   walk_speed: base walking speed (m/s); normalises the speed ratio.
##   airborne: true when the character is not on the floor.
## Side effects: may switch the locomotion clip and play `land` on touchdown.
func set_motion_state(world_velocity: Vector3, walk_speed: float, airborne: bool) -> void:
	var physics_delta: float = 1.0 / float(Engine.physics_ticks_per_second)
	var horizontal_speed: float = Vector2(world_velocity.x, world_velocity.z).length()
	var target_ratio: float = horizontal_speed / maxf(walk_speed, 0.01)
	_speed_ratio = lerpf(_speed_ratio, target_ratio, 1.0 - exp(-speed_smoothing_rate * physics_delta))
	_vertical_speed = world_velocity.y
	var landed: bool = _airborne and not airborne
	_airborne = airborne
	if landed and Library.should_play_land(_full_clip):
		_play_full(&"land", 1.0)
	_update_locomotion()


## Starts the clip for a card action that the action state machine accepted.
## Args:
##   card: the card that started; its CardData timing sets the playback speed.
##   over_roll: true when an attack is inserted into an active Roll and must keep
##     the Roll's full-body animation underneath it.
## Side effects: fires a full-body or upper-body one-shot.
func play_card_action(card: CardData, over_roll: bool = false) -> void:
	if card == null:
		return
	var clip: StringName = Library.clip_for_card(card.card_id, not _airborne)
	if clip == &"" or not _player.has_animation(clip):
		push_warning("SoulGuideVisual: no clip for card %s" % card.card_id)
		return
	var speed: float = Library.playback_speed(clip, Library.gameplay_anchor_s(card, clip))
	if over_roll or Library.layer_of(clip) == Library.Layer.UPPER:
		_play_upper(clip, speed)
		return
	_play_full(clip, speed)
	if clip == &"dive_hop":
		_queued_full_clip = &"dive_fall"


## Handles the end of a card action in gameplay.
## Args:
##   card_id: CardData.card_id of the action that ended.
## Side effects: plays dive_land after a dive, otherwise lets the recovery yield to movement.
func finish_card_action(card_id: StringName) -> void:
	if card_id == &"dive_slash":
		_play_full(&"dive_land", 1.0)
		return
	if _full_clip != &"":
		_yield_on_move = true


## Returns: the current full-body clip (&"" when none), for tests and debugging.
func get_full_clip() -> StringName:
	return _full_clip


## Returns: the current upper-body clip (&"" when none).
func get_upper_clip() -> StringName:
	return _upper_clip


## Returns: the current locomotion clip.
func get_locomotion_clip() -> StringName:
	return _locomotion


## Advances clip timers, chains queued clips and fades recovery when the player moves.
## Args:
##   delta: frame time (s).
## Side effects: may fire or fade out one-shots.
func _process(delta: float) -> void:
	if _upper_clip != &"":
		_upper_time_left -= delta
		if _upper_time_left <= 0.0:
			_upper_clip = &""
	if _full_clip == &"":
		return
	_full_time_left -= delta
	if _full_time_left <= 0.0:
		var next: StringName = _queued_full_clip
		_queued_full_clip = &""
		_full_clip = &""
		_yield_on_move = false
		if next != &"":
			_play_full(next, 1.0)
		return
	if _yield_on_move and Library.should_yield_to_movement(_speed_ratio):
		_fade_out_full()


## Switches the locomotion transition and the walk speed from the motion state.
## Side effects: sets AnimationTree parameters.
func _update_locomotion() -> void:
	var wanted: StringName = Library.locomotion_for(_airborne, _vertical_speed, _speed_ratio)
	if wanted != _locomotion:
		_locomotion = wanted
		_tree.set("parameters/loco/transition_request", String(wanted))
	_tree.set("parameters/walk_speed/scale", Library.walk_speed_scale(_speed_ratio))


## Plays a full-body clip on the free slot and fades out the other slot.
## Args:
##   clip: clip name; speed: playback speed (1.0 = authored).
## Side effects: changes the slot's animation and fires it; resets queue/yield state.
func _play_full(clip: StringName, speed: float) -> void:
	var previous_slot: StringName = FULL_SLOTS[_full_slot]
	_full_slot = 1 - _full_slot
	var slot: StringName = FULL_SLOTS[_full_slot]
	(_blend.get_node(String(slot) + "_clip") as AnimationNodeAnimation).animation = clip
	_tree.set("parameters/%s_speed/scale" % slot, speed)
	_tree.set("parameters/%s/request" % slot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	if _tree.get("parameters/%s/active" % previous_slot):
		_tree.set("parameters/%s/request" % previous_slot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	_full_clip = clip
	var looping: bool = _player.get_animation(clip).loop_mode != Animation.LOOP_NONE
	_full_time_left = INF if looping else Library.length_s(clip) / speed
	_queued_full_clip = &""
	_yield_on_move = false


## Fades out whichever full-body slot is playing (its recovery yields to movement).
## Side effects: requests FADE_OUT on the active slot (full_fade_out_s) and clears the full clip.
func _fade_out_full() -> void:
	_tree.set("parameters/%s/request" % FULL_SLOTS[_full_slot], AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	_full_clip = &""
	_yield_on_move = false
	_queued_full_clip = &""


## Plays an upper-body clip (re-firing restarts it).
## Args:
##   clip: clip name; speed: playback speed.
## Side effects: changes the upper animation node and fires the upper one-shot.
func _play_upper(clip: StringName, speed: float) -> void:
	(_blend.get_node("upper_clip") as AnimationNodeAnimation).animation = clip
	_tree.set("parameters/upper_speed/scale", speed)
	_tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_upper_clip = clip
	_upper_time_left = Library.length_s(clip) / speed


## Builds the blend tree described in the class comment.
## Returns: the root AnimationNodeBlendTree.
func _build_tree() -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeTransition.new()
	loco.xfade_time = locomotion_xfade_s
	for clip: StringName in [&"idle", &"walk", &"jump_rise", &"jump_fall"]:
		loco.add_input(String(clip))
	bt.add_node("loco", loco)
	for i in 4:
		var clip: StringName = [&"idle", &"walk", &"jump_rise", &"jump_fall"][i]
		bt.add_node(String(clip), _anim_node(clip))
		if clip == &"walk":
			bt.add_node("walk_speed", AnimationNodeTimeScale.new())
			bt.connect_node("walk_speed", 0, "walk")
			bt.connect_node("loco", i, "walk_speed")
		else:
			bt.connect_node("loco", i, String(clip))
	var below: String = "loco"
	for slot: StringName in FULL_SLOTS:
		below = _add_one_shot(bt, String(slot), below, &"idle", full_fade_in_s, full_fade_out_s, false)
	below = _add_one_shot(bt, "upper", below, &"cast_ward", upper_fade_in_s, upper_fade_out_s, true)
	bt.connect_node("output", 0, below)
	return bt


## Adds a one-shot with its own clip and time-scale nodes on top of `below`.
## Args:
##   bt: blend tree being built; slot: one-shot node name; below: node feeding input 0.
##   clip: initial clip; fade_in / fade_out: fade times (s); upper: filter to UPPER_BONES.
## Returns: the one-shot node name (the next layer's input).
func _add_one_shot(bt: AnimationNodeBlendTree, slot: String, below: String, clip: StringName,
		fade_in: float, fade_out: float, upper: bool) -> String:
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = fade_in
	shot.fadeout_time = fade_out
	if upper:
		shot.filter_enabled = true
		for bone: StringName in UPPER_BONES:
			shot.set_filter_path(NodePath("Armature/Skeleton3D:%s" % bone), true)
	bt.add_node(slot, shot)
	bt.add_node(slot + "_clip", _anim_node(clip))
	bt.add_node(slot + "_speed", AnimationNodeTimeScale.new())
	bt.connect_node(slot + "_speed", 0, slot + "_clip")
	bt.connect_node(slot, 0, below)
	bt.connect_node(slot, 1, slot + "_speed")
	return slot


## Returns: an animation node that plays `clip`.
func _anim_node(clip: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	return node

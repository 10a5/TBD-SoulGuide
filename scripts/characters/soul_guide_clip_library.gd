class_name SoulGuideClipLibrary
extends RefCounted
## Scene-free rules for the Soul Guide's animation clips.
##
## Maps card IDs to clips, says which playback layer a clip uses, and aligns each
## clip's authored contact frame with the gameplay time from CardData. The table
## mirrors tools/blender/soul_guide_clips.py and docs/soul_guide_rig_and_actions.md §5.
## Gameplay never reads this: it only decides how the model presents an action.

enum Layer { LOCOMOTION, FULL, UPPER }

## Frames per second the clips were authored at (one frame = one default physics tick).
const FPS: float = 60.0
## Playback speed limits, so a badly tuned card can't freeze or blur a clip.
const MIN_SPEED: float = 0.25
const MAX_SPEED: float = 4.0
## Speed ratio (current speed / walk speed) above which the character counts as moving.
const MOVING_RATIO: float = 0.1
## Upward speed (m/s) above which the airborne pose is the rising one.
const RISE_SPEED_MPS: float = 0.3

# CLIPS: clip name -> layer, authored length and contact frame (60 fps frames).
#   contact_f: frame where the clip's gameplay event lands (hit, roll end, charge release);
#   -1 for clips without one.
const CLIPS: Dictionary = {
	&"idle": {"layer": Layer.LOCOMOTION, "length_f": 96, "contact_f": -1},
	&"walk": {"layer": Layer.LOCOMOTION, "length_f": 36, "contact_f": -1},
	&"jump_rise": {"layer": Layer.LOCOMOTION, "length_f": 24, "contact_f": -1},
	&"jump_fall": {"layer": Layer.LOCOMOTION, "length_f": 24, "contact_f": -1},
	&"land": {"layer": Layer.FULL, "length_f": 14, "contact_f": 2},
	&"thread_flick": {"layer": Layer.UPPER, "length_f": 24, "contact_f": 5},
	&"pole_strike": {"layer": Layer.UPPER, "length_f": 36, "contact_f": 8},
	&"pole_sweep": {"layer": Layer.UPPER, "length_f": 40, "contact_f": 11},
	&"lantern_whirl": {"layer": Layer.FULL, "length_f": 66, "contact_f": 48},
	&"pot_slam": {"layer": Layer.FULL, "length_f": 40, "contact_f": 12},
	&"cast_bolt": {"layer": Layer.UPPER, "length_f": 30, "contact_f": 6},
	&"cast_ward": {"layer": Layer.UPPER, "length_f": 36, "contact_f": 10},
	&"roll": {"layer": Layer.FULL, "length_f": 27, "contact_f": 27},
	&"blink": {"layer": Layer.FULL, "length_f": 16, "contact_f": 4},
	&"pole_lunge": {"layer": Layer.FULL, "length_f": 30, "contact_f": 14},
	&"jet_jump": {"layer": Layer.FULL, "length_f": 24, "contact_f": 10},
	&"aerial_arc": {"layer": Layer.FULL, "length_f": 30, "contact_f": 11},
	&"dive_hop": {"layer": Layer.FULL, "length_f": 10, "contact_f": 10},
	&"dive_fall": {"layer": Layer.FULL, "length_f": 12, "contact_f": -1},
	&"dive_land": {"layer": Layer.FULL, "length_f": 36, "contact_f": 0},
}

# CARD_CLIPS: card_id -> clip. Prop reskin decided by the user (lantern pole, pot, thread);
# Dive Slash starts with dive_hop on the ground (see clip_for_card).
const CARD_CLIPS: Dictionary = {
	&"punch": &"thread_flick",
	&"slash": &"pole_strike",
	&"sweep": &"pole_sweep",
	&"front_kick": &"lantern_whirl",
	&"charged_slash": &"pot_slam",
	&"shot": &"cast_bolt",
	&"shield": &"cast_ward",
	&"roll": &"roll",
	&"blink": &"blink",
	&"cursor_blink": &"blink",
	&"dash_slash": &"pole_lunge",
	&"jet_jump": &"jet_jump",
	&"airborne_slash": &"aerial_arc",
	&"dive_slash": &"dive_hop",
}

# DURATION_ANCHORED: cards whose contact frame lines up with CardData.duration_s.
const DURATION_ANCHORED: Array[StringName] = [
	&"punch", &"slash", &"sweep", &"front_kick", &"charged_slash", &"roll",
	&"dash_slash", &"jet_jump", &"airborne_slash",
]

# Clips that a landing may interrupt with the short `land` settle.
const LANDABLE_CLIPS: Array[StringName] = [&"", &"jet_jump", &"aerial_arc"]


## Returns the clip that presents a card action.
## Args:
##   card_id: CardData.card_id of the action that started.
##   is_on_floor: whether the character was grounded when the card started.
## Returns: the clip name, or &"" for unknown cards.
static func clip_for_card(card_id: StringName, is_on_floor: bool) -> StringName:
	if card_id == &"dive_slash" and not is_on_floor:
		return &"dive_fall"
	return CARD_CLIPS.get(card_id, &"")


## Returns the playback layer of a clip.
## Args:
##   clip: clip name from CLIPS.
## Returns: Layer value; LOCOMOTION for unknown clips.
static func layer_of(clip: StringName) -> Layer:
	return CLIPS.get(clip, {}).get("layer", Layer.LOCOMOTION)


## Returns: the authored clip length in seconds at speed 1.0 (0 for unknown clips).
static func length_s(clip: StringName) -> float:
	return float(CLIPS.get(clip, {}).get("length_f", 0)) / FPS


## Returns: the authored contact time in seconds at speed 1.0, or -1 when the clip has none.
static func contact_s(clip: StringName) -> float:
	var frame: int = CLIPS.get(clip, {}).get("contact_f", -1)
	return -1.0 if frame < 0 else float(frame) / FPS


## Returns the gameplay time a clip's contact frame must line up with.
## Args:
##   card: the card that started (its CardData values are the report timings).
##   clip: clip chosen by clip_for_card().
## Returns: seconds from action start to the gameplay event, or 0 when the clip
##   plays at its authored speed.
static func gameplay_anchor_s(card: CardData, clip: StringName) -> float:
	if card == null:
		return 0.0
	if clip == &"dive_hop":
		return card.startup_duration_s
	if card.card_id in DURATION_ANCHORED and clip == CARD_CLIPS.get(card.card_id, &""):
		return card.duration_s
	return 0.0


## Computes the playback speed that puts the contact frame on the gameplay event.
## Args:
##   clip: clip name.
##   gameplay_s: output of gameplay_anchor_s() (s); <= 0 means "no anchor".
## Returns: contact_s / gameplay_s clamped to [MIN_SPEED, MAX_SPEED], or 1.0
##   when the clip or the card has no timing to match.
static func playback_speed(clip: StringName, gameplay_s: float) -> float:
	var authored: float = contact_s(clip)
	if authored <= 0.0 or gameplay_s <= 0.0:
		return 1.0
	return clampf(authored / gameplay_s, MIN_SPEED, MAX_SPEED)


## Chooses the locomotion clip from the motion state.
## Args:
##   airborne: true when the character is off the floor.
##   vertical_speed_mps: world vertical velocity (m/s, + is up).
##   speed_ratio: horizontal speed / walk speed (0 = still, 1 = walking).
## Returns: &"jump_rise", &"jump_fall", &"walk" or &"idle".
static func locomotion_for(airborne: bool, vertical_speed_mps: float, speed_ratio: float) -> StringName:
	if airborne:
		return &"jump_rise" if vertical_speed_mps > RISE_SPEED_MPS else &"jump_fall"
	return &"walk" if speed_ratio > MOVING_RATIO else &"idle"


## Returns the walk cycle speed for a speed ratio (1.0 at walking speed, 1.8 during burst).
## Args:
##   speed_ratio: horizontal speed / walk speed.
## Returns: playback speed clamped to [0.5, 2.0] so slow drifts still step.
static func walk_speed_scale(speed_ratio: float) -> float:
	return clampf(speed_ratio, 0.5, 2.0)


## Returns: true when landing should play the short `land` settle over the given
##   active full-body clip (&"" when none is playing).
static func should_play_land(active_full_clip: StringName) -> bool:
	return active_full_clip in LANDABLE_CLIPS


## Returns: true when a finished action's remaining recovery frames should fade out
##   because the player is moving again.
static func should_yield_to_movement(speed_ratio: float) -> bool:
	return speed_ratio > 0.25

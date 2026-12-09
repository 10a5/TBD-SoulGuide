class_name CardData
extends Resource
## Static data for a physical action card.

## Whether a card resolves on selection or waits for a ground point.
enum ActivationMode { TAP, GROUND_TARGET }

## Stable gameplay identifier used by the deck and action systems.
@export var card_id: StringName = &""
## Input needed to activate this card; ground-target cards wait for a world click.
@export var activation_mode: ActivationMode = ActivationMode.TAP
## Name shown on the hand talisman.
@export var display_name: String = ""
## Broad action family used for the card label.
@export var category: StringName = &"attack"
## Energy required to play this card (energy points); higher values are harder to afford.
@export var energy_cost: int = 1
## Damage dealt by the action (health points); higher values increase its impact.
@export var damage: int = 0
## Area radius (m); higher values affect a wider area.
@export var radius_m: float = 0.0
## Maximum straight-line range (m); higher values reach farther.
@export var range_m: float = 0.0
## Travel distance (m); higher values move farther.
@export var distance_m: float = 0.0
## Action duration (s); higher values keep the action active longer.
@export var duration_s: float = 0.0
## Horizontal action speed (m/s); higher values move farther during a fixed duration.
@export var horizontal_speed_mps: float = 0.0
## Vertical action speed (m/s); higher values launch higher or dive faster.
@export var vertical_speed_mps: float = 0.0
## Grounded dive wind-up duration (s); higher values delay the downward launch.
@export var startup_duration_s: float = 0.0
## Grounded dive hop speed (m/s); higher values lift the character farther before diving.
@export var startup_vertical_speed_mps: float = 0.0
## Shield granted (points); higher values absorb more incoming damage.
@export var shield_points: int = 0
## Shield decay interval (s); higher values make each decay step less frequent.
@export var shield_decay_interval_s: float = 0.0
## Shield removed per decay interval (points); higher values remove shield faster.
@export var shield_decay_points: int = 0
## Short report-based description for future card detail views.
@export_multiline var description: String = ""

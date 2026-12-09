class_name EnemyData
extends Resource
## Authored identity, combat timing and emotion ability for one ghost enemy.

enum AttackStyle { MELEE, RANGED, GUARD }
enum Ability { SLOW, LUNGE, KNOCKBACK, RETREAT, STEAL_ENERGY, SHARD_FAN, COUNTER_GUARD, TETHER, PULL, REFILL_SLOW }

## Stable identifier used by encounter waves and the Blender model root.
@export var enemy_id: StringName = &""
## Display name shown above the ghost in the world.
@export var display_name: String = ""
## Imported model root name for this emotion ghost.
@export var model_root_name: StringName = &""
## Imported Blender model path; each scene contains one selected ghost variant.
@export_file("*.glb") var model_path: String = ""
## Attack geometry and movement behaviour.
@export var attack_style: AttackStyle = AttackStyle.MELEE
## Ability dispatched when an attack hits or its guard is triggered.
@export var ability: Ability = Ability.SLOW
## Enemy health (health points); higher values require more card hits to defeat.
@export var max_health: float = 90.0
## Damage sent to the player's shield and damage signal (health points); higher values hurt more.
@export var damage: float = 8.0
## Approach or retreat speed (m/s); higher values close distance faster.
@export var move_speed_mps: float = 2.0
## Maximum distance at which the basic attack can connect (m); higher values reach farther.
@export var attack_range_m: float = 2.0
## Preferred distance from the player (m); higher values keep ranged enemies farther away.
@export var preferred_range_m: float = 5.0
## Distance threshold for area or projectile impacts (m); higher values widen the hit area.
@export var attack_radius_m: float = 0.7
## Follow-up range for a two-stage ability such as Desire's slap (m); higher values reach farther.
@export var followup_radius_m: float = 0.0
## Telegraph duration before the attack becomes active (s); higher values give more dodge time.
@export var windup_s: float = 0.7
## Active duration used by multi-frame attacks and persistent tethers (s); higher values extend danger.
@export var active_s: float = 0.18
## Recovery after the attack (s); higher values give the player more punish time.
@export var recovery_s: float = 0.7
## Ability strength; units depend on ability (m/s, m, energy points or speed fraction).
@export var ability_strength: float = 0.0
## Ability duration (s); higher values keep a status effect active longer.
@export var ability_duration_s: float = 0.0
## Guard duration for Pride (s); higher values keep the frontal defense active longer.
@export var guard_duration_s: float = 0.0

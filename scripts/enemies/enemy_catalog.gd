class_name EnemyCatalog
extends RefCounted
## Provides the authored ghost roster in a stable order for encounters and tests.

const ENEMIES: Array[EnemyData] = [
	preload("res://data/enemies/sorrow.tres"),
	preload("res://data/enemies/envy.tres"),
	preload("res://data/enemies/wrath.tres"),
	preload("res://data/enemies/fear.tres"),
	preload("res://data/enemies/greed.tres"),
	preload("res://data/enemies/shame.tres"),
	preload("res://data/enemies/pride.tres"),
	preload("res://data/enemies/loneliness.tres"),
	preload("res://data/enemies/desire.tres"),
	preload("res://data/enemies/numbness.tres"),
]


## Returns all ten emotion ghosts in encounter-design order.
## Returns: the shared authored EnemyData resources.
static func all_enemies() -> Array[EnemyData]:
	return ENEMIES.duplicate()


## Finds one enemy definition by its stable identifier.
## Args:
##   enemy_id: stable roster ID such as &"sorrow".
## Returns: the matching definition, or null when it is unknown.
static func find_by_id(enemy_id: StringName) -> EnemyData:
	for enemy: EnemyData in ENEMIES:
		if enemy.enemy_id == enemy_id:
			return enemy
	return null

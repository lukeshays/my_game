class_name WaveGeneratorConfig
extends Resource
## Every tuning knob of WaveGenerator, in one place (balance pass, T47). To tune
## the game, change the values in this file. To try variations in a test or a
## harder mode, create one, change its fields and pass it to WaveGenerator.new().


## How the generator buys one enemy type.
class EnemyRule:
	extends RefCounted
	## First wave this enemy can appear in. It is guaranteed to appear in it.
	var first_wave: int
	## Chance of being picked for a group, relative to the other candidates.
	var weight: float
	## Usual size of one group. Leftover budget can push a group past the maximum
	## by a few.
	var min_group: int
	var max_group: int
	## Seconds between spawns inside a group, before jitter.
	var interval: float

	func _init(p_first_wave: int, p_weight: float, p_min_group: int, p_max_group: int, p_interval: float) -> void:
		first_wave = p_first_wave
		weight = p_weight
		min_group = p_min_group
		max_group = p_max_group
		interval = p_interval


@export_group("Budget")
## budget(wave) = base + growth * (wave - 1) + acceleration * (wave - 1)^2
@export var base_budget: float = 6.0
@export var budget_growth: float = 4.0
@export var budget_acceleration: float = 0.5

@export_group("Groups")
## Most of a wave's budget one group may use, so no single group is the whole
## wave. A group of min_group is always allowed.
@export_range(0.05, 1.0, 0.05) var max_group_share: float = 0.5
## Spawn intervals vary by up to this fraction either way.
@export_range(0.0, 0.9, 0.05) var interval_jitter: float = 0.15

@export_group("Pauses")
## Seconds before the wave's first enemy.
@export var first_delay: float = 1.0
## Seconds between groups, picked at random in this range.
@export var min_delay: float = 1.5
@export var max_delay: float = 3.0

@export_group("Enemies without a rule")
## First wave for an enemy that has no entry in enemy_rules.
@export var default_first_wave: int = 6
@export var default_weight: float = 1.5
## Budget one full group of such an enemy costs; its group size follows from this.
@export var default_group_budget: int = 15
## Gap between two such enemies on the path, in grid cells. Its spawn interval
## follows from this and its speed.
@export var default_spacing: float = 1.2

## Enemy id -> rule. An enemy missing here still works: see get_rule().
var enemy_rules: Dictionary[StringName, EnemyRule] = {
	#                       first wave, weight, min group, max group, interval
	&"pea_pod": EnemyRule.new(1, 3.0, 4, 12, 0.5),
	&"carrot": EnemyRule.new(3, 2.0, 2, 6, 0.8),
	&"potato": EnemyRule.new(5, 1.5, 1, 4, 2.0),
	&"onion": EnemyRule.new(7, 1.5, 1, 4, 1.5),
}


## Difficulty budget of a wave (the first is 1). Never less than 1.
func get_budget(wave_number: int) -> int:
	var n := float(wave_number - 1)
	return maxi(1, roundi(base_budget + budget_growth * n + budget_acceleration * n * n))


## The rule for this enemy: its entry in enemy_rules, or one worked out from its
## stats and the defaults above.
func get_rule(enemy: EnemyData) -> EnemyRule:
	if enemy_rules.has(enemy.id):
		return enemy_rules[enemy.id]
	var max_group := maxi(1, floori(float(default_group_budget) / enemy.budget_cost))
	return EnemyRule.new(default_first_wave, default_weight,
			maxi(1, floori(max_group / 3.0)), max_group, default_spacing / enemy.speed)

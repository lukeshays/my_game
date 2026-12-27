class_name WaveGenerator
extends RefCounted
## Makes semi-random waves: each wave has a difficulty budget that grows over the
## run, and the generator spends it on groups of random enemies. All the numbers
## are in WaveGeneratorConfig.
##
## Usage:
##   var generator := WaveGenerator.new()
##   var run_seed := WaveGenerator.new_run_seed()      # once per run
##   var next_wave := generator.generate(wave_number, run_seed)
##
## A wave depends only on the run seed, the wave number, the config and the enemy
## list, never on which waves were generated before or on the global randi(). The
## same inputs always give the same wave.
##
## For the run controller (T26): pick the run seed once at the start of a run and
## keep it. Generate the next wave when the build phase starts and keep that
## WaveData: the preview, sabotage cards and spawner should all use that one
## object. Generating it again gives the wave without its sabotage.
##
## For saving (T43): save the run seed, the wave number AND the upcoming wave
## (WaveData.to_dict()). The seed alone loses sabotage, and an update to the game
## that retunes the config or adds an enemy changes what a seed gives. Keep seeds
## within 32 bits, as new_run_seed() does: JSON numbers lose precision past 2^53.
##
## How a wave is bought: keep adding groups, each of a weighted random enemy that
## is unlocked and affordable, avoiding the same enemy twice in a row. When no
## full group is affordable any more, the rest goes on extra cheap enemies.

var config: WaveGeneratorConfig
var _enemies: Array[EnemyData] = []


## Uses the default config and every enemy in EnemyRegistry unless told otherwise.
func _init(p_config: WaveGeneratorConfig = null, enemies: Array[EnemyData] = []) -> void:
	config = p_config if p_config != null else WaveGeneratorConfig.new()
	_enemies = enemies.duplicate() if not enemies.is_empty() else EnemyRegistry.get_all()


## A random seed for a new run. 32 bits, so it survives a JSON save.
static func new_run_seed() -> int:
	return randi()


## Wave `wave_number` (the first is 1) of the run with this seed. The caller owns
## the result and may change it. Works past the last wave of a run too. Returns
## null, with an error, if wave_number is below 1 or no unlocked enemy fits the
## budget (a config mistake).
func generate(wave_number: int, run_seed: int) -> WaveData:
	if wave_number < 1:
		push_error("WaveGenerator.generate: wave_number must be >= 1 (got %d)" % wave_number)
		return null
	var budget := config.get_budget(wave_number)
	var unlocked := get_unlocked_enemies(wave_number)
	var cheapest := _get_cheapest(unlocked)
	if cheapest == null or cheapest.budget_cost > budget:
		push_error("WaveGenerator.generate: no enemy to buy for wave %d" % wave_number)
		return null

	var rng := RandomNumberGenerator.new()
	# Hashing an array mixes well, so neighbouring waves and seeds are unrelated.
	# The text keeps waves unrelated to other systems that use the run seed.
	rng.seed = hash(["wave", run_seed, wave_number])

	var wave := WaveData.new()
	var remaining := budget
	# New enemies go first, so the wave that introduces them always has them.
	for enemy in unlocked:
		if config.get_rule(enemy).first_wave == wave_number and _can_buy_group(enemy, remaining):
			remaining -= _add_group(wave, enemy, budget, remaining, rng)
	while true:
		var enemy := _pick_enemy(unlocked, remaining, wave, rng)
		if enemy == null:
			break
		remaining -= _add_group(wave, enemy, budget, remaining, rng)
	_spend_leftover(wave, cheapest, remaining, rng)
	return wave


## Enemy types that can appear in this wave.
func get_unlocked_enemies(wave_number: int) -> Array[EnemyData]:
	var unlocked: Array[EnemyData] = []
	for enemy in _enemies:
		if config.get_rule(enemy).first_wave <= wave_number:
			unlocked.append(enemy)
	return unlocked


func _get_cheapest(enemies: Array[EnemyData]) -> EnemyData:
	var cheapest: EnemyData = null
	for enemy in enemies:
		if cheapest == null or enemy.budget_cost < cheapest.budget_cost:
			cheapest = enemy
	return cheapest


func _can_buy_group(enemy: EnemyData, remaining: int) -> bool:
	return enemy.budget_cost * config.get_rule(enemy).min_group <= remaining


## Weighted random enemy whose smallest group is affordable, or null if there is
## none. Repeats the previous group's enemy only when nothing else is affordable.
func _pick_enemy(unlocked: Array[EnemyData], remaining: int, wave: WaveData, rng: RandomNumberGenerator) -> EnemyData:
	var previous: EnemyData = null if wave.groups.is_empty() else wave.groups[-1].enemy
	var candidates: Array[EnemyData] = []
	var total_weight := 0.0
	for enemy in unlocked:
		if enemy != previous and _can_buy_group(enemy, remaining):
			candidates.append(enemy)
			total_weight += config.get_rule(enemy).weight
	if candidates.is_empty():
		return previous if previous != null and _can_buy_group(previous, remaining) else null
	var roll := rng.randf() * total_weight
	for enemy in candidates:
		roll -= config.get_rule(enemy).weight
		if roll < 0.0:
			return enemy
	return candidates[-1]


## Adds a group of random size and returns what it cost.
func _add_group(wave: WaveData, enemy: EnemyData, budget: int, remaining: int, rng: RandomNumberGenerator) -> int:
	var rule := config.get_rule(enemy)
	var share_limit := floori(budget * config.max_group_share / enemy.budget_cost)
	var affordable := floori(float(remaining) / enemy.budget_cost)
	var most := maxi(rule.min_group, mini(rule.max_group, mini(share_limit, affordable)))
	return _append_group(wave, enemy, rng.randi_range(rule.min_group, most), rng)


func _append_group(wave: WaveData, enemy: EnemyData, count: int, rng: RandomNumberGenerator) -> int:
	var jitter := rng.randf_range(1.0 - config.interval_jitter, 1.0 + config.interval_jitter)
	var group := WaveGroup.new()
	group.enemy = enemy
	group.count = count
	group.spawn_interval = _round_time(config.get_rule(enemy).interval * jitter)
	if wave.groups.is_empty():
		group.start_delay = config.first_delay
	else:
		group.start_delay = _round_time(rng.randf_range(config.min_delay, config.max_delay))
	wave.groups.append(group)
	return group.get_budget_cost()


## Spends what is left on the cheapest enemy: added to its smallest group, or as
## a new group if it has none.
func _spend_leftover(wave: WaveData, cheapest: EnemyData, remaining: int, rng: RandomNumberGenerator) -> void:
	var extra := floori(float(remaining) / cheapest.budget_cost)
	if extra < 1:
		return
	var smallest: WaveGroup = null
	for group in wave.groups:
		if group.enemy == cheapest and (smallest == null or group.count < smallest.count):
			smallest = group
	if smallest != null:
		smallest.count += extra
	else:
		_append_group(wave, cheapest, extra, rng)


## Rounds to 0.05 s. Dividing gives exactly the float that "0.65" parses to, so a
## wave is identical after a trip through JSON; snappedf() can be off by a hair.
func _round_time(seconds: float) -> float:
	return roundf(seconds * 20.0) / 20.0

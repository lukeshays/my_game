class_name RunController
extends Node
## Owns the state of one run and moves it through its phases (T26):
##
##   start_run() -> BUILD -> WAVE -> REWARD -> BUILD -> ... -> WAVE -> WON
##                    any phase, when lives reach 0 -> LOST
##
## Usage:
##   run.spawner = spawner              # or set it in the scene
##   run.build_started.connect(...)
##   run.start_run()
##   run.end_build_phase()              # "Start Wave" button (T27)
##   run.finish_reward()                # reward picked (T37)
##
## Rules:
## - The upcoming wave is generated once, on entering BUILD, and that object is
##   what the spawner gets. The preview (T25) and sabotage cards (T35) use, and
##   may change, `upcoming_wave` until the build phase ends.
## - Losing the last life ends the run at once: the wave is stopped and its
##   enemies removed. Nothing after that point could change the outcome.
##   wave_finished is not emitted for that wave.
## - Winning the last wave goes straight to WON. A reward card would be useless.
## - Calls that don't fit the current phase push an error, return false and
##   change nothing.
##
## Signals are queued: if a listener moves the run on, the signals of the first
## change still reach every listener before those of the next one. `phase` can
## then already be ahead of the signal, so trust the signal's arguments.

## Every phase change. Comes before build_started, wave_started, run_won and
## run_lost, and after wave_finished.
signal phase_changed(phase: Phase, previous: Phase)
## A new build phase: refill Sugar (T31), draw cards (T30). Not emitted by
## from_dict().
signal build_started(wave_number: int, upcoming_wave: WaveData)
signal wave_started(wave_number: int)
## The wave is over and the run goes on (or is won). `stats` is
## WaveSpawner.get_stats(). Also emitted for a skipped wave.
signal wave_finished(wave_number: int, stats: Dictionary)
signal run_won
signal run_lost

enum Phase {
	NONE,   ## No run started yet.
	BUILD,  ## Playing cards. Ends with end_build_phase().
	WAVE,   ## Enemies are coming.
	REWARD, ## Picking a card. Ends with finish_reward().
	WON,
	LOST,
}

const DEFAULT_TOTAL_WAVES := 10

## Phases that can be saved, and their names in the save.
const SAVED_PHASES: Dictionary[Phase, String] = {
	Phase.BUILD: "build",
	Phase.REWARD: "reward",
}

## Runs the waves. Only needed once end_build_phase() is called.
@export var spawner: WaveSpawner:
	set(value):
		if is_instance_valid(spawner) and spawner.wave_finished.is_connected(_on_spawner_wave_finished):
			spawner.wave_finished.disconnect(_on_spawner_wave_finished)
		spawner = value
		if spawner != null:
			spawner.wave_finished.connect(_on_spawner_wave_finished)

## Waves to survive to win.
@export_range(1, 100, 1, "or_greater") var total_waves: int = DEFAULT_TOTAL_WAVES

## Replace before start_run() to use another config or enemy list.
var generator := WaveGenerator.new()

# Run state. Read only from outside; changes go through the methods below.
var phase := Phase.NONE
var run_seed := 0
## The wave being prepared, fought or just finished: 1..total_waves (0 = no run).
var wave_number := 0
## Replaced by start_run() and from_dict(), so reconnect to it after those.
var lives: Lives
## The wave this build phase leads to. Null outside BUILD.
var upcoming_wave: WaveData
## Ids of the enemy types that the waves started so far have sent, for "new" in the
## preview. A type that sabotage removed before it ever came is still new later.
var seen_enemies: Array[StringName] = []

var _pending_signals: Array[Callable] = []
var _emitting := false


## Starts a new run at wave 1. Works in any phase: a run in progress is dropped.
## Pass `p_lives` to start with something other than the default lives (T39).
func start_run(p_run_seed: int = WaveGenerator.new_run_seed(), p_lives: Lives = null) -> bool:
	if p_lives != null and p_lives.is_game_over():
		push_error("RunController.start_run: no lives left to start with")
		return false
	var wave := generator.generate(1, p_run_seed)
	if wave == null:
		push_error("RunController.start_run: could not generate wave 1")
		return false
	_replace_run(p_run_seed, 1, p_lives if p_lives != null else Lives.new())
	_enter_build(wave)
	return true


## BUILD -> WAVE: starts the upcoming wave. Stays in BUILD if the spawner is
## missing or refuses the wave.
func end_build_phase() -> bool:
	if not _require_phase(Phase.BUILD, "end_build_phase"):
		return false
	if not is_instance_valid(spawner):
		push_error("RunController.end_build_phase: no spawner")
		return false
	var wave := upcoming_wave
	spawner.lives = lives
	if not spawner.start_wave(wave):
		push_error("RunController.end_build_phase: the spawner refused wave %d" % wave_number)
		return false
	if upcoming_wave != wave:
		return false # A listener of the spawner ended or restarted the run.
	upcoming_wave = null
	for enemy in wave.get_enemy_types():
		if not seen_enemies.has(enemy.id):
			seen_enemies.append(enemy.id)
	_set_phase(Phase.WAVE)
	_queue_signal(wave_started.emit.bind(wave_number))
	_emit_pending()
	return true


## REWARD -> BUILD for the next wave. RewardScreen (T37) calls it once the player
## has taken or skipped a card.
func finish_reward() -> bool:
	if not _require_phase(Phase.REWARD, "finish_reward"):
		return false
	var wave := generator.generate(wave_number + 1, run_seed)
	if wave == null:
		push_error("RunController.finish_reward: could not generate wave %d" % (wave_number + 1))
		return false
	wave_number += 1
	_enter_build(wave)
	return true


## Debug (T45): ends the running wave as if it had been beaten. Its remaining
## enemies vanish without costing lives; those that already escaped still count.
## wave_finished gets the counts so far. Skipping the last wave wins the run.
func skip_wave() -> bool:
	if not _require_phase(Phase.WAVE, "skip_wave"):
		return false
	_finish_wave(spawner.stop_wave())
	return true


## The upcoming wave as it is now, sabotage included, or null outside BUILD. A
## snapshot: see WavePreview for when to ask for a new one.
func get_wave_preview() -> WavePreview:
	return WavePreview.new(upcoming_wave, seen_enemies) if upcoming_wave != null else null


## True when to_dict() works: between rounds of a run in progress.
func can_save() -> bool:
	return SAVED_PHASES.has(phase)


## State for saving (T43), JSON-safe. Empty, with an error, unless can_save():
## a running wave can't be saved and a finished run has nothing to resume.
## total_waves is a setting, not run state, so it isn't included.
func to_dict() -> Dictionary:
	if not can_save():
		push_error("RunController.to_dict: can't save during %s" % _phase_name(phase))
		return {}
	return {
		"run_seed": run_seed,
		"wave_number": wave_number,
		"phase": SAVED_PHASES[phase],
		"lives": lives.to_dict(),
		# In REWARD the next wave doesn't exist yet; it follows from the seed.
		"upcoming_wave": upcoming_wave.to_dict() if upcoming_wave != null else {},
		"seen_enemies": seen_enemies.map(func(id: StringName) -> String: return String(id)),
	}


## Resumes a run from to_dict() output, including after a trip through JSON.
## Drops any run in progress. Returns false, with an error and without changing
## anything, if the data is unusable. Not static, because the controller has
## dependencies and listeners.
##
## Emits phase_changed but not build_started: that build phase began before the
## save, so Sugar and the hand should come from the save, not be dealt again.
func from_dict(d: Dictionary) -> bool:
	var problem := _get_save_problem(d)
	if problem != "":
		push_error("RunController.from_dict: " + problem)
		return false
	var saved_phase: Phase = SAVED_PHASES.find_key(d["phase"])
	var wave: WaveData = null
	if saved_phase == Phase.BUILD:
		wave = WaveData.from_dict(d["upcoming_wave"])
		# Sabotage may have emptied the wave, which is fine.
		if wave == null or not (wave.groups.is_empty() or wave.validate().is_empty()):
			push_error("RunController.from_dict: unusable upcoming wave")
			return false
	_replace_run(int(d["run_seed"]), int(d["wave_number"]), Lives.from_dict(d["lives"]))
	for id: String in d["seen_enemies"]:
		seen_enemies.append(StringName(id))
	upcoming_wave = wave
	_set_phase(saved_phase)
	_emit_pending()
	return true


func _get_save_problem(d: Dictionary) -> String:
	if not (_is_number(d.get("run_seed")) and _is_number(d.get("wave_number"))):
		return "run_seed or wave_number is missing"
	if not (d.get("phase") is String and SAVED_PHASES.find_key(d["phase"]) != null):
		return "unknown phase '%s'" % [d.get("phase")]
	# The last wave is never followed by a reward.
	var last := total_waves if d["phase"] == SAVED_PHASES[Phase.BUILD] else total_waves - 1
	if int(d["wave_number"]) < 1 or int(d["wave_number"]) > last:
		return "wave_number %s is out of range" % [d["wave_number"]]
	var saved_lives: Variant = d.get("lives")
	if not (saved_lives is Dictionary and _is_number(saved_lives.get("current"))
			and _is_number(saved_lives.get("max_lives")) and int(saved_lives["current"]) > 0):
		return "no usable lives"
	if not d.get("upcoming_wave") is Dictionary:
		return "upcoming_wave is missing"
	var seen: Variant = d.get("seen_enemies")
	if not (seen is Array and seen.all(func(id: Variant) -> bool: return id is String)):
		return "no usable seen_enemies"
	return ""


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


## Drops the current run, if any, and takes over the new run's state. The caller
## sets the phase.
func _replace_run(p_run_seed: int, p_wave_number: int, p_lives: Lives) -> void:
	# In any phase: the spawner may be in the middle of starting a wave.
	if is_instance_valid(spawner):
		spawner.stop_wave()
	if lives != null:
		lives.game_over.disconnect(_on_game_over)
	lives = p_lives
	lives.game_over.connect(_on_game_over)
	run_seed = p_run_seed
	wave_number = p_wave_number
	seen_enemies = []


func _enter_build(wave: WaveData) -> void:
	upcoming_wave = wave
	_set_phase(Phase.BUILD)
	_queue_signal(build_started.emit.bind(wave_number, wave))
	_emit_pending()


func _finish_wave(stats: Dictionary) -> void:
	_queue_signal(wave_finished.emit.bind(wave_number, stats))
	if wave_number >= total_waves:
		_set_phase(Phase.WON)
		_queue_signal(run_won.emit)
	else:
		_set_phase(Phase.REWARD)
	_emit_pending()


func _on_spawner_wave_finished(stats: Dictionary) -> void:
	# Ignore waves that something else ran on the same spawner.
	if phase == Phase.WAVE:
		_finish_wave(stats)


## Lives normally run out during a wave, but a card or debug tool could take the
## last one in another phase.
func _on_game_over() -> void:
	if phase not in [Phase.BUILD, Phase.WAVE, Phase.REWARD]:
		return
	# Also in BUILD: the spawner may be in the middle of starting the wave.
	if is_instance_valid(spawner):
		spawner.stop_wave()
	upcoming_wave = null
	_set_phase(Phase.LOST)
	_queue_signal(run_lost.emit)
	_emit_pending()


func _require_phase(required: Phase, method: String) -> bool:
	if phase == required:
		return true
	push_error("RunController.%s: only valid in %s (now %s)" % [method, _phase_name(required), _phase_name(phase)])
	return false


static func _phase_name(p: Phase) -> String:
	return Phase.find_key(p)


func _set_phase(new_phase: Phase) -> void:
	var previous := phase
	phase = new_phase
	_queue_signal(phase_changed.emit.bind(new_phase, previous))


func _queue_signal(emission: Callable) -> void:
	_pending_signals.append(emission)


## Emits what is queued. When called from a listener it does nothing: the loop
## that is already running gets to it.
func _emit_pending() -> void:
	if _emitting:
		return
	_emitting = true
	while not _pending_signals.is_empty():
		var emission: Callable = _pending_signals.pop_front()
		emission.call()
	_emitting = false

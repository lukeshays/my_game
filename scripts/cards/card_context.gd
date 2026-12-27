class_name CardContext
extends RefCounted
## Everything a card effect may look at or change. CardPlayer passes it to each
## effect, so effects never have to search the scene tree. Later systems that
## cards act on (the deck for draw cards) get a new field here.

## The run. Its phase decides whether cards can be played at all.
var run: RunController

## The placed towers, and through `placer.map` the grid.
var placer: TowerPlacer

## Pays for cards. Economy cards may add to it.
var sugar: Sugar


func _init(p_run: RunController, p_placer: TowerPlacer, p_sugar: Sugar) -> void:
	assert(p_run != null and p_placer != null and p_sugar != null,
			"CardContext: run, placer and sugar are required")
	run = p_run
	placer = p_placer
	sugar = p_sugar


## The wave this build phase leads to: the very object the spawner will run, so
## changing it changes the wave. Null outside the build phase.
func get_upcoming_wave() -> WaveData:
	return run.upcoming_wave

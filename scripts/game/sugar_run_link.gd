class_name SugarRunLink
extends RefCounted
## Refills Sugar at the start of every build phase of a RunController (T31):
##
##   SugarRunLink.link(sugar, run)        # once per pair; survives new runs
##   run.start_run(run_seed)              # refills
##
## To resume a save, call from_dict() on both, in either order. Nothing is
## refilled then: the Sugar comes from the save.


## The connection keeps the Sugar alive as long as the run controller.
static func link(sugar: Sugar, run: RunController) -> void:
	run.build_started.connect(func(_wave_number: int, _wave: WaveData) -> void:
			sugar.refill())

class_name DeckRunLink
extends RefCounted
## Makes a Deck follow the build phases of a RunController (T30):
##
##   DeckRunLink.link(deck, run)          # once per pair; survives new runs
##   deck.setup(starter_cards, run_seed)  # before start_run(), which draws
##   run.start_run(run_seed)
##
## To resume a save, call from_dict() on both, in either order. Nothing is drawn
## then: the hand comes from the save.


## The connections keep the deck alive as long as the run controller.
static func link(deck: Deck, run: RunController) -> void:
	run.build_started.connect(func(_wave_number: int, _wave: WaveData) -> void:
			deck.start_turn())
	run.phase_changed.connect(func(phase: RunController.Phase, previous: RunController.Phase) -> void:
			# BUILD to BUILD is a restart or a loaded save: the hand is already the
			# new one, so it must not be discarded.
			if previous == RunController.Phase.BUILD and phase != RunController.Phase.BUILD:
				deck.end_turn())

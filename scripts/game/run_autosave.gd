class_name RunAutosave
extends Node
## Keeps the save file of a run up to date (T43). Put it in the run's scene and call
## setup() before the run starts or is restored.
##
## Saves:
## - on entering the build and reward phases,
## - after every played card, so that closing the game can't take a card back, for
##   example to see what a draw card gives,
## - when Android pauses the app or the window loses focus. By then everything should
##   be saved already; this catches changes that didn't come from a card.
## Deletes the save when the run is won or lost.
##
## A running wave can't be saved, so the file keeps the end of the build phase before
## it. Closing the game during a wave therefore replays that same wave, with the same
## towers, sabotage and hand. Cards that were not played yet can still be played.
##
## Saving waits until the end of the frame. The signals come in the middle of a
## change: card_played before the card leaves the hand, for example. By the end of the
## frame the parts fit together, and several changes give one write.

var path := RunSave.PATH

var _context: CardContext
var _character: CharacterData
var _pending := false


## Call once. `character` is whose passive is linked to the run.
func setup(player: CardPlayer, character: CharacterData, p_path: String = RunSave.PATH) -> void:
	assert(_context == null, "RunAutosave.setup: already set up")
	_context = player.context
	_character = character
	path = p_path
	_context.run.phase_changed.connect(_on_phase_changed)
	player.card_played.connect(func(_card: CardData, _target: Variant) -> void: _save_later())


## Saves now, if the run can be saved. Not from a signal of the run: see RunSave.make().
func save_now() -> void:
	_pending = false
	if _context != null and _context.run.can_save():
		RunSave.write(RunSave.make(_context, _character), path)


func _notification(what: int) -> void:
	# At once: a paused app gets no more frames, and may be killed. Notifications come
	# between frames, so nothing is half done.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_now()


func _on_phase_changed(phase: RunController.Phase, _previous: RunController.Phase) -> void:
	match phase:
		RunController.Phase.BUILD, RunController.Phase.REWARD:
			_save_later()
		RunController.Phase.WON, RunController.Phase.LOST:
			RunSave.delete(path)


func _save_later() -> void:
	if not _pending:
		_pending = true
		save_now.call_deferred()

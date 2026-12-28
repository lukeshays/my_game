class_name PassiveRunLink
extends RefCounted
## Makes a character's passive take part in a run (T38):
##
##   SugarRunLink.link(sugar, run)
##   DeckRunLink.link(deck, run)
##   PassiveRunLink.link(character.passive, card_player)   # after those two
##   deck.setup(character.get_starter_cards(), run_seed)
##   run.start_run(run_seed, PassiveRunLink.make_lives(character.passive))
##
## Linking last matters: listeners are called in order, and a passive that gives
## Sugar or draws cards must come after the refill and the new hand.
##
## Link once per set of run objects. The link survives new runs but can't be
## undone, so another character needs new objects (a fresh run scene).
##
## To resume a save, link first, then restore the parts. Sugar and lives come from
## the save; restored towers get their bonuses through on_tower_placed().


## Sets the Sugar per round and connects the hooks. The connections keep the
## passive and the context alive as long as the objects they listen to.
static func link(passive: CharacterPassive, player: CardPlayer) -> void:
	var context := player.context
	context.sugar.per_round = passive.get_sugar_per_round(Sugar.DEFAULT_PER_ROUND)
	context.run.build_started.connect(func(_wave_number: int, _wave: WaveData) -> void:
			passive.on_build_started(context))
	context.run.wave_finished.connect(func(wave_number: int, stats: Dictionary) -> void:
			passive.on_wave_finished(wave_number, stats, context))
	context.placer.tower_placed.connect(func(tower: Tower, _cell: Vector2i) -> void:
			passive.on_tower_placed(tower, context))
	player.card_played.connect(func(card: CardData, target: Variant) -> void:
			passive.on_card_played(card, target, context))


## The lives for a new run, to pass to RunController.start_run().
static func make_lives(passive: CharacterPassive) -> Lives:
	return Lives.new(passive.get_starting_lives(Lives.DEFAULT_STARTING))

class_name CardPlayer
extends RefCounted
## Decides whether a card can be played on a target, and plays it (T29).
##
## Usage, for "tap a card, then tap a target" (T32):
##   var player := CardPlayer.new(CardContext.new(run, placer, sugar, deck))
##   player.check_card(card)             # is it playable at all? if not, why?
##   player.get_valid_targets(card)      # highlight these
##   player.check(card, target).text     # why the tapped target is refused
##   player.play(card, target)
##
## What a target is depends on card.get_target_kind():
##   NONE       null
##   CELL       Vector2i, a grid cell
##   TOWER      Tower, one placed by the context's TowerPlacer
##   NEXT_WAVE  WaveData, the run's upcoming_wave object
## NONE and NEXT_WAVE have at most one valid target, so the UI doesn't have to
## ask for it: use get_valid_targets(card)[0].
##
## This class knows nothing of the hand: it doesn't check that the card is in it
## or take it out. Whoever owns the hand must do that when a card is played, or a
## second tap would play the same card again.

## Emitted once per played card, after its effect was applied. Refresh anything
## that shows towers or the upcoming wave (T25) here.
signal card_played(card: CardData, target: Variant)

enum Reason {
	OK,
	INVALID_CARD,      ## No card, or a card without an effect.
	WRONG_PHASE,       ## Cards are only played in the build phase.
	NOT_ENOUGH_SUGAR,  ## The card costs more than context.sugar has.
	NO_TARGET,         ## Nothing on the map can be targeted. check_card() only.
	WRONG_TARGET_KIND, ## For example a cell for an upgrade card.
	INVALID_TARGET,    ## The right kind, but the effect refuses it.
}


## The answer of check() and check_card(). A Check is always truthy, so test
## is_ok(), or use can_play().
class Check extends RefCounted:
	var reason: Reason
	## Short player-facing text. Empty when OK.
	var text: String

	func _init(p_reason := Reason.OK, p_text := "") -> void:
		reason = p_reason
		text = p_text

	func is_ok() -> bool:
		return reason == Reason.OK


var context: CardContext


func _init(p_context: CardContext) -> void:
	assert(p_context != null, "CardPlayer: context is required")
	context = p_context


## Whether the card can be played on at least one target right now. For greying
## out cards in the hand.
func check_card(card: CardData) -> Check:
	var result := _check_without_target(card)
	if not result.is_ok():
		return result
	var candidates := _get_candidates(card)
	for candidate: Variant in candidates:
		if card.effect.get_target_problem(candidate, context).is_empty():
			return result
	match card.get_target_kind():
		CardEffect.TargetKind.CELL:
			return Check.new(Reason.NO_TARGET, "There's no free place to build")
		CardEffect.TargetKind.TOWER:
			return Check.new(Reason.NO_TARGET, "There's no tower this card can improve")
	# The player had no choice, so the effect's own reason is the clearest.
	return Check.new(Reason.NO_TARGET, card.effect.get_target_problem(candidates[0], context))


## Whether the card can be played on `target` right now, and if not, why.
func check(card: CardData, target: Variant) -> Check:
	var result := _check_without_target(card)
	if not result.is_ok():
		return result
	if not _is_target_kind(target, card.get_target_kind()):
		return Check.new(Reason.WRONG_TARGET_KIND, "That's not a target for this card")
	var problem := card.effect.get_target_problem(target, context)
	if not problem.is_empty():
		return Check.new(Reason.INVALID_TARGET, problem)
	return result


## True if play() would succeed. Use check() to find out why not.
func can_play(card: CardData, target: Variant) -> bool:
	return check(card, target).is_ok()


## Every target for which can_play() is true. Empty if the card can't be played
## at all, for example outside the build phase. For NONE cards it is [null].
func get_valid_targets(card: CardData) -> Array:
	if not _check_without_target(card).is_ok():
		return []
	return _get_candidates(card).filter(func(target: Variant) -> bool:
			return card.effect.get_target_problem(target, context).is_empty())


## Plays the card: applies its effect once, pays for it and emits card_played.
## Returns false and changes nothing if check() rejects it.
func play(card: CardData, target: Variant) -> bool:
	if not can_play(card, target):
		return false
	# Pay first: applying emits signals such as tower_placed, and a listener must
	# not still see the old Sugar. After can_play() the effect can't fail.
	_pay(card)
	card.effect.apply(target, context)
	if card.effect is UpgradeTowerEffect:
		for tower in (card.effect as UpgradeTowerEffect).get_affected_towers(target, context):
			tower.upgrades.append(card.id)
	card_played.emit(card, target)
	return true


# --- Sugar ---

func _can_afford(card: CardData) -> bool:
	return context.sugar.can_afford(card.sugar_cost)


func _pay(card: CardData) -> void:
	context.sugar.spend(card.sugar_cost)


# --- Internal ---

## The checks that don't depend on the target.
func _check_without_target(card: CardData) -> Check:
	if card == null or card.effect == null:
		return Check.new(Reason.INVALID_CARD, "This card can't be played")
	if context.run.phase != RunController.Phase.BUILD:
		return Check.new(Reason.WRONG_PHASE, "Cards can only be played while building")
	if not _can_afford(card):
		return Check.new(Reason.NOT_ENOUGH_SUGAR, "Not enough Sugar")
	return Check.new()


## Everything of the card's target kind, valid or not.
func _get_candidates(card: CardData) -> Array:
	match card.get_target_kind():
		CardEffect.TargetKind.NONE:
			return [null]
		CardEffect.TargetKind.CELL:
			var cells := []
			var grid := context.placer.map.grid
			for y in grid.height:
				for x in grid.width:
					cells.append(Vector2i(x, y))
			return cells
		CardEffect.TargetKind.TOWER:
			return Array(context.placer.get_towers())
		CardEffect.TargetKind.NEXT_WAVE:
			return [context.get_upcoming_wave()]
	return []


func _is_target_kind(target: Variant, kind: CardEffect.TargetKind) -> bool:
	match kind:
		CardEffect.TargetKind.NONE:
			return target == null
		CardEffect.TargetKind.CELL:
			return target is Vector2i
		CardEffect.TargetKind.TOWER:
			# `is` is an error on a freed object, so check that first.
			return is_instance_valid(target) and target is Tower
		CardEffect.TargetKind.NEXT_WAVE:
			return is_instance_valid(target) and target is WaveData
	return false

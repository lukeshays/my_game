@abstract
class_name CardEffect
extends Resource
## What a card does when it is played. Each kind of effect is a subclass that
## holds only the numbers; one is embedded in each CardData.
##
## CardPlayer calls get_target_problem() and apply(). An effect may only touch
## the game through the CardContext it is given. Effects are shared by every copy
## of a card, so never change one at runtime.
##
## Every method is abstract, even where a default seems handy: a new effect that
## forgot one would otherwise accept any target or silently do nothing.

## What the player must pick, or what is affected, when the card is played.
## Fixed per effect class, so it is never saved in a .tres file.
enum TargetKind {
	## Nothing to pick (later: economy cards).
	NONE,
	## An empty buildable cell.
	CELL,
	## One placed tower.
	TOWER,
	## The coming wave. There is only one, so the player doesn't pick it.
	NEXT_WAVE,
}


@abstract func get_target_kind() -> TargetKind


## Why the card can't be played on `target`, as short player-facing text. Empty
## means it can. CardPlayer has already checked that `target` is of the right kind
## (see CardPlayer for the types). Refuse targets on which the card would do
## nothing, so the player can't waste it. Must not change anything.
@abstract func get_target_problem(target: Variant, context: CardContext) -> String


## Does what the card says, once. Only called with a target for which
## get_target_problem() is empty, so it can't fail. Never change shared resources
## (this effect, TowerData, EnemyData).
@abstract func apply(target: Variant, context: CardContext) -> void


## Values for the {placeholders} in CardData.description, already formatted for
## the player. Each subclass lists its names.
@abstract func get_text_values() -> Dictionary[String, String]


## Problems with this effect, as human-readable strings. Empty means valid.
@abstract func validate() -> PackedStringArray


## A multiplier as a signed percentage: 1.5 gives "+50%", 0.8 gives "-20%".
static func format_percent(multiplier: float) -> String:
	return "%+d%%" % roundi((multiplier - 1.0) * 100.0)


## A stat for the player, without needless decimals: "4", "2.5", "0.25".
static func format_number(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0")

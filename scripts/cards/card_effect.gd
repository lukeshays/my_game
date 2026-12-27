@abstract
class_name CardEffect
extends Resource
## What a card does when it is played. Each kind of effect is a subclass that
## holds only the numbers; one is embedded in each CardData.
##
## Applying effects is T29's job: there is deliberately no apply() here yet, so
## T29 can choose what it receives. Effects are shared by every copy of a card,
## so never change one at runtime.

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

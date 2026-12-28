class_name GainSugarEffect
extends CardEffect
## Gives Sugar to spend in this build phase (economy cards). It can go above what
## a round gives; whatever is left is lost at the next refill, as always.
##
## Such a card should exhaust or cost at least as much as it gives, or it would be
## free Sugar every time it is drawn.
##
## Description placeholders: {sugar}.

@export_range(1, 10) var amount: int = 1


func get_target_kind() -> TargetKind:
	return TargetKind.NONE


func get_target_problem(_target: Variant, _context: CardContext) -> String:
	return ""


func apply(_target: Variant, context: CardContext) -> void:
	context.sugar.gain(amount)


func get_text_values() -> Dictionary[String, String]:
	return {"sugar": str(amount)}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if amount < 1:
		problems.append("amount must be >= 1 (got %d)" % amount)
	return problems

class_name DrawCardsEffect
extends CardEffect
## Draws cards into the hand (economy cards). Needs CardContext.deck.
##
## Draws fewer if the draw and discard piles run out or the hand fills up. If it
## couldn't draw any, the card can't be played. The played card is still in the
## hand while drawing, so it can't be drawn again and counts towards the hand size.
##
## Description placeholders: {cards}.

@export_range(1, 10) var count: int = 1


func get_target_kind() -> TargetKind:
	return TargetKind.NONE


func get_target_problem(_target: Variant, context: CardContext) -> String:
	var deck := context.deck
	if deck == null or (deck.draw_pile.is_empty() and deck.discard_pile.is_empty()):
		return "There are no cards left to draw"
	if deck.hand.size() >= Deck.MAX_HAND_SIZE:
		return "Your hand is full"
	return ""


func apply(_target: Variant, context: CardContext) -> void:
	context.deck.draw(count)


func get_text_values() -> Dictionary[String, String]:
	return {"cards": str(count)}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if count < 1:
		problems.append("count must be >= 1 (got %d)" % count)
	return problems

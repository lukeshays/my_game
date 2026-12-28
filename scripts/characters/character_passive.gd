@abstract
class_name CharacterPassive
extends Resource
## The passive ability of a character. Each ability is a subclass that holds its
## numbers and overrides the hooks it needs; one is embedded in each CharacterData.
##
## The hooks do nothing by default, unlike the methods of CardEffect: a passive
## normally uses one or two of them, so leaving one out is not a mistake.
##
## There are two kinds:
## - get_*() change a number the run starts with. They only return a value.
## - on_*() react to something in the run. PassiveRunLink calls them. They may only
##   touch the game through the CardContext, which has the run (with its lives and
##   upcoming wave), the towers, the Sugar and the deck.
##
## A passive is shared by every run and is not saved. Never store anything in it at
## runtime: work it out from the context (wave number, placed towers), or it would
## leak into the next run and be lost when a save is resumed.


## What the ability does, for the player. Build it from the numbers of the
## subclass, so the text can't disagree with them.
@abstract func get_text() -> String


## Lives a new run starts with. Must stay above 0. Whoever starts the run asks for
## it, see PassiveRunLink.
func get_starting_lives(base: int) -> int:
	return base


## Sugar that every build phase starts with.
func get_sugar_per_round(base: int) -> int:
	return base


## A build phase started: Sugar is refilled and the hand is drawn, so extra Sugar
## or cards can be added. For something once per run, check that
## context.run.wave_number is 1. Not called when a save is resumed.
func on_build_started(_context: CardContext) -> void:
	pass


## The player played a card: it is paid for and its effect is applied. `target` is
## as in CardPlayer. The card itself may still be in the hand.
func on_card_played(_card: CardData, _target: Variant, _context: CardContext) -> void:
	pass


## A tower appeared on the map, also when a save is resumed. Saves don't contain
## tower stats, so bonuses to `tower` belong here. Only multiply its stats: a
## resumed tower already has its upgrades by now, a new one gets them later, and
## both must end up the same.
##
## Don't read context.run, .sugar or .deck here: when a save is resumed, they are only
## restored after the towers.
##
## Rewards such as Sugar don't belong here, because resuming would give them again.
## Use on_card_played() for those.
func on_tower_placed(_tower: Tower, _context: CardContext) -> void:
	pass


## A wave was survived. `stats` is as in RunController.wave_finished. Also called
## for the last wave, but not for the one in which the run is lost.
func on_wave_finished(_wave_number: int, _stats: Dictionary, _context: CardContext) -> void:
	pass


## Problems with this passive, as human-readable strings. Empty means valid.
func validate() -> PackedStringArray:
	return PackedStringArray()

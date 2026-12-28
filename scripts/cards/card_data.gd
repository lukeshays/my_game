class_name CardData
extends Resource
## Definition of one card: its cost, type, rarity, rules text and effect.
##
## One .tres per card, under res://data/cards/, listed in CardRegistry. This is
## pure data, shared by every copy of the card in a deck, so never change it at
## runtime. Decks are saved as lists of card ids; use CardRegistry to turn an id
## back into its CardData.

## Values are saved in .tres files as numbers: add new types at the end (later:
## SPELL), never reorder or remove one.
enum Type {
	## Places a new tower (PlaceTowerEffect).
	TOWER,
	## Boosts a placed tower (UpgradeTowerEffect).
	UPGRADE,
	## Weakens the next wave (SabotageWaveEffect).
	SABOTAGE,
	## Gives Sugar or draws cards (GainSugarEffect, DrawCardsEffect).
	ECONOMY,
}

## Saved as numbers too: only add at the end.
enum Rarity {
	COMMON,
	UNCOMMON,
	RARE,
}

## Placeholder look of each type until real art exists.
const TYPE_COLORS: Dictionary[Type, Color] = {
	Type.TOWER: Color(0.95, 0.45, 0.65),
	Type.UPGRADE: Color(0.98, 0.75, 0.25),
	Type.SABOTAGE: Color(0.6, 0.45, 0.85),
	Type.ECONOMY: Color(0.35, 0.78, 0.62),
}
const TYPE_LETTERS: Dictionary[Type, String] = {
	Type.TOWER: "T",
	Type.UPGRADE: "U",
	Type.SABOTAGE: "S",
	Type.ECONOMY: "E",
}

## Stable key used by decks and saves to refer to this card (for example
## &"sour_coating"). Keep it unique and don't rename it once used.
@export var id: StringName = &""

## Name shown to the player.
@export var display_name: String = ""

## Rules text, as a template: {placeholders} are filled in from the effect, so
## the text can't disagree with the numbers. Each effect class lists its
## placeholders. Show get_rules_text() to the player, not this.
@export_multiline var description: String = ""

## Sugar needed to play the card. 0 is allowed.
@export_range(0, 10, 1, "or_greater") var sugar_cost: int = 1

@export var type: Type = Type.TOWER

@export var rarity: Rarity = Rarity.COMMON

## If true, the card goes to the exhaust pile when played instead of the discard
## pile, so it is not drawn again (T30).
@export var exhausts: bool = false

## What the card does. Its class must fit `type`.
@export var effect: CardEffect


## The rules text to show on the card, with the effect's values filled in.
func get_rules_text() -> String:
	if effect == null:
		return description
	return description.format(effect.get_text_values())


## What the card must be played on.
func get_target_kind() -> CardEffect.TargetKind:
	return effect.get_target_kind() if effect != null else CardEffect.TargetKind.NONE


## Placeholder card colour.
func get_color() -> Color:
	return TYPE_COLORS.get(type, Color.GRAY)


## Placeholder icon.
func get_icon_letter() -> String:
	return TYPE_LETTERS.get(type, "?")


## Problems with this definition, as human-readable strings. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("id is empty")
	if display_name.is_empty():
		problems.append("display_name is empty")
	if description.is_empty():
		problems.append("description is empty")
	if sugar_cost < 0:
		problems.append("sugar_cost must be >= 0 (got %d)" % sugar_cost)
	if not Rarity.values().has(rarity):
		problems.append("unknown rarity %d" % rarity)
	if not Type.values().has(type):
		problems.append("unknown type %d" % type)
	if effect == null:
		problems.append("effect is not set")
		return problems
	if Type.values().has(type) and not _effect_fits_type():
		problems.append("effect doesn't fit type %s" % Type.find_key(type))
	for p in effect.validate():
		problems.append("effect: %s" % p)
	var text := get_rules_text()
	if text.contains("{") or text.contains("}"):
		problems.append("description has a placeholder the effect doesn't fill: %s" % text)
	return problems


func _effect_fits_type() -> bool:
	match type:
		Type.TOWER:
			return effect is PlaceTowerEffect
		Type.UPGRADE:
			return effect is UpgradeTowerEffect
		Type.SABOTAGE:
			return effect is SabotageWaveEffect
		Type.ECONOMY:
			return effect is GainSugarEffect or effect is DrawCardsEffect
	return false

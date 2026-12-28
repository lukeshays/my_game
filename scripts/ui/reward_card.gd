class_name RewardCard
extends Button
## One big card on the reward screen (T37), with everything the player needs to
## choose: cost, type, rarity, name, rules text and a marker if it exhausts.
##
## CardView is the small version for the hand, without rules text or rarity. Like
## it, this is a Button so that one finger tap gives one `pressed`.

const CORNER_RADIUS := 24
const DIMMED := Color(0.78, 0.74, 0.8)
const RARITY_COLORS: Dictionary[CardData.Rarity, Color] = {
	CardData.Rarity.COMMON: Color("e4dfe8"),
	CardData.Rarity.UNCOMMON: Color("8fd3ff"),
	CardData.Rarity.RARE: Color("ffd24a"),
}

var card: CardData

@onready var _cost: Label = $Cost
@onready var _type: Label = $Type
@onready var _name: Label = $Name
@onready var _rarity: Label = $Rarity
@onready var _rules: Label = $Rules
@onready var _exhausts: Label = $Exhausts


## Call before adding it to the tree.
func setup(p_card: CardData) -> void:
	card = p_card


func _ready() -> void:
	_cost.text = str(card.sugar_cost)
	_type.text = String(CardData.Type.find_key(card.type)).capitalize()
	_name.text = card.display_name
	_rarity.text = String(CardData.Rarity.find_key(card.rarity)).capitalize()
	_rarity.add_theme_color_override("font_color", RARITY_COLORS[card.rarity])
	_rules.text = card.get_rules_text()
	_exhausts.visible = card.exhausts
	update_state(false, false)


## `dimmed`: another card is selected.
func update_state(selected: bool, dimmed: bool) -> void:
	modulate = DIMMED if dimmed else Color.WHITE
	var box := StyleBoxFlat.new()
	box.bg_color = card.get_color()
	box.set_corner_radius_all(CORNER_RADIUS)
	box.set_border_width_all(12 if selected else 6)
	box.border_color = CardView.SELECTED_BORDER if selected else CardView.BORDER
	var pressed_box: StyleBoxFlat = box.duplicate()
	pressed_box.bg_color = box.bg_color.darkened(0.15)
	for state: String in ["normal", "hover"]:
		add_theme_stylebox_override(state, box)
	for state: String in ["pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, pressed_box)

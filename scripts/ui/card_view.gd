class_name CardView
extends Button
## One card in the hand (T32), with a placeholder look: name, Sugar cost, type
## and a marker if it exhausts. HandView creates, places and updates it. The cost
## and the name are at the top, because that is all a folded hand shows (T48, T49).
##
## It is a Button because those react to the mouse and to the mouse events Godot
## emulates from touch, but not to the touch events themselves. So one finger tap
## gives one `pressed`, and nothing under the card gets the tap.

const CORNER_RADIUS := 14
const DIMMED := Color(0.5, 0.45, 0.55, 0.75)
const SELECTED_BORDER := Color("fff7b0")
const BORDER := Color("1e1024")
## Below this width the name needs the smaller font to fit beside the cost.
const NARROW_WIDTH := 220.0
const NAME_FONT_SIZE := 22
const NAME_FONT_SIZE_NARROW := 17

var card: CardInstance

@onready var _cost: Label = $Cost
@onready var _type: Label = $Type
@onready var _name: Label = $Name
@onready var _exhausts: Label = $Exhausts


## Call before adding it to the tree.
func setup(p_card: CardInstance) -> void:
	card = p_card


func _ready() -> void:
	_cost.text = str(card.data.sugar_cost)
	_type.text = String(CardData.Type.find_key(card.data.type)).capitalize()
	_name.text = card.data.display_name
	_exhausts.visible = card.data.exhausts
	resized.connect(_update_name_font)
	_update_name_font()
	update_state(false, true)


func update_state(selected: bool, playable: bool) -> void:
	modulate = Color.WHITE if playable else DIMMED
	var box := StyleBoxFlat.new()
	box.bg_color = card.data.get_color()
	box.set_corner_radius_all(CORNER_RADIUS)
	box.set_border_width_all(8 if selected else 4)
	box.border_color = SELECTED_BORDER if selected else BORDER
	var pressed_box: StyleBoxFlat = box.duplicate()
	pressed_box.bg_color = box.bg_color.darkened(0.15)
	for state: String in ["normal", "hover"]:
		add_theme_stylebox_override(state, box)
	for state: String in ["pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, pressed_box)


func _update_name_font() -> void:
	_name.add_theme_font_size_override("font_size",
			NAME_FONT_SIZE_NARROW if size.x < NARROW_WIDTH else NAME_FONT_SIZE)

class_name WavePreviewRow
extends VBoxContainer
## One enemy type in the next-wave preview (T41): colour, name and count, a NEW
## badge, and what it splits into, if anything.

@onready var _main: HBoxContainer = $Main
@onready var _swatch: ColorRect = $Main/Swatch/Fill
@onready var _name: Label = $Main/Name
@onready var _count: Label = $Main/Count
@onready var _extra: HBoxContainer = $Extra
@onready var _new_badge: Label = $Extra/NewBadge
@onready var _split_note: Label = $Extra/SplitNote


## Call once, after adding it to the tree. The badge goes beside the name if
## `wide`, else on the line below.
func show_entry(entry: WavePreview.Entry, wide: bool) -> void:
	if wide:
		_new_badge.reparent(_main, false)
		_main.move_child(_new_badge, _count.get_index())
		_new_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_swatch.color = entry.enemy.color
	_name.text = entry.enemy.display_name
	_count.text = "x%d" % entry.count
	_new_badge.visible = entry.is_new
	_split_note.text = entry.get_split_note()
	_split_note.visible = _split_note.text != ""
	_extra.visible = _split_note.visible or (entry.is_new and not wide)

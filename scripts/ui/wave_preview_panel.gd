class_name WavePreviewPanel
extends PanelContainer
## The part of the HUD about the enemies (T41): what the next wave brings, or how
## many enemies are left. It only shows what it is given; Hud decides when.

const RowScene := preload("res://scenes/ui/wave_preview_row.tscn")

## Set when there is room for the NEW badge beside the name, which makes the rows
## less high. Applies from the next show_preview().
var wide := false

@onready var _title: Label = $Content/Title
@onready var _count: Label = $Content/Count
@onready var _rows: VBoxContainer = $Content/Rows
@onready var _totals: Label = $Content/Totals
@onready var _sabotage: Label = $Content/Sabotage


func show_preview(preview: WavePreview) -> void:
	_title.text = "Next wave"
	_count.hide()
	_clear_rows()
	for entry in preview.entries:
		var row: WavePreviewRow = RowScene.instantiate()
		_rows.add_child(row)
		row.show_entry(entry, wide)
	_rows.visible = not preview.entries.is_empty()
	_totals.text = get_totals_text(preview)
	_totals.show()
	_sabotage.text = get_sabotage_text(preview)
	_sabotage.visible = _sabotage.text != ""


func show_enemies_left(count: int) -> void:
	_title.text = "Enemies left"
	_count.text = str(count)
	_count.show()
	_clear_rows()
	_rows.hide()
	_totals.hide()
	_sabotage.hide()


static func get_totals_text(preview: WavePreview) -> String:
	if preview.entries.is_empty():
		return "No enemies"
	return "%d %s\n%d health\n%d %s at risk" % [
			preview.enemy_count, "enemy" if preview.enemy_count == 1 else "enemies",
			roundi(preview.total_health),
			preview.lives_at_risk, "life" if preview.lives_at_risk == 1 else "lives"]


## One line per changed stat, such as "-30% speed (min)". Empty without sabotage.
static func get_sabotage_text(preview: WavePreview) -> String:
	var lines := PackedStringArray()
	if not is_equal_approx(preview.health_multiplier, 1.0):
		lines.append("%+d%% health" % roundi((preview.health_multiplier - 1.0) * 100.0))
	if not is_equal_approx(preview.speed_multiplier, 1.0):
		lines.append("%+d%% speed%s" % [roundi((preview.speed_multiplier - 1.0) * 100.0),
				" (min)" if preview.is_at_speed_floor else ""])
	return "\n".join(lines)


func _clear_rows() -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()

class_name RunSave
extends RefCounted
## Saves a whole run as one dictionary, and to a file (T43). All functions are
## static; don't instance this. RunAutosave decides when to save.
##
## To resume on launch, with new run objects:
##   var saved := RunSave.read()                       # {} if there is nothing usable
##   var character := RunSave.get_character(saved)     # null for {}
##   SugarRunLink.link(...), DeckRunLink.link(...)
##   PassiveRunLink.link(character.passive, player)    # before restoring
##   reward_screen.character = character               # before restoring
##   RunSave.restore(saved, player.context, character) # false: start a new run
##
## The parts are saved together, because each is only right next to the others: a
## deck that has the reward card belongs to a run that is past the reward.
##
## Not saved, because it follows from what is: the reward offer, tower stats, and the
## waves after the upcoming one. An update of the game can therefore change them.

const PATH := "user://run_save.json"

## Raise this when older saves can no longer be read. They are then refused.
const FORMAT_VERSION := 1

const _TEMP_SUFFIX := ".tmp"
## The parts of a save, and the type each must have.
const _PARTS: Dictionary[String, int] = {
	"run": TYPE_DICTIONARY,
	"deck": TYPE_DICTIONARY,
	"sugar": TYPE_DICTIONARY,
	"towers": TYPE_ARRAY,
}


# --- The run as a dictionary ---

## The run as it is now, JSON-safe. Empty, with an error, unless run.can_save().
##
## Don't call this from a signal of the run, deck or cards: at that moment a card can
## be paid for but still in the hand, or a reward taken but the phase not changed.
static func make(context: CardContext, character: CharacterData) -> Dictionary:
	var run := context.run.to_dict()
	if run.is_empty():
		return {}
	return {
		"version": FORMAT_VERSION,
		"character": String(character.id),
		"map": _get_map_id(context),
		"run": run,
		"deck": context.deck.to_dict(),
		"sugar": context.sugar.to_dict(),
		"towers": context.placer.get_placements(),
	}


## Replaces the run in `context` by the saved one. Link everything first, including
## the passive of `character`, which must be the one from the save.
##
## Returns false, with an error and without changing anything, if any part is
## unusable.
static func restore(saved: Dictionary, context: CardContext, character: CharacterData) -> bool:
	var problem := get_problem(saved)
	if problem.is_empty() and saved["character"] != String(character.id):
		problem = "it is for character '%s', not '%s'" % [saved["character"], character.id]
	if problem.is_empty() and saved.get("map") != _get_map_id(context):
		problem = "it is for map '%s'" % [saved.get("map")]
	if not problem.is_empty():
		push_error("RunSave.restore: " + problem)
		return false
	# Try each part on a throwaway object first, so that a bad one is found before
	# anything changes. These report their own errors.
	if not (Sugar.new().from_dict(saved["sugar"]) and Deck.new().from_dict(saved["deck"])
			and _is_run_usable(saved["run"], context.run.total_waves)):
		return false
	# The towers change nothing if they are refused, so they can go first.
	if not context.placer.restore_placements(saved["towers"]):
		return false
	context.sugar.from_dict(saved["sugar"])
	context.deck.from_dict(saved["deck"])
	# Last, because the UI refreshes on its phase_changed and must see all the rest.
	return context.run.from_dict(saved["run"])


## Why this can't be a save of this version of the game, or "". Doesn't look inside
## the parts: only restore() does.
static func get_problem(saved: Variant) -> String:
	if not saved is Dictionary:
		return "not a dictionary"
	var version: Variant = saved.get("version")
	# JSON turns ints into floats.
	if not (version is int or version is float):
		return "no version"
	if version != FORMAT_VERSION:
		return "version %s, expected %d" % [version, FORMAT_VERSION]
	var id: Variant = saved.get("character")
	if not (id is String and CharacterRegistry.has_id(id)):
		return "unknown character '%s'" % [id]
	for part in _PARTS:
		if typeof(saved.get(part)) != _PARTS[part]:
			return "%s is missing" % part
	return ""


## Whose run it is, or null if `saved` is empty or names no known character.
static func get_character(saved: Dictionary) -> CharacterData:
	var id: Variant = saved.get("character")
	return CharacterRegistry.get_character(id) if id is String else null


# --- The file ---

## Replaces the save file. Returns false, with an error, if that failed.
##
## Writes another file first and then renames it, so a crash halfway leaves the old
## save intact.
static func write(saved: Dictionary, path: String = PATH) -> bool:
	var temp := path + _TEMP_SUFFIX
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_error("RunSave.write: can't open %s: %s" % [temp, error_string(FileAccess.get_open_error())])
		return false
	# Full precision, or a sabotaged wave could come back slightly different.
	var stored := file.store_string(JSON.stringify(saved, "\t", true, true))
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK:
		push_error("RunSave.write: can't write %s: %s" % [temp, error_string(error)])
		return false
	error = DirAccess.rename_absolute(temp, path)
	if error != OK:
		push_error("RunSave.write: can't replace %s: %s" % [path, error_string(error)])
		return false
	return true


## The saved run, or {} if there is none. A file that can't be used counts as none,
## with a warning.
static func read(path: String = PATH) -> Dictionary:
	# On Windows a rename deletes the old file first. After a crash right between the
	# two, the save is only in the temporary file.
	for file_path: String in [path, path + _TEMP_SUFFIX]:
		if not FileAccess.file_exists(file_path):
			continue
		var json := JSON.new()
		var problem := "not valid JSON"
		if json.parse(FileAccess.get_file_as_string(file_path)) == OK:
			problem = get_problem(json.data)
		if problem.is_empty():
			return json.data
		push_warning("RunSave.read: ignoring %s: %s" % [file_path, problem])
	return {}


## Removes the save file, if there is one.
static func delete(path: String = PATH) -> void:
	# The temporary file first: read() would use it if it were the only one left.
	for file_path: String in [path + _TEMP_SUFFIX, path]:
		if FileAccess.file_exists(file_path):
			var error := DirAccess.remove_absolute(file_path)
			if error != OK:
				push_error("RunSave.delete: can't delete %s: %s" % [file_path, error_string(error)])


static func _is_run_usable(run: Dictionary, total_waves: int) -> bool:
	var probe := RunController.new()
	probe.total_waves = total_waves
	var usable := probe.from_dict(run)
	probe.free()
	return usable


static func _get_map_id(context: CardContext) -> String:
	var data := context.placer.map.map_data
	return String(data.id) if data != null else ""

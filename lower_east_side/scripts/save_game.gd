extends RefCounted
## Reads and writes the saved run (user://save.json). A missing, corrupt or
## out-of-date file reads as {} so the game simply starts a new run.

const MapData := preload("res://scripts/map_data.gd")
const PATH := "user://save.json"
const VERSION := 1

static var path := PATH  # tests point this at a scratch file

static func write(data: Dictionary) -> bool:
	var d := data.duplicate()
	d["version"] = VERSION
	return MapData.save_atomic(path, JSON.stringify(d, "\t"))

static func read() -> Dictionary:
	# A crash between deleting the old save and renaming the new one into place
	# leaves only the finished temp file; use it.
	var file := path if FileAccess.file_exists(path) else path + ".tmp"
	if not FileAccess.file_exists(file):
		return {}
	var json := JSON.new()  # parse() fails quietly, unlike JSON.parse_string()
	if json.parse(FileAccess.get_file_as_string(file)) != OK:
		push_warning("Ignoring a corrupt save in %s" % file)
		return {}
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY or data.get("version") != float(VERSION):
		push_warning("Ignoring a save in %s that this version can't read" % path)
		return {}
	return data

static func erase() -> void:
	for file in [path, path + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)

## Reads a whole number from loaded JSON (numbers come back as floats).
static func num(d: Dictionary, key: String, fallback := 0) -> int:
	var v = d.get(key)
	return int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else fallback

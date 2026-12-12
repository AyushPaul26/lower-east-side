extends RefCounted
## Player settings and the best goal time, kept in user://settings.cfg. Use the static functions:
##   Settings.get_value("mouse_sensitivity"), Settings.set_value("invert_y", true)
## Values are loaded on first use and saved on every change.

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"mouse_sensitivity": 0.003,
	"invert_y": false,
	"volume": 1.0,
	"card_assist": false,  # slower needle and wider zone in the card game
}

static var path := PATH  # tests point this at a scratch file
static var _values := {}

static func get_value(key: String) -> Variant:
	if _values.is_empty():
		load_file()
	return _values.get(key, DEFAULTS.get(key))

static func set_value(key: String, value: Variant) -> void:
	if _values.is_empty():
		load_file()
	_values[key] = value
	apply()
	save_file()

## Reads the file. Missing or wrong-typed values fall back to the defaults.
static func load_file() -> void:
	_values = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		for key in DEFAULTS:
			var v = cf.get_value("settings", key, DEFAULTS[key])
			var want := typeof(DEFAULTS[key])
			if want == TYPE_FLOAT and typeof(v) == TYPE_INT:
				v = float(v)
			if typeof(v) == want:
				_values[key] = v
	apply()

static func save_file() -> void:
	var cf := ConfigFile.new()
	cf.load(path)  # keep any other sections in the file
	for key in _values:
		cf.set_value("settings", key, _values[key])
	cf.save(path)

## Fastest goal time in seconds, or 0 if the goal was never reached. Kept in the
## same file, in its own [records] section.
static func best_time() -> float:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return 0.0
	var v = cf.get_value("records", "best_time", 0.0)
	return float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 0.0

static func set_best_time(secs: float) -> void:
	var cf := ConfigFile.new()
	cf.load(path)
	cf.set_value("records", "best_time", secs)
	cf.save(path)

## Pushes the settings that are not read on demand (volume) into the engine.
static func apply() -> void:
	var v: float = clampf(_values.get("volume", 1.0), 0.0, 1.0)
	AudioServer.set_bus_mute(0, v <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))

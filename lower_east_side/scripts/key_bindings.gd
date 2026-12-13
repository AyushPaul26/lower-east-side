extends RefCounted
## Keyboard bindings the player can change in the pause menu. They are saved in
## the [keys] section of settings.cfg and pushed into the InputMap at startup.
## Only keyboard keys are rebound; controller buttons stay as they are.

const Settings := preload("res://scripts/settings.gd")

## Rebindable actions, in the order the pause menu lists them.
const ACTIONS := ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "interact"]
const NAMES := {"move_forward": "Forward", "move_back": "Back", "move_left": "Left", "move_right": "Right",
	"sprint": "Sprint", "jump": "Jump", "interact": "Use"}
## Physical keys, as project.godot binds them.
const DEFAULTS := {"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"sprint": KEY_SHIFT, "jump": KEY_SPACE, "interact": KEY_E}
## Keys the game uses for itself: Esc pauses, F11 is fullscreen.
const RESERVED := [KEY_ESCAPE, KEY_F11]

## The physical key bound to an action, or 0 if it has none.
static func key_for(action: String) -> int:
	if not InputMap.has_action(action):
		return 0
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return e.physical_keycode if e.physical_keycode != 0 else e.keycode
	return 0

## What the player sees for an action's key, in their keyboard layout (Z for the
## W key on AZERTY).
static func key_name(action: String) -> String:
	var key := key_for(action)
	if key == 0:
		return "?"
	var shown := key
	if DisplayServer.get_name() != "headless":
		var label := DisplayServer.keyboard_get_label_from_physical(key)
		if label != 0:
			shown = label
	return OS.get_keycode_string(shown)

## True if the key can be bound to an action.
static func can_bind(key: int) -> bool:
	return key != 0 and not key in RESERVED

## Binds a key to an action and saves it. An action that already had the key
## takes this action's old key, so no key does two things and none is lost.
static func bind(action: String, key: int) -> bool:
	if not action in ACTIONS or not can_bind(key):
		return false
	var old := key_for(action)
	for other in ACTIONS:
		if other != action and key_for(other) == key:
			_set_key(other, old)
	_set_key(action, key)
	save()
	return true

## Puts every action back on its default key and saves.
static func reset() -> void:
	for action in ACTIONS:
		_set_key(action, DEFAULTS[action])
	save()

static func save() -> void:
	var keys := {}
	for action in ACTIONS:
		keys[action] = key_for(action)
	Settings.set_section("keys", keys)

## Applies the saved bindings. A saved set with a bad, reserved or repeated key is
## ignored as a whole, so a damaged file can't leave two actions on one key.
static func apply_saved() -> void:
	var saved := Settings.section("keys")
	var chosen := {}
	for action in ACTIONS:
		var key = saved.get(action, DEFAULTS[action])
		if typeof(key) != TYPE_INT or not can_bind(key) or key in chosen.values():
			chosen = DEFAULTS.duplicate()
			break
		chosen[action] = key
	for action in ACTIONS:
		_set_key(action, chosen[action])

## Replaces the action's keyboard events with one key, keeping controller events.
static func _set_key(action: String, key: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	if key != 0:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)

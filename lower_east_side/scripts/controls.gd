extends RefCounted
## Which input device the player is using right now, so prompts can name the right
## button: E on the keyboard, X on a controller. hud.gd feeds it every input event.

const STICK_DEADZONE := 0.5  # a resting or drifting stick doesn't count as switching

static var using_pad := false

## Updates the device from one input event. Returns true if it changed.
static func note(event: InputEvent) -> bool:
	var pad := using_pad
	if event is InputEventJoypadButton and event.pressed:
		pad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > STICK_DEADZONE:
		pad = true
	elif (event is InputEventKey and event.pressed) or event is InputEventMouseButton \
			or (event is InputEventMouseMotion and event.relative.length() > 2.0):
		pad = false
	var changed := pad != using_pad
	using_pad = pad
	return changed

## The button for "use", as the prompts show it.
static func use_key() -> String:
	return "X" if using_pad else "E"

## One line of controls for the device in use.
static func hint() -> String:
	if using_pad:
		return "Left stick move, click it to sprint, A jump, X use, right stick look, Start pause and settings"
	return "WASD move, Shift sprint, Space jump, E use, mouse look, Esc pause and settings"

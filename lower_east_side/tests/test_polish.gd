extends RefCounted
## Polish pass: debug runs that don't pause on focus loss.

const GROUP := "polish"

static func run(t: SceneTree) -> void:
	_debug_runs_keep_focus(t)
	t._finished.append(GROUP)

static func _debug_runs_keep_focus(t: SceneTree) -> void:
	var PauseMenu = load("res://scripts/pause_menu.gd")
	t._check(PauseMenu.pauses_on_focus_loss(false, {}), "a windowed game pauses when it loses focus")
	t._check(not PauseMenu.pauses_on_focus_loss(false, {"--screenshot": "x.png", "--pose": "lamp"}),
		"a screenshot run keeps going when another window takes focus")
	t._check(not PauseMenu.pauses_on_focus_loss(true, {}), "a headless run never pauses on focus loss")

extends RefCounted
## A continued run with heat shows that heat from the first frame, and the HUD doesn't
## play the level-up alert for it (#82). The save loads before the HUD exists, so the
## HUD has to read the heat itself instead of starting from zero.

const GROUP := "continued_heat"

static func run(t: SceneTree) -> void:
	var gs: Node = t.root.get_node("GameState")
	var before: float = gs.heat
	gs.heat = 60.0  # Wanted, as loaded from a save
	var hud: CanvasLayer = load("res://scripts/hud.gd").new()
	t.root.add_child(hud)
	t._check(is_equal_approx(hud.heat_bar.value, 60.0), "the heat bar shows the saved heat (%.0f)" % hud.heat_bar.value)
	t._check(hud.heat_label.text.begins_with("Wanted"), "the heat label shows the saved level (%s)" % hud.heat_label.text)
	t._check(hud._last_level == 2, "the saved level isn't treated as a new level, so no alert plays")
	hud.free()
	gs.heat = before
	t._finished.append(GROUP)

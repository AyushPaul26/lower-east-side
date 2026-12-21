extends RefCounted
## The check runs (--autotest, --continue-check) end exactly once, and every
## non-zero exit names its reason in an AUTOTEST FAIL line.

const GROUP := "reliability"
const DebugTools := preload("res://scripts/debug/debug_tools.gd")

## A debug_tools node whose quit is recorded instead of ending the test run.
static func _tools(t: SceneTree, switches: Dictionary) -> Node:
	var dt: Node = DebugTools.new()
	dt.switches = switches
	dt.set_meta("quits", [])
	dt.quit_fn = func(code: int): dt.get_meta("quits").append(code)
	t.root.add_child(dt)
	return dt

## The finish stops sounds and quits a moment later.
static func _settle(t: SceneTree) -> void:
	await t.create_timer(0.3).timeout

static func run(t: SceneTree) -> void:
	# A run with no failures quits once, with 0, even if finish is called twice.
	var dt := _tools(t, {"--autotest": true})
	dt._finish_autotest()
	dt._finish_autotest()
	await _settle(t)
	t._check(dt.get_meta("quits") == [0], "a passing autotest quits once with 0 (%s)" % [dt.get_meta("quits")])
	dt.free()

	# A failure quits with 1, and the last lines restate every failure.
	dt = _tools(t, {"--autotest": true})
	dt._check(false, "something broke")
	dt._check(true, "something else held")
	t._check("AUTOTEST FAIL something broke" in dt.failure_report() and not "held" in dt.failure_report(),
		"the closing report names each failed check")
	dt._finish_autotest()
	await _settle(t)
	t._check(dt.get_meta("quits") == [1], "a failed check quits with 1")
	dt.free()

	# A script error in the game (not one of our own checks) fails the run with its text.
	dt = _tools(t, {"--autotest": true})
	var no_bt: Array[ScriptBacktrace] = []
	dt._errors._log_error("f", "res://scripts/x.gd", 12, "", "Invalid access to property 'foo'", false, Logger.ERROR_TYPE_SCRIPT, no_bt)
	dt._errors._log_error("f", "res://scripts/x.gd", 13, "", "AUTOTEST FAIL already counted", false, Logger.ERROR_TYPE_ERROR, no_bt)
	dt._errors._log_error("f", "res://scripts/x.gd", 14, "", "a plain push_error", false, Logger.ERROR_TYPE_ERROR, no_bt)
	dt._finish_autotest()
	await _settle(t)
	var report: String = dt.failure_report()
	t._check(dt.get_meta("quits") == [1] and "Invalid access to property 'foo'" in report and "x.gd:12" in report,
		"a script error during the autotest fails it, with the error in the report")
	t._check(not "already counted" in report and not "plain push_error" in report, "plain errors are not counted as script errors")
	dt.free()

	# A run that stalls (a coroutine stopped by an error, a wait that never ends) times out with a reason.
	dt = _tools(t, {"--autotest": true})
	dt._step = "card game (forced perfect)"
	dt._on_watchdog()
	dt._on_watchdog()  # a second timeout after the end changes nothing
	await _settle(t)
	t._check(dt.get_meta("quits") == [1] and "timed out" in dt.failure_report() and "card game (forced perfect)" in dt.failure_report(),
		"a stalled autotest quits with 1 and names the last step")
	dt.free()

	# The continue check, too, quits only once.
	dt = _tools(t, {"--continue-check": true})
	dt._finish_continue_check()
	dt._finish_continue_check()
	await _settle(t)
	t._check(dt.get_meta("quits") == [0], "a passing continue check quits once with 0 (%s)" % [dt.get_meta("quits")])
	dt.free()

	await _test_wall(t)
	t._finished.append(GROUP)

## The camera-by-a-wall check needs a facade near the player. From a spot with no
## wall within reach (an open drop-off), it falls back to a business, which stands
## by a building line.
static func _test_wall(t: SceneTree) -> void:
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 6, 20)
	cs.shape = box
	wall.add_child(cs)
	wall.position = Vector3(105, 3, 0)  # its face is the plane x = 104.5
	t.root.add_child(wall)
	var player := CharacterBody3D.new()
	t.root.add_child(player)
	player.global_position = Vector3(0, 0.6, 0)  # 100 m from the only wall
	var biz := Node3D.new()
	t.root.add_child(biz)
	biz.global_position = Vector3(101, 0.6, 2)
	var dt := _tools(t, {"--autotest": true})
	dt.player = player
	dt._placed = {"pizzeria": biz}
	await t.physics_frame
	await t.physics_frame
	var plane = dt._stand_by_wall()
	t._check(plane != null and absf(plane.distance_to(player.global_position)) < 1.0,
		"with no wall in reach, the wall check stands by a business's facade instead (%s)" % [player.global_position])
	dt._placed = {}
	player.global_position = Vector3(0, 0.6, 0)
	t._check(dt._stand_by_wall() == null, "with no wall anywhere near, the wall check reports none")
	dt.free()
	biz.free()
	player.free()
	wall.free()

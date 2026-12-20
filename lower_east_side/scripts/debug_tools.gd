extends Node
## Debug-only hooks, driven by command-line switches after `--`:
##   --autotest           play through the loop headless and exit 1 on any failure
##   --continue-check     buy the businesses, save, restart the scene from the save and
##                        check the run comes back the same: businesses, registers, cash,
##                        goods, heat, package, tags and looted cars (exit 1 if not)
##   --pose=edge|traffic|cards|courier|package|wall|witness|street|lamp|tag|tagged|
##          pigeons|pigeons_fly|cop_alert|patrol|patrol_lights   stand somewhere useful for a screenshot
##                        (patrol poses are run by cop_director.gd, given the pose by main.gd)
##   --rain[=x]           hold a shower of strength x (default 1) for a screenshot or bench
##   --seed=N             start a new run with seed N: its weather, car alarms, tag spots
##                        and the fence's wanted item (every new run prints its seed; the
##                        map layout is fixed by world.gd and never changes)
##   --screenshot=out.png save a frame and quit
##   --time=day|dusk|night  set the clock before the screenshot or benchmark
##   --bench              after warm-up, average frame time, GPU time and draw calls
##                        over 300 frames, print them and quit
##   SIGNPROBE=<n> (env)  stand in front of shop sign n
## main.gd adds this node only when read_switches() finds something, and
## read_switches() finds nothing in release builds, so exported games ignore them.

const SaveGame := preload("res://scripts/save_game.gd")
const PlaceCatalog := preload("res://scripts/catalog/places.gd")
const CONTINUE_SAVE := "user://_continue_check.json"

## What the first --continue-check pass saved. A static var outlives the scene
## reload, so the second pass can compare against it.
static var _continue_expect := {}

var switches := {}
var player: CharacterBody3D
var hud  # hud.gd

var _placed := {}
var _places  # placement.gd
var _failures: Array[String] = []
var _shot_frames := 0

## A check run that hasn't finished by then fails with the last step it reached,
## well inside CI's 300 s limit, rather than being killed without a reason.
const WATCHDOG_SECS := 240.0
## How a check run ends; tests swap it for a recorder.
var quit_fn: Callable = func(code: int): get_tree().quit(code)
var _done := false  # a check run quits once, whatever calls finish again
var _step := "start"  # the last step the autotest logged, for the watchdog
var _errors: ErrorCatcher

## Catches script errors (a null access, a bad call) while a check run is on. They
## don't stop the run by themselves, so without this one could break a step
## silently, or stop the autotest's coroutine so it never finishes.
class ErrorCatcher extends Logger:
	var _lock := Mutex.new()
	var _on := false
	var _caught: Array[String] = []

	func capture(on: bool) -> void:
		_lock.lock()
		_on = on
		_lock.unlock()

	func caught() -> Array[String]:
		_lock.lock()
		var out := _caught.duplicate()
		_lock.unlock()
		return out

	# Called from any thread, for every error the engine logs.
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return  # plain push_error()s, ours included, are reported where they happen
		_lock.lock()
		if _on:
			_caught.append("%s:%d: %s" % [file, line, rationale if rationale != "" else code])
		_lock.unlock()

func _is_check_run() -> bool:
	return switches.has("--autotest") or switches.has("--continue-check")

static func read_switches() -> Dictionary:
	var out := {}
	if not OS.is_debug_build():
		return out
	for a in OS.get_cmdline_user_args():
		out[a.get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else true
	if OS.has_environment("SIGNPROBE"):
		out["SIGNPROBE"] = OS.get_environment("SIGNPROBE")
	return out

func _ready() -> void:
	set_process(switches.has("--screenshot") or switches.has("--bench"))
	if _is_check_run():
		_errors = ErrorCatcher.new()
		_errors.capture(true)
		OS.add_logger(_errors)
		var dog := Timer.new()
		dog.wait_time = WATCHDOG_SECS
		dog.one_shot = true
		dog.autostart = true
		dog.process_mode = Node.PROCESS_MODE_ALWAYS  # the results screen pauses the game
		dog.timeout.connect(_on_watchdog)
		add_child(dog)

func _exit_tree() -> void:
	if _errors:
		OS.remove_logger(_errors)
		if not _done:
			_carried_errors.append_array(_errors.caught())  # the continue check's first pass

## Script errors caught by a check run's first pass, before the continue check
## reloads the scene; the second pass reports them.
static var _carried_errors: Array[String] = []

func _on_watchdog() -> void:
	if _done:
		return
	_check(false, "the check run finished within %d s (timed out after: %s)" % [WATCHDOG_SECS, _step])
	if switches.has("--continue-check"):
		_finish_continue_check()
	else:
		_finish_autotest()

## Every failed check, one AUTOTEST FAIL line each, script errors included. Printed
## last, so the end of a failed run's log always says why it exits 1.
func failure_report() -> String:
	var lines: Array[String] = []
	for f in _failures:
		lines.append("AUTOTEST FAIL " + f)
	return "\n".join(lines)

## Ends a check run once: turns caught script errors into failures, restates the
## failures and quits with 1 if there are any. Returns false if it already ended.
func _end_check_run(label: String) -> bool:
	if _done:
		print("%s already finished; ignoring a second finish" % label)
		return false
	_done = true
	if _errors:
		_errors.capture(false)
		for e in _carried_errors + _errors.caught():
			_check(false, "no script errors (%s)" % e)
		_carried_errors.clear()
	if not _failures.is_empty():
		print(failure_report())
	print("%s %s: %d failure(s)" % [label, "FAILED" if _failures.size() > 0 else "PASSED", _failures.size()])
	return true

## Stops sounds still playing and gives the audio thread a moment to drop them, so
## the engine doesn't report their streams as leaked at exit.
func _quit_cleanly(code: int) -> void:
	for p in get_tree().root.find_children("*", "AudioStreamPlayer", true, false) \
			+ get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		p.stop()
	if is_inside_tree():
		await get_tree().create_timer(0.1, true, false, true).timeout
	quit_fn.call(code)

func _process(_delta: float) -> void:
	if switches.has("--bench"):
		_bench_frame()
		return
	# `godot --path . -- --screenshot=out.png` saves a frame and quits.
	_shot_frames += 1
	if _shot_frames == 160:
		get_viewport().get_texture().get_image().save_png(switches["--screenshot"])
		get_tree().quit()

func probe_sign(holder: Node3D) -> void:
	# SIGNPROBE: stand back from one shop sign, facing it.
	if not switches.has("SIGNPROBE") or holder.get_child_count() == 0:
		return
	var lab: Label3D = holder.get_child(int(switches["SIGNPROBE"]) % holder.get_child_count())
	var nn := lab.global_transform.basis.z
	player.global_position = lab.global_position + nn * 9.0 + Vector3(0, -2.5, 0)
	player.face_yaw(atan2(nn.x, nn.z))

func after_spawn(placed: Dictionary, street_samples: Array, bmax: Vector2, places) -> void:
	# Runs once the gameplay objects and traffic are in place.
	_placed = placed
	_places = places
	if switches.has("--time"):
		# Fractions of the day_night.gd cycle: mid-morning, mid-dusk, deep night.
		var at: float = {"day": 0.1, "dusk": 0.5625, "night": 0.75}.get(switches["--time"], 0.1)
		GameState.elapsed = 480.0 * at
	if switches.get("--pose") == "edge":
		# Debug view: from the street sample nearest the east map edge, look outward.
		var best = street_samples[0]
		for ss in street_samples:
			if ss.p.x > best.p.x and ss.p.x < bmax.x - 25.0:
				best = ss
		player.global_position = Vector3(best.p.x, 0.6, best.p.y)
		player.face_yaw(-PI / 2)
	if switches.get("--pose") == "street":
		# Debug view: the same sidewalk every run, on the wide street nearest the map
		# centre, looking down the street (for comparing lighting before and after).
		var best_s = null
		for ss in street_samples:
			if ss.w >= 12.0 and (best_s == null or ss.p.length() < best_s.p.length()):
				best_s = ss
		if best_s != null:
			var side := Vector2(-best_s.dir.y, best_s.dir.x)
			var sp: Vector2 = best_s.p + side * (best_s.w * 0.5 + 1.5)
			player.global_position = Vector3(sp.x, 0.6, sp.y)
			player.face_yaw(atan2(-best_s.dir.x, -best_s.dir.y))
	if switches.get("--pose") == "lamp":
		# Debug view: across the street from the lamp nearest the start, looking at it.
		var lamps = get_parent().find_child("StreetLights", true, false)
		if lamps and not lamps.spots.is_empty():
			var best_l = lamps.spots[0]
			var from := Vector2(player.global_position.x, player.global_position.z)
			for sp in lamps.spots:
				if sp.p.distance_to(from) < best_l.p.distance_to(from):
					best_l = sp
			var along := Vector2(-best_l.to_road.y, best_l.to_road.x)
			var stand: Vector2 = best_l.p + best_l.to_road * 9.0 + along * 7.0
			player.global_position = Vector3(stand.x, 0.6, stand.y)
			var look: Vector2 = best_l.p - stand
			player.face_yaw(atan2(-look.x, -look.y))
	if switches.get("--pose") == "traffic":
		# Debug view: stand on the sidewalk beside a moving car, camera on it.
		var cars_t := get_tree().get_nodes_in_group("traffic")
		if not cars_t.is_empty():
			var tc: Node3D = cars_t[0]
			var hw: float = tc.half_width
			var e: Array = tc.seg_ends()
			var fwd: Vector2 = (e[1] - e[0]).normalized()
			var right := Vector2(-fwd.y, fwd.x)
			for held in cars_t:
				held.set_physics_process(false)  # hold still for the screenshot
			var pp: Vector2 = e[0] + fwd * (tc.distance_along() + 9.0) + right * (hw + 1.2)
			player.global_position = Vector3(pp.x, 0.6, pp.y)
			var look := tc.global_position - player.global_position
			player.face_yaw(atan2(-look.x, -look.z) + 0.25)
	if switches.has("--autotest"):
		_autotest()
	if switches.has("--continue-check"):
		_continue_check()
	if switches.get("--pose") in ["courier", "package"] and placed.has("courier"):
		# Stand on the sidewalk in front of the courier, a little to one side, facing him.
		# "package" also takes a run, to show the HUD timer and the arrow.
		var cs: Vector2 = placed.courier.get_meta("to_street")
		var cp: Vector3 = placed.courier.global_position
		var side := Vector3(-cs.y, 0, cs.x)
		player.global_position = cp + Vector3(cs.x, 0, cs.y) * 3.0 + side * 1.5 + Vector3(0, 0.5, 0)
		var look := cp - player.global_position
		player.face_yaw(atan2(-look.x, -look.z) - 0.35)
		if switches.get("--pose") == "package":
			await get_tree().create_timer(0.3).timeout
			placed.courier.use(player)
	if switches.get("--pose") == "witness" and not placed.cars.is_empty():
		# Debug view: park a car beside the nearest walker, break in, and catch them running off.
		var w: Node3D = null
		for ped in get_tree().get_nodes_in_group("pedestrians"):
			if w == null or ped.global_position.distance_to(player.global_position) < w.global_position.distance_to(player.global_position):
				w = ped
		if w:
			var fwd: Vector2 = (w.path[w._seg + 1] - w.path[w._seg]).normalized()
			var to_road: Vector3 = Vector3(fwd.y, 0, -fwd.x) * w.side  # back across the curb
			var along := Vector3(fwd.x, 0, fwd.y)
			var car = placed.cars[0]
			car.alarm = false
			car.global_position = w.global_position + to_road * 3.2 + along * 2.0
			car.rotation.y = atan2(fwd.x, fwd.y)
			player.global_position = car.global_position + to_road * 2.0 - along * 1.0 + Vector3(0, 0.5, 0)
			var look := w.global_position - player.global_position
			player.face_yaw(atan2(-look.x, -look.z) + 0.35)
			await get_tree().create_timer(0.6).timeout
			car.use(player)
			await get_tree().create_timer(0.9).timeout
			if switches.has("--screenshot"):
				get_viewport().get_texture().get_image().save_png(switches["--screenshot"])
				get_tree().quit()
	if switches.get("--pose") == "cards" and placed.has("cards"):
		GameState.add_cash(410)
		GameState.add_heat(30)
		var ts: Vector2 = placed.cards.get_meta("to_street")
		var tp: Vector3 = placed.cards.global_position
		var along := Vector3(-ts.y, 0, ts.x)
		player.global_position = tp + Vector3(ts.x, 0, ts.y) * 1.2 + along * 1.6 + Vector3(0, 0.5, 0)
		# Camera behind the player, turned so the table sits left of the player on screen.
		var look := tp - player.global_position
		player.face_yaw(atan2(-look.x, -look.z) - 0.55)
		await get_tree().create_timer(0.3).timeout
		placed.cards.use(player)
		await get_tree().create_timer(0.8).timeout
		if switches.has("--screenshot"):
			get_viewport().get_texture().get_image().save_png(switches["--screenshot"])
			get_tree().quit()
	if switches.get("--pose") in ["pigeons", "pigeons_fly"]:
		_pose_pigeons(switches["--pose"] == "pigeons_fly")
	if switches.get("--pose") == "wall":
		_stand_by_wall()
	if switches.get("--pose") == "cop_alert":
		_pose_cop_alert()
	if switches.get("--pose") in ["tag", "tagged"]:
		_pose_tag(switches["--pose"] == "tagged")

## --pose=cop_alert: Wanted, one cop at your shoulder partway through an arrest and
## another close behind the camera, to show the HUD's warning (#62).
func _pose_cop_alert() -> void:
	GameState.heat = 60.0
	GameState.heat_changed.emit(GameState.heat)
	var cam := get_viewport().get_camera_3d()
	var f := -cam.global_basis.z
	f = Vector3(f.x, 0, f.z).normalized()
	var right := Vector3(-f.z, 0, f.x)
	var Cop: GDScript = load("res://scripts/cop.gd")
	var near: CharacterBody3D = Cop.new()
	get_parent().add_child(near)
	near.target = player
	near.global_position = player.global_position + right * 1.3 + f * 0.4
	var behind: CharacterBody3D = Cop.new()
	get_parent().add_child(behind)
	behind.target = player
	behind.global_position = player.global_position - f * 12.0 - right * 4.0
	await get_tree().create_timer(0.25).timeout
	near._catch = near.CATCH_TIME * 0.55
	await get_tree().create_timer(0.15).timeout
	var hud := get_tree().get_first_node_in_group("hud")
	print("POSE cop_alert markers=%d catch=%.2f behind=%s" % [hud.cop_alert.marker_count(), hud.cop_alert.catch_progress(), behind.global_position])
	if switches.has("--screenshot"):
		get_viewport().get_texture().get_image().save_png(switches["--screenshot"])
		get_tree().quit()

## --pose=pigeons: a few metres down the sidewalk from the nearest flock, looking at
## it. --pose=pigeons_fly: the same flock, caught taking off.
func _pose_pigeons(fly: bool) -> void:
	var birds = get_tree().get_first_node_in_group("pigeons")
	if birds == null or birds.flocks.is_empty():
		return
	for c in get_tree().get_nodes_in_group("traffic"):
		c.set_physics_process(false)  # hold still, so no car scares them first
	var pxz := Vector2(player.global_position.x, player.global_position.z)
	var f = birds.flocks[0]
	for fl in birds.flocks:
		if fl.c.distance_to(pxz) < f.c.distance_to(pxz):
			f = fl
	var to_road: Vector2 = Vector2(-f.dir.y, f.dir.x)
	if not _places.on_road(f.c + to_road * 4.0, 0.0):
		to_road = -to_road
	var stand: Vector2 = f.c + f.dir * 3.5 + to_road * 1.2
	player.global_position = Vector3(stand.x, 0.6, stand.y)
	var look: Vector2 = f.c - stand
	player.face_yaw(atan2(-look.x, -look.y) - 0.45)  # the flock just right of the player
	if fly:
		await get_tree().create_timer(0.8).timeout
		birds.scatter(f, stand, "pose")
		await get_tree().create_timer(0.45).timeout
		if switches.has("--screenshot"):
			get_viewport().get_texture().get_image().save_png(switches["--screenshot"])
			get_tree().quit()

## --pose=tag: in front of the tag spot nearest the start, spraying, caught partway
## with the HUD's bar up. --pose=tagged: the same gate with the tag finished.
func _pose_tag(done: bool) -> void:
	var spots: Array = _placed.get("tags", [])
	if spots.is_empty():
		return
	var spot: Node3D = spots[0]
	for s in spots:
		if s.global_position.distance_to(player.global_position) < spot.global_position.distance_to(player.global_position):
			spot = s
	var ts: Vector2 = spot.get_meta("to_street")
	var out := Vector3(ts.x, 0, ts.y)
	var side := Vector3(-ts.y, 0, ts.x)
	player.global_position = spot.global_position + out * 1.6 + side * 1.4 + Vector3(0, 0.5, 0)
	var look: Vector3 = spot.global_position - out * spot.STAND - player.global_position
	player.face_yaw(atan2(-look.x, -look.z) + 0.3)
	await get_tree().create_timer(0.3).timeout
	if done:
		spot.finish()
	else:
		spot.use(player)
	await get_tree().create_timer(0.8 if done else spot.SPRAY_TIME * 0.55).timeout
	if switches.has("--screenshot"):
		get_viewport().get_texture().get_image().save_png(switches["--screenshot"])
		get_tree().quit()

## Stands the player 0.8 m from the nearest facade, with the camera arm grazing the
## wall at a shallow angle, where a thin camera ray let the view clip into it.
## Looks from where the player stands first; if no wall is within 12 m there (the
## autotest comes here from a courier drop-off, which can be out in the open), it
## looks from each business, the fence and the hustles, which stand by building lines.
## Returns the wall's face as a plane, or null if no wall is within 12 m of any of them.
func _stand_by_wall():
	var space := player.get_world_3d().direct_space_state
	var starts: Array[Vector3] = [player.global_position]
	for key in ["pizzeria", "laundromat", "bodega", "fence", "cards", "dice"]:
		var n = _placed.get(key)
		if n is Node3D:
			starts.append(Vector3(n.global_position.x, player.global_position.y, n.global_position.z))
	for start in starts:
		var from := start + Vector3(0, 1.6, 0)
		for i in 16:
			var a := TAU * i / 16.0
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(sin(a), 0, cos(a)) * 12.0, 1, [player.get_rid()])
			var hit := space.intersect_ray(q)
			if hit.is_empty() or absf(hit.normal.y) > 0.3:
				continue
			var n: Vector3 = hit.normal
			var along := n.cross(Vector3.UP)
			player.global_position = Vector3(hit.position.x, start.y, hit.position.z) + n * 0.8
			var arm := along * cos(0.2) - n * sin(0.2)  # the way the camera hangs back from the player
			if player.has_method("face_yaw"):
				player.face_yaw(atan2(arm.x, arm.z))
			return Plane(n, hit.position)
	return null

## main.gd calls this when the map can't be loaded or downloaded: the autotest and
## the continue check fail straight away, with the reason, rather than hang.
func map_failed(why: String) -> void:
	if not (switches.has("--autotest") or switches.has("--continue-check")):
		return
	_check(false, "the map loads (%s)" % why)
	if switches.has("--continue-check"):
		_finish_continue_check()
	else:
		_finish_autotest()

# ---------------------------------------------------------------- continue check

## Called by main.gd before it reads the save: point it at a scratch file, and
## start the first pass from a new run.
static func begin_continue_check() -> void:
	SaveGame.path = CONTINUE_SAVE
	if _continue_expect.is_empty():
		SaveGame.erase()

## Where every placed thing stands, rounded to centimetres, for comparing two launches.
static func place_positions(placed: Dictionary) -> Dictionary:
	var out := {}
	for key in placed:
		var v = placed[key]
		if v is Node3D:
			out[key] = Vector3(v.global_position).snapped(Vector3.ONE * 0.01)
		elif v is Array and key == "cars":
			out[key] = v.map(func(c): return Vector3(c.global_position).snapped(Vector3.ONE * 0.01))
	return out

func _continue_check() -> void:
	var biz = _placed.get("bodega")
	_check(biz != null, "the bodega was placed")
	if biz == null:
		_finish_continue_check()
		return
	if _continue_expect.is_empty():
		# First pass: buy the bodega, put something in the register, save, restart.
		GameState.add_cash(biz.price + 123)
		biz.use(player)
		biz.register = 75
		var lm = _placed.get("laundromat")
		if lm:
			GameState.add_cash(lm.price)
			lm.restore(true, 0)
			GameState.add_business(lm.id)
			lm.register = 210
		var pz = _placed.get("pizzeria")
		if pz:
			pz.restore(true, 0)
			GameState.add_business(pz.id)
			pz.register = 480
		player.carry("phone")
		var cr = _placed.get("courier")
		if cr:
			cr.use(player)  # a package run on the clock
		var spots: Array = _placed.get("tags", [])
		var tag_at = null
		if not spots.is_empty():
			spots[0].finish()  # a tag on a gate
			tag_at = spots[0].spot_xz()
		var cars: Array = _placed.get("cars", [])
		if not cars.is_empty():
			cars[0].restore_looted(50.0)  # a car broken into a moment ago
		GameState.heat = 0.0  # the tag's heat, witness or not, goes; the 20 below stays under Wanted
		GameState.add_heat(20.0)  # below Wanted, so no cops come for the restored run
		get_parent().save_run()
		_continue_expect = {"pos": biz.global_position, "places": place_positions(_placed), "register": 75, "cash": GameState.cash, "heat": GameState.heat,
			"package": GameState.package.duplicate(), "tag": tag_at, "spots": spots.size(), "cars": cars.size()}
		print("CONTINUE saved bodega at %s, cash %d" % [biz.global_position, GameState.cash])
		_check(biz.owned and FileAccess.file_exists(SaveGame.path), "the run with an owned bodega was saved")
		if not _failures.is_empty():
			_finish_continue_check()
			return
		get_tree().reload_current_scene.call_deferred()
		return
	# Second pass: the scene was rebuilt from the save.
	var want: Dictionary = _continue_expect
	print("CONTINUE restored bodega at %s, cash %d" % [biz.global_position, GameState.cash])
	_check(biz.global_position.is_equal_approx(want.pos), "the bodega is back where it was (%s, saved %s)" % [biz.global_position, want.pos])
	var now_places := place_positions(_placed)
	_check(now_places == want.places, "every place is where it was before the restart (%s, saved %s)" % [now_places, want.places])
	_check(biz.owned and GameState.owned.has(biz.id), "the bodega is still owned")
	_check(biz.register == want.register, "the register is restored (%d, saved %d)" % [biz.register, want.register])
	var lm2 = _placed.get("laundromat")
	_check(lm2 != null and lm2.owned and lm2.register == 210 and GameState.owned.has("laundromat"),
		"the laundromat is still owned with its register")
	var pz2 = _placed.get("pizzeria")
	_check(pz2 != null and pz2.owned and pz2.register == 480 and GameState.owned.has("pizzeria"),
		"the pizzeria is still owned with its register")
	_check(GameState.cash == want.cash, "the cash is restored (%d, saved %d)" % [GameState.cash, want.cash])
	_check(player.carrying == "phone", "the carried goods are restored (%s)" % player.carrying)
	_check(GameState.heat > 0.0 and GameState.heat <= want.heat, "the heat is restored (%.1f, saved %.1f)" % [GameState.heat, want.heat])
	var pkg: Dictionary = want.package
	var cr2 = _placed.get("courier")
	_check(not pkg.is_empty() and cr2 != null, "a package run was saved")
	if not pkg.is_empty() and cr2 != null:
		var now: Dictionary = GameState.package
		_check(not now.is_empty() and is_equal_approx(now.x, pkg.x) and is_equal_approx(now.z, pkg.z) and now.pay == pkg.pay
			and now.left <= pkg.left + 0.01 and now.left > pkg.left - 10.0, "the package run is restored (%s, saved %s)" % [now, pkg])
		_check(cr2.drop.visible and Vector2(cr2.drop.global_position.x, cr2.drop.global_position.z).is_equal_approx(Vector2(pkg.x, pkg.z)),
			"the drop-off is back where it was")
	var cars2: Array = _placed.get("cars", [])
	_check(want.cars > 0 and cars2.size() == want.cars, "the parked cars come back (%d, saved %d)" % [cars2.size(), want.cars])
	if want.cars > 1 and cars2.size() == want.cars:
		_check(cars2[0].looted and cars2[0].time_left() <= 50.0 and cars2[0].time_left() > 30.0,
			"the car broken into before saving is still looted (%.1f s left)" % cars2[0].time_left())
		_check(not cars2[1].looted, "the other cars are ready to break into")
	var spots2: Array = _placed.get("tags", [])
	_check(want.tag != null and spots2.size() == want.spots, "the tag spots come back (%d, saved %d)" % [spots2.size(), want.spots])
	if want.tag != null:
		var back = null
		for s in spots2:
			if s.spot_xz().distance_to(want.tag) < 0.01:
				back = s
		_check(back != null and back.tagged and back._mat.get_shader_parameter("progress") == 1.0 and not back.can.visible,
			"the tag is still on its gate after the restart")
		_check(GameState.tags.size() == 1 and spots2.filter(func(s): return s.tagged).size() == 1,
			"only the tagged gate is tagged (%d tags)" % GameState.tags.size())
	_finish_continue_check()

func _finish_continue_check() -> void:
	if not _end_check_run("CONTINUE_CHECK"):
		return
	SaveGame.erase()
	_continue_expect = {}
	_quit_cleanly(1 if _failures.size() > 0 else 0)

# ---------------------------------------------------------------- autotest

func _check(ok: bool, what: String) -> void:
	# Autotest assertion: logged either way, counted when it fails.
	print("AUTOTEST %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures.append(what)
		push_error("AUTOTEST FAIL " + what)

func _calm_down() -> void:
	GameState.heat = 0.0
	GameState.heat_changed.emit(0.0)
	for cop in get_tree().get_nodes_in_group("cops"):
		cop.queue_free()

func _finish_autotest() -> void:
	if not _end_check_run("AUTOTEST"):
		return
	if not switches.has("--screenshot"):
		_quit_cleanly(1 if _failures.size() > 0 else 0)

func _autotest() -> void:
	var p := player
	var log := func(msg):
		_step = str(msg)
		print("AUTOTEST ", msg, " | cash=", GameState.cash, " heat=", snappedf(GameState.heat, 0.1))
	log.call("start")
	var tcars := get_tree().get_nodes_in_group("traffic")
	var t0 := tcars.map(func(c): return c.global_position)
	var turns0 := tcars.map(func(c): return c.path)
	var peds := get_tree().get_nodes_in_group("pedestrians")
	var p0 := peds.map(func(n): return n.global_position)
	_check(peds.size() == 12, "12 people walk the sidewalks (got %d)" % peds.size())
	# Every catalog place was placed: the fixed world (world.gd) is chosen so they all fit.
	var keys := []
	for spec in PlaceCatalog.ALL:
		if spec.kind == "cars":
			_check(_placed.cars.size() == spec.count, "all %d parked cars were placed (got %d)" % [spec.count, _placed.cars.size()])
		elif spec.kind != "start":
			keys.append(spec.id)
	for key in keys:
		_check(_placed.has(key), "%s was placed" % key)
		if not _placed.has(key):
			_finish_autotest()
			return
		var n: Node3D = _placed[key]
		var xz := Vector2(n.global_position.x, n.global_position.z)
		log.call("placement %s open=%s free_dirs_1m=%d on_road=%s" % [key, _places.is_open(xz), _places.clearance(xz, 1.0), _places.on_road(xz, 0.0)])
		_check(_places.is_open(xz) and not _places.on_road(xz, 0.0), "%s sits on open sidewalk" % key)
	_check(_placed.cars.size() >= 3, "at least 3 parked cars (got %d)" % _placed.cars.size())
	await get_tree().process_frame  # process_frame fires before _process, so wait two
	await get_tree().process_frame
	var start_wp := get_tree().get_first_node_in_group("waypoint")
	_check(start_wp != null and start_wp.target == "car", "a fresh run's waypoint points to a car to break into")
	# The first three cars are plain, so their heat stays below a chase; a fourth tests an alarm.
	for car in _placed.cars.slice(0, 3):
		car.alarm = false
	for car in _placed.cars.slice(0, 3):
		p.global_position = car.global_position + Vector3(0, 0.5, 0)
		await get_tree().create_timer(0.3).timeout
		var heat_before := GameState.heat
		car.use(p)
		log.call("car -> carrying '%s'" % p.carrying)
		_check(p.carrying != "", "breaking into a car gives an item")
		_check(GameState.heat > heat_before, "breaking into a car raises heat")
		p.global_position = _placed.fence.global_position + Vector3(0, 0.5, 0)
		await get_tree().create_timer(0.3).timeout
		log.call("fence prompt: " + _placed.fence.prompt(p))
		var wp := get_tree().get_first_node_in_group("waypoint")
		_check(wp != null and wp.target == "fence", "the waypoint points to the fence while carrying goods")
		var cash_before := GameState.cash
		_placed.fence.use(p)
		log.call("sold")
		_check(p.carrying == "" and GameState.cash > cash_before, "the fence buys the item")
	_calm_down()
	# #52: the fence pays double for the item it wants right now.
	var want: String = _placed.fence.wanted()
	p.carry(want)
	p.global_position = _placed.fence.global_position + Vector3(0, 0.5, 0)
	await get_tree().create_timer(0.3).timeout
	log.call("fence prompt with the wanted item: " + _placed.fence.prompt(p))
	var cash_want := GameState.cash
	_placed.fence.use(p)
	_check(GameState.cash == cash_want + _placed.fence.PRICES[want] * 2, "the fence pays double for the wanted %s" % want)
	# #50: an alarm car gives pricier goods and much more heat.
	var alarm_car = _placed.cars[3] if _placed.cars.size() > 3 else null
	if alarm_car:
		alarm_car.alarm = true
		p.global_position = alarm_car.global_position + Vector3(0, 0.5, 0)
		await get_tree().create_timer(0.3).timeout
		log.call("alarm car prompt: " + alarm_car.prompt(p))
		alarm_car.use(p)
		log.call("alarm car -> carrying '%s'" % p.carrying)
		_check(p.carrying in alarm_car.ALARM_LOOT and GameState.heat >= alarm_car.ALARM_HEAT - 0.5,
			"an alarm car gives pricey goods and adds the alarm heat")
		p.carry("")
		_calm_down()
	p.global_position = _placed.cards.global_position + Vector3(0, 0.5, 0)
	await get_tree().create_timer(0.3).timeout
	var cash_cards := GameState.cash
	_placed.cards.use(p)
	hud.set_needle_time(0.0)
	hud.resolve_timing()
	log.call("card game (timing at start, should miss)")
	_check(GameState.cash == cash_cards and not p.frozen, "a missed card game pays nothing and frees the player")
	await get_tree().create_timer(3.2).timeout
	GameState.heat = 0.0
	cash_cards = GameState.cash
	_placed.cards.use(p)
	hud.force_needle_to_perfect()
	hud.resolve_timing()
	log.call("card game (forced perfect)")
	_check(GameState.cash == cash_cards + 90, "a perfect card game pays $90")
	# #39: street dice, a natural 7 then craps, with fixed dice.
	GameState.heat = 0.0
	p.global_position = _placed.dice.global_position + Vector3(0, 0.5, 0)
	await get_tree().create_timer(0.3).timeout
	log.call("dice prompt: " + _placed.dice.prompt(p))
	for game in [[[3, 4], 25], [[1, 1], -25]]:
		var cash_dice := GameState.cash
		_placed.dice.use(p)
		var dp = _placed.dice.panel
		_check(dp != null and p.frozen, "the dice game opens its panel")
		if dp == null:
			break
		var faces: Array = game[0].duplicate()
		dp.roll = func() -> int: return faces.pop_front()
		dp.roll_dice()
		var t := 0.0
		while _placed.dice.panel != null and t < 6.0:
			await get_tree().create_timer(0.1).timeout
			t += 0.1
		log.call("dice game %s" % [game[0]])
		_check(GameState.cash == cash_dice + game[1] and not p.frozen, "street dice pays or takes the $25 stake (%+d)" % game[1])
		await get_tree().create_timer(3.2).timeout
		GameState.heat = 0.0
	GameState.add_heat(60)
	# #16: spawn points are filtered by distance, so the first director tick
	# should bring a cop. Allow 1.5 s for the tick, but no longer.
	var waited := 0.0
	while get_tree().get_nodes_in_group("cops").is_empty() and waited < 1.5:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	log.call("after %.1fs, heat level %d, cops %d" % [waited, GameState.heat_level(), get_tree().get_nodes_in_group("cops").size()])
	_check(get_tree().get_nodes_in_group("cops").size() > 0, "cops come within 1.5 s when heat is above 50")
	var patrols := get_tree().get_nodes_in_group("patrol")
	_check(patrols.size() == 1, "one patrol car drives the streets (got %d)" % patrols.size())
	if patrols.size() == 1:
		_check(patrols[0].lights, "the patrol car runs its lights while you're wanted")
	# Clear the chase first, so a bust can't change the cash checks below.
	_calm_down()
	GameState.add_cash(600 - GameState.cash if GameState.cash < 600 else 0)
	p.global_position = _placed.bodega.global_position + Vector3(0, 0.5, 0)
	await get_tree().create_timer(0.3).timeout
	log.call("bodega prompt: " + _placed.bodega.prompt(p))
	var cash_buy := GameState.cash
	_placed.bodega.use(p)
	log.call("bought bodega, owned=%s" % _placed.bodega.owned)
	_check(_placed.bodega.owned and GameState.cash == cash_buy - _placed.bodega.price, "buying the bodega costs its price")
	await get_tree().create_timer(11.0).timeout
	log.call("bodega register $%d" % _placed.bodega.register)
	_check(_placed.bodega.register > 0, "the bodega register fills over time")
	var cash_collect := GameState.cash
	var takings: int = _placed.bodega.register
	_placed.bodega.use(p)
	log.call("collected")
	_check(GameState.cash == cash_collect + takings and _placed.bodega.register == 0, "collecting moves the register into cash")
	# #51: standing in the bodega you own cools heat fast. add_heat starts the usual
	# 6 s wait, so any drop in the next second comes from laying low.
	_calm_down()
	GameState.add_heat(40.0)
	log.call("lay low prompt: " + _placed.bodega.prompt(p).replace("\n", " / "))
	await get_tree().create_timer(1.0).timeout
	log.call("after 1 s laying low")
	_check(GameState.heat < 40.0 - _placed.bodega.LAY_LOW_RATE * 0.7, "laying low in the bodega cools heat fast")
	_calm_down()
	var laundromat = _placed.get("laundromat")
	if laundromat:
		GameState.add_cash(maxi(laundromat.price - GameState.cash, 0))
		await get_tree().create_timer(0.1).timeout
		var lwp := get_tree().get_first_node_in_group("waypoint")
		_check(lwp != null and lwp.target == "laundromat", "with the bodega owned, the waypoint points to the laundromat")
		p.global_position = laundromat.global_position + Vector3(0, 0.5, 0)
		await get_tree().create_timer(0.3).timeout
		log.call("laundromat prompt: " + laundromat.prompt(p))
		var cash_l := GameState.cash
		laundromat.use(p)
		_check(laundromat.owned and GameState.cash == cash_l - laundromat.price and GameState.owned.has("laundromat"),
			"buying the laundromat costs its price")
	var moved := []
	var changed := 0
	for i in tcars.size():
		moved.append(snappedf(tcars[i].global_position.distance_to(t0[i]), 0.1))
		if tcars[i].path != turns0[i]:
			changed += 1
	log.call("traffic moved %s, %d cars took another street" % [str(moved), changed])
	_check(tcars.is_empty() or moved.any(func(d): return d > 5.0), "traffic drives")
	# #53: people walk, and never through buildings.
	var walked := 0
	var indoors := []
	for i in peds.size():
		if not is_instance_valid(peds[i]):
			continue
		if peds[i].global_position.distance_to(p0[i]) > 3.0:
			walked += 1
		var xz := Vector2(peds[i].global_position.x, peds[i].global_position.z)
		if not _places.is_open(xz):
			indoors.append(xz)
	log.call("pedestrians: %d of %d walked, %d inside a building" % [walked, peds.size(), indoors.size()])
	_check(walked >= peds.size() / 2, "people walk the sidewalks (%d of %d moved)" % [walked, peds.size()])
	_check(indoors.is_empty(), "nobody walks inside a building %s" % str(indoors))
	GameState.add_cash(GameState.GOAL_CASH)
	log.call("goal_done=%s" % GameState.goal_done)
	_check(GameState.goal_done, "owning a business with $%d reaches the goal" % GameState.GOAL_CASH)
	# #14: the results screen follows the goal banner and pauses the game.
	var results := get_tree().get_first_node_in_group("results")
	await get_tree().create_timer(results.DELAY + 0.5).timeout
	_check(results.visible and get_tree().paused, "the results screen opens after the goal and pauses the game")
	results.close()
	_check(not get_tree().paused, "keep playing resumes the game")
	# #49: with the laundromat owned, the pizzeria is next. Empty the other registers
	# first, so collecting them doesn't come before it.
	var pizzeria = _placed.get("pizzeria")
	if pizzeria and laundromat:
		_placed.bodega.register = 0
		laundromat.register = 0
		GameState.add_cash(maxi(pizzeria.price - GameState.cash, 0))
		await get_tree().create_timer(0.1).timeout
		var zwp := get_tree().get_first_node_in_group("waypoint")
		_check(zwp != null and zwp.target == "pizzeria", "with the laundromat owned, the waypoint points to the pizzeria")
		p.global_position = pizzeria.global_position + Vector3(0, 0.5, 0)
		await get_tree().create_timer(0.3).timeout
		log.call("pizzeria prompt: " + pizzeria.prompt(p))
		var cash_z := GameState.cash
		pizzeria.use(p)
		_check(pizzeria.owned and GameState.cash == cash_z - pizzeria.price and GameState.owned.has("pizzeria"),
			"buying the pizzeria costs its price")
	# #54: jump the clock to night: the sun dims, windows light, crimes draw less heat.
	var sun: DirectionalLight3D = get_parent().get_node("Sun")
	var day_sun := sun.light_energy
	var real_elapsed := GameState.elapsed
	GameState.elapsed = 480.0 * 0.7
	await get_tree().process_frame
	await get_tree().process_frame
	log.call("night: sun %.2f (day %.2f), heat scale %.2f" % [sun.light_energy, day_sun, GameState.heat_scale])
	_check(sun.light_energy < day_sun * 0.5 and GameState.heat_scale < 1.0, "at night the sun dims and crimes draw less heat")
	_calm_down()
	GameState.add_heat(20.0)
	_check(GameState.heat < 20.0, "a crime at night adds less heat (%.1f of 20)" % GameState.heat)
	_calm_down()
	GameState.elapsed = real_elapsed
	await get_tree().process_frame
	_check(is_equal_approx(sun.light_energy, day_sun) and GameState.heat_scale == 1.0, "back in daylight the light and heat are normal")
	# Package runs: take one from the courier, follow the arrow, deliver for the pay.
	var courier = _placed.get("courier")
	_check(courier != null, "courier was placed")
	if courier:
		var cxz := Vector2(courier.global_position.x, courier.global_position.z)
		_check(_places.is_open(cxz) and not _places.on_road(cxz, 0.0), "courier sits on open sidewalk")
		_calm_down()
		GameState.courier_wait = 0.0
		p.global_position = courier.global_position + Vector3(0, 0.5, 0)
		await get_tree().create_timer(0.3).timeout
		log.call("courier prompt: " + courier.prompt(p))
		var heat_pkg := GameState.heat
		courier.use(p)
		var pkg: Dictionary = GameState.package
		_check(not pkg.is_empty(), "the courier hands over a package")
		if not pkg.is_empty():
			var dxz := Vector2(pkg.x, pkg.z)
			var dist := dxz.distance_to(cxz)
			log.call("package to %.0f m away, %.0f s, $%d" % [dist, pkg.left, pkg.pay])
			_check(dist >= courier.MIN_DIST and dist <= courier.MAX_DIST, "the drop-off is 120 to 300 m away (%.0f m)" % dist)
			_check(_places.is_open(dxz) and not _places.on_road(dxz, 0.0), "the drop-off is on open sidewalk")
			_check(GameState.heat > heat_pkg and GameState.heat <= heat_pkg + courier.PICKUP_HEAT, "a pickup adds a little heat")
			await get_tree().process_frame
			await get_tree().process_frame
			var dwp := get_tree().get_first_node_in_group("waypoint")
			_check(dwp != null and dwp.target == "drop", "the waypoint points to the drop-off while a package is on")
			_check(hud.package_label.visible, "the HUD shows the package's time left: " + hud.package_label.text)
			p.global_position = courier.drop.global_position + Vector3(0, 0.5, 0)
			await get_tree().create_timer(0.3).timeout
			log.call("drop-off prompt: " + courier.drop.prompt(p))
			var cash_pkg := GameState.cash
			var pay: int = pkg.pay
			var near = p.nearest_interactable()
			_check(near == courier.drop, "standing at the drop-off, E hands the package over")
			if near:
				near.use(p)
			_check(GameState.cash == cash_pkg + pay and pay >= courier.MIN_PAY and pay <= courier.MAX_PAY and GameState.deliveries == 1,
				"delivering the package pays $%d" % pay)
			await get_tree().process_frame  # process_frame fires before _process, so wait two
			await get_tree().process_frame
			_check(GameState.package.is_empty() and not hud.package_label.visible, "the run ends and the timer goes")
		_calm_down()
	# Pickpocketing: from behind a walker, E lifts a wallet; from in front it doesn't.
	var mark: Node3D = null
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if not ped.fleeing() and ped.path.size() >= 2 and ped.pickpocket != null:
			mark = ped
			break
	_check(mark != null, "there is a walker to pick a pocket from")
	if mark:
		_calm_down()
		var pp = mark.pickpocket
		pp.notice_chance = 0.0
		var face: Vector3 = mark.heading3()
		p.global_position = mark.global_position + face * 1.0 + Vector3(0, 0.5, 0)
		_check(pp.prompt(p) == "", "no wallet to lift from in front of a walker")
		p.global_position = mark.global_position - face * 1.0 + Vector3(0, 0.5, 0)
		log.call("pickpocket prompt: " + pp.prompt(p))
		var cash_pp := GameState.cash
		var wallets_pp: int = GameState.wallets
		pp.use(p)
		var got := GameState.cash - cash_pp
		_check(GameState.wallets == wallets_pp + 1 and got >= pp.PAY_MIN and got <= pp.PAY_MAX,
			"from behind, E lifts a wallet for $%d" % got)
		_check(pp.prompt(p) == "", "the same walker can't be lifted again straight away")
		pp.notice_chance = pp.NOTICE_CHANCE
		_calm_down()
	await _autotest_tags(log)
	# Camera feel: next to a real facade, with the arm grazing it, the camera keeps
	# clear of every wall.
	var wall_plane = _stand_by_wall()
	_check(wall_plane != null, "there is a facade within 12 m of the player or a business")
	if wall_plane != null:
		await get_tree().create_timer(0.5).timeout
		var cam := get_viewport().get_camera_3d()
		var ball := SphereShape3D.new()
		ball.radius = 0.2
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.transform = Transform3D(Basis(), cam.global_position)
		q.exclude = [p.get_rid()]
		q.collision_mask = 1  # buildings and traffic, what the camera arm collides with
		var touching := p.get_world_3d().direct_space_state.intersect_shape(q, 1)
		var back := cam.global_position.distance_to(p.global_position + Vector3(0, 1.6, 0))
		log.call("camera by a wall: %.2f m back, %.2f m off the facade" % [back, absf(wall_plane.distance_to(cam.global_position))])
		# How far back it can go depends on what else stands behind the player, so only log that.
		_check(touching.is_empty(), "by a wall, the camera keeps 0.2 m clear of every wall")
	# Witnesses: a break-in beside a walker sends them running, off the buildings, and adds a little heat.
	var walker: Node3D = null
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if walker == null or ped.global_position.distance_to(p.global_position) < walker.global_position.distance_to(p.global_position):
			walker = ped
	var wcar = _placed.cars[0]
	if walker and wcar:
		_calm_down()
		p.carry("")
		wcar.alarm = false
		wcar.looted = false
		wcar.global_position = walker.global_position + Vector3(3, 0, 0)
		p.global_position = wcar.global_position + Vector3(0, 0.5, 0)
		var w0 := walker.global_position
		wcar.use(p)
		log.call("break-in beside a walker")
		_check(walker.fleeing() and is_equal_approx(GameState.heat, wcar.HEAT + walker.WITNESS_HEAT),
			"a walker who sees a break-in runs and adds %d heat (heat %.1f)" % [walker.WITNESS_HEAT, GameState.heat])
		var off_street := []
		var ran := 0.0  # along the sidewalk, so turning back at a wall still counts
		for i in 10:
			await get_tree().create_timer(0.1).timeout
			ran += walker.global_position.distance_to(w0)
			w0 = walker.global_position
			for ped in get_tree().get_nodes_in_group("pedestrians"):
				if not _places.is_open(Vector2(ped.global_position.x, ped.global_position.z)):
					off_street.append(ped.global_position)
		log.call("the witness ran %.1f m in 1 s" % ran)
		_check(ran > 1.5 * walker.SPEED, "the witness runs off faster than a stroll")
		_check(off_street.is_empty(), "nobody runs into a building %s" % str(off_street))
		await get_tree().create_timer(walker.FLEE_TIME).timeout
		_check(not walker.fleeing(), "the witness goes back to strolling")
		p.carry("")
		_calm_down()
	# Street lamps along the sidewalks, never in the road or a building; they and the
	# car lights come on at night and go off by day.
	var lamps = get_parent().find_child("StreetLights", true, false)
	_check(lamps != null and lamps.spots.size() >= 50, "street lamps line the main streets (%d)" % (lamps.spots.size() if lamps else 0))
	if lamps:
		var bad: Array = lamps.spots.filter(func(sp): return not _places.is_open(sp.p) or _places.on_road(sp.p, 0.0))
		_check(bad.is_empty(), "no street lamp stands in the road or a building (%d do)" % bad.size())
		var lit_cars := func() -> int: return tcars.filter(func(c): return is_instance_valid(c) and c.light_mesh.visible).size()
		GameState.elapsed = 480.0 * 0.1  # mid-morning, whatever the clock says by now
		await get_tree().process_frame
		await get_tree().process_frame
		_check(not lamps._pools.visible and lit_cars.call() == 0, "by day the lamps and car lights are off")
		GameState.elapsed = 480.0 * 0.7
		await get_tree().process_frame
		await get_tree().process_frame
		var real: int = lamps._lights.filter(func(l): return l.visible).size()
		log.call("night lights: %d lamps, %d real lights, %d cars lit" % [lamps.spots.size(), real, lit_cars.call()])
		_check(lamps._pools.visible and real > 0 and real <= lamps.REAL_LIGHTS, "at night the lamps glow, with only a few real lights")
		_check(tcars.is_empty() or lit_cars.call() > 0, "at night the cars have their lights on")
		GameState.elapsed = real_elapsed
		await get_tree().process_frame
	await _autotest_pigeons(log)
	_finish_autotest()

## Pigeons: flocks peck on open sidewalk near the player, stay put while the player
## stands a way off, and scatter into the air when the player sprints through one.
func _autotest_pigeons(log: Callable) -> void:
	var birds = get_tree().get_first_node_in_group("pigeons")
	_check(birds != null, "pigeons were spawned")
	if birds == null:
		return
	_calm_down()
	birds.dark_override = 0.0  # a day without rain, whatever the clock and the sky say
	birds.rain_override = 0.0
	# Hold the traffic still, so no passing car scares the flock first.
	var cars := get_tree().get_nodes_in_group("traffic")
	for c in cars:
		c.set_physics_process(false)
	birds.respawn()
	await get_tree().process_frame
	var pxz := Vector2(player.global_position.x, player.global_position.z)
	var near: Array = birds.flocks_near(pxz, birds.START_MAX + 1.0)
	log.call("pigeons: %d flocks, %d birds, %d near the player" % [birds.flocks.size(), birds.bird_count(), near.size()])
	_check(near.size() >= 2 and birds.bird_count() <= birds.MAX_BIRDS, "flocks of pigeons peck near the player (%d)" % near.size())
	_check(birds.flocks.all(func(f): return f.birds.size() >= birds.FLOCK_MIN and f.birds.size() <= birds.FLOCK_MAX), "each flock has 5 to 12 birds")
	var off: Array = birds.flocks.filter(func(f): return not _places.is_open(f.c) or _places.on_road(f.c, 0.0))
	_check(off.is_empty(), "pigeons stand on open sidewalk, not in the road or a building (%d don't)" % off.size())
	var f = null
	for fl in near:
		var clear: bool = cars.all(func(c): return Vector2(c.global_position.x, c.global_position.z).distance_to(fl.c) > 12.0)
		if clear and (f == null or fl.c.distance_to(pxz) < f.c.distance_to(pxz)):
			f = fl
	if f == null:
		_check(false, "a flock clear of the traffic to sprint through")
	else:
		var along: Vector2 = f.dir
		var from: Vector2 = f.c - along * 8.0
		player.global_position = Vector3(from.x, 0.6, from.y)
		await get_tree().create_timer(0.5).timeout
		_check(f.state == birds.GROUND, "a flock pecks on while the player stands 8 m off")
		var scared: int = birds.scatters
		var step: Vector3 = Vector3(along.x, 0.0, along.y) * player.sprint_speed / Engine.physics_ticks_per_second
		for i in int(16.0 / step.length()):
			await get_tree().physics_frame
			player.global_position += step
		log.call("sprinted through a flock: %s" % birds.last_reason)
		_check(birds.scatters > scared and f.state == birds.FLYING and birds.last_reason in ["run", "close"],
			"sprinting through a flock scatters it (%s)" % birds.last_reason)
		await get_tree().create_timer(0.8).timeout
		_check(f.birds.all(func(b): return b.p.y > 1.0), "the scattered pigeons fly up")
	for c in cars:
		if is_instance_valid(c):
			c.set_physics_process(true)
	birds.dark_override = -1.0
	birds.rain_override = -1.0

## Graffiti: the spots sit on bare sidewalk fronts; tagging one pays the crew's fee,
## draws a little heat and leaves the decal; walking off stops it; with nothing more
## pressing the arrow points to a gate; tagging every spot pays the bonus.
func _autotest_tags(log: Callable) -> void:
	var p := player
	var spots: Array = _placed.get("tags", [])
	_check(spots.size() >= 8 and spots.size() <= 12, "8 to 12 tag spots were placed (got %d)" % spots.size())
	if spots.size() < 2:
		return
	var crowded := 0
	for s in spots:
		var xz := Vector2(s.global_position.x, s.global_position.z)
		_check(_places.is_open(xz) and not _places.on_road(xz, 0.0), "the tag spot at %s is on open sidewalk" % xz)
		for o in spots:
			if o != s and o.global_position.distance_to(s.global_position) < s.SPACING - 0.01:
				crowded += 1
	_check(crowded == 0, "tag spots are at least %d m apart" % spots[0].SPACING)
	_calm_down()
	var spot = spots[0]
	p.global_position = spot.global_position + Vector3(0, 0.5, 0)
	await get_tree().create_timer(0.3).timeout
	log.call("tag prompt: " + spot.prompt(p))
	var cash_t := GameState.cash
	var tags_t := GameState.tags.size()
	spot.use(p)
	await get_tree().create_timer(0.5).timeout
	_check(spot.spraying() and hud.spray_bar.visible and hud.spray_bar.value > 0.0, "spraying a tag shows its progress in the HUD")
	_check(GameState.cash == cash_t and not spot.tagged, "a tag pays nothing until it's finished")
	await get_tree().create_timer(spot.SPRAY_TIME).timeout
	log.call("tagged a gate for $%d" % spot.pay)
	var witness_max: float = spot.Pedestrian.WITNESS_HEAT
	_check(spot.tagged and GameState.tags.size() == tags_t + 1 and GameState.cash == cash_t + spot.pay
		and spot.pay >= spot.PAY_MIN and spot.pay <= spot.PAY_MAX, "a finished tag pays the crew's $%d" % spot.pay)
	var hs := GameState.heat_scale
	_check(GameState.heat >= spot.HEAT * hs - 0.01 and GameState.heat <= (spot.HEAT + witness_max) * hs + 0.01,
		"a tag draws a little heat (%.1f)" % GameState.heat)
	_check(spot.gate.visible and spot._mat.get_shader_parameter("progress") == 1.0 and spot._mat.get_shader_parameter("chalk") == 0.0
		and not spot.can.visible, "the tag stays on the gate, and the chalk and spray can are gone")
	_check(spot.prompt(p) == "" and not hud.spray_bar.visible, "a tagged gate can't be tagged again, and the bar goes")
	_calm_down()
	# Walking off halfway stops the spraying, with no pay and no tag.
	var other = spots[1]
	p.global_position = other.global_position + Vector3(0, 0.5, 0)
	await get_tree().create_timer(0.3).timeout
	var cash_o := GameState.cash
	other.use(p)
	await get_tree().create_timer(0.6).timeout
	p.global_position = other.global_position + Vector3(0, 0.5, 0) + Vector3(other.REACH + 3.0, 0, 0)
	await get_tree().create_timer(0.3).timeout
	_check(not other.spraying() and not other.tagged and GameState.cash == cash_o and not hud.spray_bar.visible,
		"walking off stops a tag, unpaid")
	# With nothing more pressing, the arrow points to the nearest gate left to tag.
	for key in ["bodega", "laundromat", "pizzeria"]:
		if _placed.has(key):
			_placed[key].register = 0
	p.carry("")
	var cars = _placed.get("cars", [])
	_placed["cars"] = []  # no car left to break into, for this check
	await get_tree().process_frame
	await get_tree().process_frame
	var wp := get_tree().get_first_node_in_group("waypoint")
	_check(wp != null and wp.target == "tag", "with nothing more pressing, the waypoint points to a gate to tag (got '%s')" % (wp.target if wp else "none"))
	_placed["cars"] = cars
	# Every spot tagged pays the crew's bonus on top of the last fee.
	var cash_all := GameState.cash
	var fees := 0
	for s in spots:
		if not s.tagged:
			fees += s.pay
			s.finish()
			_calm_down()
	log.call("every spot tagged")
	_check(GameState.tags.size() == spots.size() and GameState.cash == cash_all + fees + spots[0].BONUS,
		"tagging every spot pays the fees and the $%d bonus" % spots[0].BONUS)
	_calm_down()

# ---------------------------------------------------------------- benchmark

var _bench := {"frames": 0, "usec": 0, "gpu": 0.0, "draws": 0, "last": 0}

## --bench: let the city settle for 200 frames, then average 300 frames.
func _bench_frame() -> void:
	_bench.frames += 1
	var now := Time.get_ticks_usec()
	if _bench.frames == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	elif _bench.frames > 200:
		_bench.usec += now - _bench.last
		_bench.gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		_bench.draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_bench.last = now
	if _bench.frames == 500:
		print("BENCH frame %.2f ms, gpu %.2f ms, draw calls %d" % [_bench.usec / 300000.0, _bench.gpu / 300.0, _bench.draws / 300])
		get_tree().quit()

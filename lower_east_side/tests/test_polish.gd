extends RefCounted
## Polish pass: package run times by the walk, not the straight line; debug runs
## that don't pause on focus loss; and the visual fixes below.

const GROUP := "polish"

static func run(t: SceneTree) -> void:
	_debug_runs_keep_focus(t)
	_courier_walk(t)
	t._finished.append(GROUP)

static func _debug_runs_keep_focus(t: SceneTree) -> void:
	var PauseMenu = load("res://scripts/pause_menu.gd")
	t._check(PauseMenu.pauses_on_focus_loss(false, {}), "a windowed game pauses when it loses focus")
	t._check(not PauseMenu.pauses_on_focus_loss(false, {"--screenshot": "x.png", "--pose": "lamp"}),
		"a screenshot run keeps going when another window takes focus")
	t._check(not PauseMenu.pauses_on_focus_loss(true, {}), "a headless run never pauses on focus loss")

static func _courier_walk(t: SceneTree) -> void:
	var Courier = load("res://scripts/courier.gd")
	# An L of streets: the drop-off is 141 m away as the crow flies, 200 m on foot.
	var l_shape := [[Vector2(0, 0), Vector2(100, 0), 5.0], [Vector2(100, 0), Vector2(100, 100), 5.0]]
	var g: Dictionary = Courier.street_graph(l_shape)
	var walk: float = Courier.walk_length(Vector2(0, 0), Vector2(100, 100), g)
	t._check(is_equal_approx(walk, 200.0), "a run round the corner is timed by the 200 m walk (%.1f m)" % walk)
	t._check(Courier.time_for(walk) >= walk / 8.0 + 10.0, "a sprint along the walk makes it with 10 s to spare")
	t._check(Courier.pay_for(walk) > Courier.pay_for(Vector2(100, 100).length()), "the longer walk pays more")
	t._check(is_equal_approx(Courier.walk_length(Vector2(0, 0), Vector2(60, 0), g), 60.0), "a run down one street is the straight line")
	t._check(is_equal_approx(Courier.walk_length(Vector2(0, 0), Vector2(30, 40), {}), 50.0), "with no streets known, the straight line")

	# A long chain of uneven segments: every metre counts, none is dropped by rounding.
	var chain := []
	var total := 0.0
	var p := Vector2.ZERO
	for i in 60:
		var q := p + Vector2(7.31 + i * 0.173, 0.0).rotated(0.9 if i % 2 else -0.9)
		chain.append([p, q, 5.0])
		total += p.distance_to(q)
		p = q
	var along: float = Courier.walk_length(Vector2.ZERO, p, Courier.street_graph(chain))
	t._check(absf(along - total) < 0.01, "a 60-segment walk adds up exactly (%.2f of %.2f m)" % [along, total])

	# A building standing on a street closes it to the walk.
	var building := Rect2(40, -10, 20, 20)
	var is_open := func(pt: Vector2) -> bool: return not building.has_point(pt)
	var grid := [[Vector2(0, 0), Vector2(100, 0), 5.0],  # through the building
		[Vector2(0, 0), Vector2(0, 50), 5.0], [Vector2(0, 50), Vector2(100, 50), 5.0], [Vector2(100, 50), Vector2(100, 0), 5.0]]
	var open_segs: Array = Courier.walkable_segs(grid, is_open)
	t._check(open_segs.size() == 3, "the street under the building is left out (%d of 4 kept)" % open_segs.size())
	var round_walk: float = Courier.walk_length(Vector2(0, 0), Vector2(100, 0), Courier.street_graph(open_segs, is_open))
	t._check(is_equal_approx(round_walk, 200.0), "the walk goes round the building (%.1f m)" % round_walk)
	var post := func(pt: Vector2) -> bool: return pt.distance_to(Vector2(51, 0)) > 0.5
	t._check(Courier.walkable_segs(grid.slice(0, 1), post).size() == 1, "one post on a street doesn't close it")

	# A drop-off behind a building steps out to its own street, not the nearer one through the wall.
	# The drop-off at y 12 is 12 m from the street at y 0, but a building stands in between;
	# its own street is the one at y 40.
	var wall := Rect2(-50, 2, 100, 8)
	var wall_open := func(pt: Vector2) -> bool: return not wall.has_point(pt)
	var streets := [[Vector2(-60, 0), Vector2(60, 0), 4.0], [Vector2(-60, 40), Vector2(60, 40), 4.0],
		[Vector2(-60, 0), Vector2(-60, 40), 4.0], [Vector2(60, 0), Vector2(60, 40), 4.0]]
	var behind: float = Courier.walk_length(Vector2(0, -2), Vector2(0, 12), Courier.street_graph(streets, wall_open))
	t._check(is_equal_approx(behind, 190.0), "a drop-off behind a building is walked round to (%.1f m, 14 m straight)" % behind)

extends RefCounted
## The grids that speed up the spawn-time searches (#90) find every point in reach, in
## the original order, so the tag spots and lamps a seed gives don't change.

const GROUP := "spawn_grids"

static func run(t: SceneTree) -> void:
	var G = load("res://scripts/graffiti.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 90
	var pts := []
	for i in 400:
		pts.append(Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200)))
	var cell := 12.0
	var g: Dictionary = G.grid_of(pts, cell, func(p): return p)
	var missed := 0
	var ordered := true
	for j in 60:
		var at := Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200))
		var near: PackedInt32Array = G.grid_near(g, cell, at)
		for k in range(1, near.size()):
			ordered = ordered and near[k - 1] < near[k]
		for i in pts.size():
			if pts[i].distance_to(at) < cell and not near.has(i):
				missed += 1
	t._check(missed == 0, "the grid finds every point within a cell's reach (%d missed)" % missed)
	t._check(ordered, "and gives them in their original order, so ties resolve as before")
	t._finished.append(GROUP)

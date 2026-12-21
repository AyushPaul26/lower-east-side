extends RefCounted
## The rules the hustles share (scripts/street_rules.gd, #78): a cop is within a
## distance or not, "too hot" starts at heat level 2, and a crime adds its heat,
## scares walkers within 12 m and adds the witness heat once if anyone is within 8 m.

const GROUP := "street_rules"
const StreetRules := preload("res://scripts/street_rules.gd")
const Ped := preload("res://scripts/pedestrian.gd")

static func _walker(t: SceneTree, at: Vector3) -> Node3D:
	var w: Node3D = Ped.new()
	t.root.add_child(w)
	w.start(PackedVector2Array([Vector2(-100, 0), Vector2(100, 0)]), 5.0, 0, 1.0, 1, 100.0)
	w.position = at
	return w

static func run(t: SceneTree) -> void:
	var state: Node = t.root.get_node("GameState")
	var saved := [state.heat, state.heat_scale]
	state.heat_scale = 1.0

	t._check(StreetRules.LAY_LOW_COP_DIST == 15.0 and StreetRules.SPRAY_COP_DIST == 15.0, "laying low and spraying stop at 15 m")
	t._check(StreetRules.PICKPOCKET_COP_DIST == 25.0, "a shout carries 25 m")

	var cop := Node3D.new()
	t.root.add_child(cop)
	var cops := [cop]
	cop.global_position = Vector3(14.9, 0, 0)
	t._check(StreetRules.cop_within(Vector3.ZERO, 15.0, cops), "a cop at 14.9 m is within 15")
	cop.global_position = Vector3(15.1, 0, 0)
	t._check(not StreetRules.cop_within(Vector3.ZERO, 15.0, cops), "a cop at 15.1 m is not")
	t._check(not StreetRules.cop_within(Vector3.ZERO, 15.0, []), "no cops, none within")
	cop.queue_free()

	state.heat = 0.0
	t._check(not StreetRules.too_hot(), "no heat is not too hot")
	state.heat = 80.0
	t._check(StreetRules.too_hot() == (state.heat_level() >= 2), "too hot follows heat level 2")
	t._check(StreetRules.too_hot(), "heavy heat is too hot")

	# A crime with one walker at 7 m: heat plus the witness heat, exactly once.
	state.heat = 0.0
	var w := _walker(t, Vector3(7, 0, 0))
	var seen: bool = StreetRules.crime(t, Vector3.ZERO, 14.0)
	t._check(seen, "a walker at 7 m saw it")
	t._check(is_equal_approx(state.heat, 14.0 + Ped.WITNESS_HEAT), "heat plus witness heat once (%.1f)" % state.heat)
	t._check(w.fleeing(), "the witness runs")
	w.free()

	# A walker at 10 m runs but did not see: no witness heat.
	state.heat = 0.0
	var far := _walker(t, Vector3(10, 0, 0))
	seen = StreetRules.crime(t, Vector3.ZERO, 14.0)
	t._check(not seen and is_equal_approx(state.heat, 14.0), "a walker at 10 m runs but is no witness")
	t._check(far.fleeing(), "the walker at 10 m runs")
	far.free()

	state.heat = saved[0]
	state.heat_scale = saved[1]
	t._finished.append(GROUP)

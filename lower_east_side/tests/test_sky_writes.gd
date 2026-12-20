extends RefCounted
## The sky material and the street-sign labels are written only when their value moves
## enough to see (#89): each sky write rebuilds the sky's reflection maps and each sign
## write rebuilds the label's mesh, and both used to happen every frame.

const GROUP := "sky_writes"

static func run(t: SceneTree) -> void:
	var DN = load("res://scripts/day_night.gd")
	t._check(DN.needs_write(-1.0, 0.5, 0.01), "a value never written is written")
	t._check(not DN.needs_write(0.5, 0.5, 0.01), "the same value isn't written again")
	t._check(not DN.needs_write(0.5, 0.505, 0.01), "a change below the step waits")
	t._check(DN.needs_write(0.5, 0.511, 0.01), "a change of a step is written")
	t._check(DN.needs_write(0.995, 1.0, 0.01) and DN.needs_write(0.004, 0.0, 0.01), "full night and full day always land exactly")

	var plate := Label3D.new()
	plate.add_to_group("street_sign_text")
	t.root.add_child(plate)
	var env := Environment.new()
	env.sky = Sky.new()
	var pm := PanoramaSkyMaterial.new()
	env.sky.sky_material = pm
	var dn: Node = DN.new()
	dn.setup(DirectionalLight3D.new(), env, null)
	t.root.add_child(dn)
	dn.apply(0.3)
	var m1 := plate.modulate
	var e1 := pm.energy_multiplier
	dn.apply(0.303)
	t._check(plate.modulate == m1 and pm.energy_multiplier == e1, "a frame's worth of dusk changes neither the signs nor the sky")
	dn.apply(0.35)
	t._check(plate.modulate != m1 and pm.energy_multiplier < e1, "a visible step of dusk updates both")
	# A shower dims the sky through day_night, once, rather than compounding every frame.
	var e2 := pm.energy_multiplier
	dn.weather_sky = 0.5
	dn.apply(0.35)
	t._check(is_equal_approx(pm.energy_multiplier, e2 * 0.5), "a shower halves the sky's brightness (%.3f)" % pm.energy_multiplier)
	dn.apply(0.35)
	t._check(is_equal_approx(pm.energy_multiplier, e2 * 0.5), "and keeps it there, frame after frame")
	dn.weather_sky = 1.0
	dn.apply(0.0)
	dn.free()
	plate.free()
	t._finished.append(GROUP)

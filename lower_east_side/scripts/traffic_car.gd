extends AnimatableBody3D
## A car driving the street network: follows one street polyline in its right-hand lane,
## U-turns at the end, slows for the player and for the car ahead.

const StreetLights := preload("res://scripts/street_lights.gd")
const LENGTH := 4.4
const CRUISE := 8.5  # m/s, about 19 mph: side-street traffic
const LOOKAHEAD := 9.0
const BEAM := 8.0  # how far ahead the headlights light the road

## How lit the car lights are, 0 by day to 1 at night. day_night.gd sets it through lights_on().
static var lit := 0.0
static var _light_mats := []  # headlights, tail lights, beam on the road: shared by every car

## Sets every car's headlights and tail lights, from 0 (day, off) to 1 (night).
static func lights_on(d: float) -> void:
	if (d > 0.01) != (lit > 0.01):
		# Switch the car lights on or off: by day they draw nothing at all.
		var tree := Engine.get_main_loop() as SceneTree
		if tree:
			for c in tree.get_nodes_in_group("traffic"):
				if c.light_mesh:
					c.light_mesh.visible = d > 0.01
	lit = d
	var m := light_materials()
	m[0].emission_energy_multiplier = 4.0 * d
	m[1].emission_energy_multiplier = 3.0 * d
	m[2].albedo_color = Color(0.6 * d, 0.55 * d, 0.45 * d)  # additive: alpha stays 1

static func light_materials() -> Array:
	if _light_mats.is_empty():
		for c in [Color(1.0, 0.95, 0.82), Color(1.0, 0.08, 0.04)]:
			var m := StandardMaterial3D.new()
			m.albedo_color = c * 0.5
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 0.0
			_light_mats.append(m)
		var beam := StandardMaterial3D.new()
		beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		beam.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.albedo_texture = StreetLights.radial_glow(Vector2(0.5, 0.0), Vector2(0.5, 1.0))
		beam.albedo_color = Color.BLACK
		_light_mats.append(beam)
	return _light_mats

var path: PackedVector2Array  # street centreline
var half_width := 5.0
var _seg := 0
var _t := 0.0  # metres along the current segment
var _dir := 1  # 1 = forwards along path, -1 = backwards
var _speed := 0.0
var _engine: AudioStreamPlayer3D
var player: Node3D
var bounds := Rect2()  # turn around when leaving this (the built-up area)
var network: Array = []  # every drivable street: [{pts, w}], for turning at corners
var light_mesh: MeshInstance3D  # headlights, tail lights and their beam, shown only after dark

func _ready() -> void:
	add_to_group("traffic")
	sync_to_physics = false
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.4, LENGTH)
	col.shape = box
	col.position.y = 0.7
	add_child(col)
	var model := Art.car_model()
	var body := AABB(Vector3(-0.95, 0.0, -LENGTH * 0.5), box.size)
	if model:
		var holder := Node3D.new()
		holder.add_child(model)
		Art.fit(holder, LENGTH)
		add_child(holder)
		var fitted := Art._aabb(holder, Transform3D.IDENTITY)  # in car space
		if fitted.size != Vector3.ZERO:
			body = fitted
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		mi.mesh = bm
		mi.position.y = 0.7
		add_child(mi)
	light_mesh = MeshInstance3D.new()
	light_mesh.mesh = car_lights(body)
	light_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light_mesh.visible = lit > 0.01
	add_child(light_mesh)
	var s: AudioStream = Art.res(Art.SFX + "engine.ogg")
	if s:
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_engine = AudioStreamPlayer3D.new()
		_engine.stream = s
		_engine.unit_size = 5.0
		_engine.max_distance = 45.0
		_engine.volume_db = -12.0
		add_child(_engine)
		_engine.play(randf() * 6.0)
	_speed = CRUISE

## One mesh for a car's lights, fitted to its body (car space, +Z forward): two
## headlights on the front, two tail lights on the back, and the beam on the road.
static func car_lights(body: AABB) -> ArrayMesh:
	var mats := light_materials()
	var y := body.position.y + body.size.y * 0.3
	var x := body.size.x * 0.32
	var cx := body.position.x + body.size.x * 0.5
	var front := body.end.z + 0.01
	var back := body.position.z - 0.01
	var mesh := ArrayMesh.new()
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.38, 0.18, 0.04)
	for k in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sx in [-1.0, 1.0]:
			st.append_from(lamp, 0, Transform3D(Basis(), Vector3(cx + sx * x, y, front if k == 0 else back)))
		st.commit(mesh)
		mesh.surface_set_material(k, mats[k])
	# The beam: a quad on the road ahead, brightest at the bumper. The car sits at
	# y 0.08 on the street, so 0.04 up puts the beam just above the asphalt.
	var hw := body.size.x * 0.75
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(cx - hw, 0.04, front), Vector3(cx + hw, 0.04, front),
		Vector3(cx + hw * 1.6, 0.04, front + BEAM), Vector3(cx - hw * 1.6, 0.04, front + BEAM)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[i])
		st.add_vertex(corners[i])
	st.commit(mesh)
	mesh.surface_set_material(2, mats[2])
	return mesh

func start(p: PackedVector2Array, hw: float, seg: int, dir: int) -> void:
	path = p
	half_width = hw
	_seg = seg
	_dir = dir
	_t = 0.0
	_apply()

func distance_along() -> float:
	# Metres travelled along the current segment.
	return _t

func seg_ends() -> Array:
	# [start, end] of the current segment, in driving order.
	var a := path[_seg]
	var b := path[_seg + 1]
	return [a, b] if _dir == 1 else [b, a]

func _apply() -> void:
	var e := seg_ends()
	var a: Vector2 = e[0]
	var b: Vector2 = e[1]
	var fwd := (b - a).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	# Parked cars sit 1.6 m in from the curb; keep clear of them.
	var lane: float = clamp(half_width - 3.6, 1.3, 3.5)
	var p := a + fwd * _t + right * lane
	global_position = Vector3(p.x, 0.08, p.y)
	var want := atan2(fwd.x, fwd.y)
	rotation.y = lerp_angle(rotation.y, want, 0.25)

func _blocked() -> bool:
	var e := seg_ends()
	var d2: Vector2 = (e[1] - e[0]).normalized()
	var fwd := Vector3(d2.x, 0, d2.y)
	var here := global_position
	var check := func(other: Vector3) -> bool:
		var to := other - here
		to.y = 0
		var ahead := to.dot(fwd)
		var side := (to - fwd * ahead).length()
		return ahead > 0.5 and ahead < LOOKAHEAD and side < 2.2
	if player and check.call(player.global_position):
		return true
	for c in get_tree().get_nodes_in_group("traffic"):
		if c != self and check.call(c.global_position):
			return true
	for c in get_tree().get_nodes_in_group("cops"):
		if check.call(c.global_position):
			return true
	return false

func _next_street() -> void:
	# At the end of this OSM way: carry on along another street that starts here,
	# preferring not to double back. U-turn only at a real dead end.
	var end_p: Vector2 = path[path.size() - 1] if _dir == 1 else path[0]
	var e := seg_ends()
	var heading: Vector2 = (e[1] - e[0]).normalized()
	var opts := []
	for st in network:
		var pts: PackedVector2Array = st.pts
		if pts == path:
			continue
		for k in pts.size():
			if pts[k].distance_to(end_p) > 3.0:
				continue
			# Either way along the other street, from the shared corner.
			if k < pts.size() - 1 and (pts[k + 1] - pts[k]).normalized().dot(heading) > -0.5:
				opts.append([st, 1, k])
			if k > 0 and (pts[k - 1] - pts[k]).normalized().dot(heading) > -0.5:
				opts.append([st, -1, k - 1])
	if opts.is_empty():
		_dir = -_dir
		return
	var o = opts[randi() % opts.size()]
	path = o[0].pts
	half_width = o[0].w * 0.5
	_dir = o[1]
	_seg = o[2]

## True if driving along segment e (from seg_ends()) takes the car further from the city.
func _heading_out(e: Array, here: Vector2) -> bool:
	return (e[1] - e[0]).dot(bounds.get_center() - here) < 0.0

func _physics_process(delta: float) -> void:
	if path.size() < 2:
		return
	var target := 0.0 if _blocked() else CRUISE
	_speed = move_toward(_speed, target, (14.0 if target < _speed else 3.0) * delta)
	_t += _speed * delta
	var e := seg_ends()
	var seg_len: float = e[0].distance_to(e[1])
	while _t > seg_len:
		_t -= seg_len
		var next := _seg + _dir
		if next < 0 or next >= path.size() - 1:
			_next_street()
		else:
			_seg = next
		e = seg_ends()
		seg_len = e[0].distance_to(e[1])
	var here := Vector2(global_position.x, global_position.z)
	if bounds.has_area() and not bounds.has_point(here) and _t > 1.0 and _heading_out(e, here):
		# Past the edge of the city: U-turn in place, back the way we came. Once turned,
		# the car heads back in, so this doesn't fire again while it is still outside.
		_t = maxf(seg_len - _t, 0.0)
		_dir = -_dir
	_apply()
	if _engine:
		_engine.pitch_scale = 0.7 + 0.5 * (_speed / CRUISE)

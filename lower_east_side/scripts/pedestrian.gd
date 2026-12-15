extends Node3D
## Someone walking the sidewalk of a drivable street, parallel to the curb. Turns
## back at the end of the street or where the sidewalk runs into a building, waits
## while the player stands in the way, and moves to a street near the player when
## left far behind. A break-in or a chase close by sends them running along the
## sidewalk, away from the trouble, for a few seconds; one who saw a break-in from
## close by is a witness and adds a little heat. Each carries a wallet the player
## can lift from behind (pickpocket.gd). No collisions.

const SPEED := 1.4  # m/s, a stroll
const CURB := 1.8  # metres outside the roadway edge
const RESPAWN_DIST := 110.0  # this far from the player, move to a street near them
const NEAR_MIN := 40.0
const NEAR_MAX := 90.0
const LOOK := 1.0  # metres ahead checked for a building before each step
const RUN_SPEED := 4.0  # m/s, running from trouble
const SCARE_DIST := 12.0  # a crime or chase this close sends a walker running
const FLEE_TIME := 4.0  # seconds a scared walker runs before strolling again
const WITNESS_DIST := 8.0  # a walker this close to a break-in saw it
const WITNESS_HEAT := 5.0  # extra heat for a break-in with witnesses, before heat_scale
const CHASE_CHECK := 0.5  # seconds between looks for a chase going past
const RESPAWN_RETRY := 0.5  # seconds between tries for a spot near the player
const CLOTHES := [Color(0.55, 0.12, 0.1), Color(0.12, 0.25, 0.5), Color(0.2, 0.35, 0.2), Color(0.6, 0.55, 0.45),
	Color(0.15, 0.15, 0.17), Color(0.45, 0.3, 0.5), Color(0.7, 0.45, 0.15), Color(0.85, 0.85, 0.82)]

var path: PackedVector2Array  # street centreline
var half_width := 5.0
var side := 1.0  # 1 = right of the centreline going forwards, -1 = left
var player: Node3D
var network: Array = []  # every drivable street: [{pts, w}], for respawning
var open_check := Callable()  # (Vector2) -> bool: no building there; empty = all open
var rng := RandomNumberGenerator.new()

var _seg := 0
var _t := 0.0  # metres along the current segment, from path[_seg]
var _dir := 1  # 1 = forwards along path, -1 = backwards
var _model: Node3D
var _anim := -1.0  # speed scale of the current animation; -1 = idle
var _flee := 0.0  # seconds of running left
var _chase_t := 0.0
var _respawn_t := 0.0
var pickpocket: Area3D  # pickpocket.gd: lift this walker's wallet with E

## Sends every walker within scare_dist of at running, and returns how many were
## within WITNESS_DIST: those saw it. skip (a pickpocket's victim) is left out.
static func react_to_crime(tree: SceneTree, at: Vector3, scare_dist := SCARE_DIST, skip: Node = null) -> int:
	var seen := 0
	for w in tree.get_nodes_in_group("pedestrians"):
		if w == skip:
			continue
		var d := Vector2(w.position.x - at.x, w.position.z - at.z).length()
		if d <= scare_dist:
			w.scare(at)
			if d <= WITNESS_DIST:
				seen += 1
	return seen

## A point on the sidewalk: t metres from a towards b, CURB metres outside the
## roadway edge on the given side.
static func sidewalk_point(a: Vector2, b: Vector2, t: float, half_w: float, s: float) -> Vector2:
	var fwd := (b - a).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	return a + fwd * t + right * s * (half_w + CURB)

## A random sidewalk spot NEAR_MIN..NEAR_MAX (or min_d..max_d) from from, as
## {pts, w, seg, t, side}, or {} if no street is in range.
static func pick_spot(net: Array, from: Vector2, r: RandomNumberGenerator, min_d := NEAR_MIN, max_d := NEAR_MAX) -> Dictionary:
	var cands := []
	for street in net:
		var pts: PackedVector2Array = street.pts
		for i in pts.size() - 1:
			var seg_len := pts[i].distance_to(pts[i + 1])
			var t := 2.0
			while t < seg_len - 2.0:
				for s in [1.0, -1.0]:
					var d := sidewalk_point(pts[i], pts[i + 1], t, street.w * 0.5, s).distance_to(from)
					if d >= min_d and d <= max_d:
						cands.append({"pts": pts, "w": street.w, "seg": i, "t": t, "side": s})
				t += 10.0
	if cands.is_empty():
		return {}
	return cands[r.randi() % cands.size()]

func _ready() -> void:
	add_to_group("pedestrians")
	var top: Color = CLOTHES[rng.randi() % CLOTHES.size()]
	var legs: Color = CLOTHES[rng.randi() % CLOTHES.size()]
	_model = Art.person({"Azul": top, "Blanco": legs, "Negro": Color(0.08, 0.07, 0.06)}, rng.randf_range(1.65, 1.9))
	if _model:
		add_child(_model)
		Art.animate(_model, false)
	pickpocket = load("res://scripts/pickpocket.gd").new()
	pickpocket.victim = self
	add_child(pickpocket)

func start(pts: PackedVector2Array, hw: float, seg: int, s: float, dir: int, t := -1.0) -> void:
	path = pts
	half_width = hw
	side = s
	_seg = clampi(seg, 0, path.size() - 2)
	_dir = 1 if dir >= 0 else -1
	_t = t if t >= 0.0 else (0.0 if _dir == 1 else _seg_len())
	_flee = 0.0
	_place()

## Runs from at along the sidewalk for FLEE_TIME. A walker already running keeps
## its way, so one that has turned back at a wall doesn't run into it again.
func scare(at: Vector3) -> void:
	if path.size() < 2:
		return
	if _flee <= 0.0:
		var fwd := path[_seg + 1] - path[_seg]
		var away := Vector2(position.x - at.x, position.z - at.z)
		_dir = 1 if away.dot(fwd) >= 0.0 else -1
		_place()
	_flee = FLEE_TIME

func fleeing() -> bool:
	return _flee > 0.0

func _seg_len() -> float:
	return path[_seg].distance_to(path[_seg + 1])

func _open(seg: int) -> bool:
	if not open_check.is_valid():
		return true
	var a := path[seg]
	var b := path[seg + 1]
	return open_check.call(sidewalk_point(a, b, a.distance_to(b) * 0.5, half_width, side))

## Walks dist metres along the sidewalk, turning back at the end of the street,
## before a stretch whose sidewalk runs into a building, or LOOK metres short of
## a building part way along.
func advance(dist: float) -> void:
	var was := [_seg, _t, _dir]
	_step(dist)
	if open_check.is_valid() and not (_open_at(_t) and _open_at(_t + _dir * LOOK)):
		_seg = was[0]
		_t = was[1]
		_dir = -was[2]
	_place()

func _open_at(t: float) -> bool:
	var a := path[_seg]
	var b := path[_seg + 1]
	return open_check.call(sidewalk_point(a, b, clampf(t, 0.0, a.distance_to(b)), half_width, side))

func _step(dist: float) -> void:
	_t += dist * _dir
	if _dir == 1 and _t > _seg_len():
		if _seg + 1 < path.size() - 1 and _open(_seg + 1):
			_t -= _seg_len()
			_seg += 1
			_t = minf(_t, _seg_len())
		else:
			_t = _seg_len()
			_dir = -1
	elif _dir == -1 and _t < 0.0:
		if _seg > 0 and _open(_seg - 1):
			var over := -_t
			_seg -= 1
			_t = maxf(_seg_len() - over, 0.0)
		else:
			_t = 0.0
			_dir = 1

## The way the walker is facing, on the ground plane.
func heading3() -> Vector3:
	var f := (path[_seg + 1] - path[_seg]).normalized() * _dir
	return Vector3(f.x, 0, f.y)

## True if pos is right in front of the walker (within 1.2 m ahead, 0.6 m to the side).
func blocked_by(pos: Vector3) -> bool:
	var d := pos - position
	d.y = 0.0
	var f := heading3()
	var ahead := d.dot(f)
	var across := absf(d.dot(Vector3(-f.z, 0, f.x)))
	return ahead > 0.0 and ahead < 1.2 and across < 0.6

func _place() -> void:
	var p := sidewalk_point(path[_seg], path[_seg + 1], _t, half_width, side)
	position = Vector3(p.x, 0.0, p.y)
	var f := heading3()
	rotation.y = atan2(f.x, f.z)

func _physics_process(delta: float) -> void:
	if path.size() < 2:
		return
	if player and not network.is_empty():
		var pp := Vector2(player.global_position.x, player.global_position.z)
		if Vector2(position.x, position.z).distance_to(pp) > RESPAWN_DIST:
			# Scanning every street is slow, so a walker with no open spot waits before trying again.
			_respawn_t -= delta
			if _respawn_t > 0.0:
				return
			_respawn_t = RESPAWN_RETRY
			var spot := pick_spot(network, pp, rng)
			if not spot.is_empty() and (not open_check.is_valid() or open_check.call(
					sidewalk_point(spot.pts[spot.seg], spot.pts[spot.seg + 1], spot.t, spot.w * 0.5, spot.side))):
				start(spot.pts, spot.w * 0.5, spot.seg, spot.side, 1 if rng.randf() < 0.5 else -1, spot.t)
			return
	_chase_t -= delta
	if player and _chase_t <= 0.0:
		_chase_t = CHASE_CHECK
		if chased_near(player.global_position):
			scare(player.global_position)
	var speed := SPEED
	if _flee > 0.0:
		_flee -= delta
		speed = RUN_SPEED
	elif player and blocked_by(player.global_position):
		speed = 0.0
	if speed > 0.0:
		advance(speed * delta)
	var anim := -1.0 if speed == 0.0 else (0.45 if speed == SPEED else 1.0)
	if _model and anim != _anim:
		Art.animate(_model, anim > 0.0, anim if anim > 0.0 else 1.0)
	_anim = anim

## True if cops are chasing the player and the player is within SCARE_DIST.
func chased_near(pos: Vector3) -> bool:
	if GameState.heat_level() < 2 or not is_inside_tree() or get_tree().get_nodes_in_group("cops").is_empty():
		return false
	return Vector2(position.x - pos.x, position.z - pos.z).length() <= SCARE_DIST

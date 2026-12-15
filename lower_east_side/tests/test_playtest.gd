extends RefCounted
## Playtest polish of round 3: traffic only stops and honks for a player out on the
## road, not on the sidewalk past a T-junction.

const GROUP := "playtest"
const Car := preload("res://scripts/traffic_car.gd")

static func run(t: SceneTree) -> void:
	_horn_sidewalk(t)
	t._finished.append(GROUP)

## A street along x ending at a T-junction with a street along z at x = 50, both 10 m wide.
static func _horn_sidewalk(t: SceneTree) -> void:
	var a := {"pts": PackedVector2Array([Vector2(-50, 0), Vector2(50, 0)]), "w": 10.0}
	var b := {"pts": PackedVector2Array([Vector2(50, -50), Vector2(50, 50)]), "w": 10.0}
	var net := [a, b]
	t._check(Car.on_roadway(Vector2(0, 2), net) and Car.on_roadway(Vector2(52, 20), net), "the middle of a street is roadway")
	t._check(not Car.on_roadway(Vector2(0, 6.2), net) and not Car.on_roadway(Vector2(56.2, 1.4), net), "the sidewalk is not roadway")
	var car: Node3D = Car.new()
	t.root.add_child(car)
	car.set_physics_process(false)
	car.network = net
	car.start(a.pts, 5.0, 0, 1)
	car._t = 98.0  # x = 48, in the right-hand lane, 2 m short of the corner
	car._apply()
	var p := Node3D.new()
	t.root.add_child(p)
	car.player = p
	var lane_z: float = car.global_position.z
	p.global_position = Vector3(56.2, 0.0, lane_z)  # far sidewalk of the T, straight ahead
	t._check(car._blocker() == Car.BLOCK_NONE, "a player on the far sidewalk of a T-junction doesn't hold a car up (and so isn't honked at)")
	p.global_position = Vector3(53.0, 0.0, lane_z)  # out on the cross street
	t._check(car._blocker() == Car.BLOCK_PLAYER, "a player out on the road ahead still holds the car up")
	p.global_position = Vector3(44.0, 0.0, lane_z)  # behind the car
	t._check(car._blocker() == Car.BLOCK_NONE, "crossing behind a car doesn't hold it up")
	car.free()
	p.free()

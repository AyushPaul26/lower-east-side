extends RefCounted
## Broken-into cars are saved with the run, so quitting and continuing doesn't skip
## the 75 s wait (#83). The round trip itself is in --continue-check.

const GROUP := "saved_cars"

static func run(t: SceneTree) -> void:
	var M = load("res://scripts/main.gd")
	t._check(M.saved_cars({}).is_empty(), "a save from before #83 has every car ready")
	t._check(M.saved_cars({"cars": {"0": 40.0, "3": 12}}) == {0: 40.0, 3: 12.0}, "saved cars load by index")
	var bad: Dictionary = M.saved_cars({"cars": {"x": 5.0, "1": "soon", "2": -4.0, "-1": 9.0, "4": 1e9}})
	t._check(bad == {4: 75.0}, "bad entries are dropped and the wait is capped at 75 s (%s)" % bad)
	t._check(M.saved_cars({"cars": [1, 2]}).is_empty(), "a list instead of a map loads as no cars")
	var car: Node3D = load("res://scripts/car_target.gd").new()
	t.root.add_child(car)
	t._check(car.time_left() == 0.0, "a fresh car is ready")
	car.restore_looted(30.0)
	t._check(car.looted and is_equal_approx(car.time_left(), 30.0), "a restored car is looted with its time left")
	car.free()
	t._finished.append(GROUP)

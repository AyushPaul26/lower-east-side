extends RefCounted
## Which debug switches let a run read and write the player's save (#63): a benchmark
## or a screenshot must never continue or overwrite the real run.

const GROUP := "save_switches"

static func run(t: SceneTree) -> void:
	var M = load("res://scripts/main.gd")
	t._check(M.saves_run({}), "a normal launch reads and writes the save")
	t._check(M.saves_run({"--continue-check": true}), "--continue-check saves (to its scratch file)")
	for s in ["--bench", "--time", "--rain", "--autotest", "--screenshot", "--pose", "SIGNPROBE"]:
		t._check(not M.saves_run({s: true}), "%s never touches the player's save" % s)
	t._check(not M.saves_run({"--bench": true, "--time": "night"}), "-Bench -Time night never touches the save")
	# --seed=N replays a run's weather, alarms, tags and fence item (#96, #77); anything but a whole number is ignored.
	t._check(M.seed_switch({"--seed": "12345"}) == 12345, "--seed=12345 picks that seed")
	t._check(M.seed_switch({}) == -1 and M.seed_switch({"--seed": "abc"}) == -1 and M.seed_switch({"--seed": true}) == -1
		and M.seed_switch({"--seed": "-4"}) == -1, "no seed, or a bad one, means a random run")
	t._finished.append(GROUP)

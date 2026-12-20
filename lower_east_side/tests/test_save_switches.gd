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
	t._finished.append(GROUP)

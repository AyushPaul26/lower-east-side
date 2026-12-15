extends RefCounted
## Checks that run_tests.gd picks up test_*.gd files. Copy this shape for a new group.

const GROUP := "test_files"

static func run(t: SceneTree) -> void:
	t._check(true, "test_*.gd files are run by run_tests.gd")
	t._finished.append(GROUP)

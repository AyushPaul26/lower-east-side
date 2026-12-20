extends RefCounted
## Debug switches only work in debug builds (#11). Every script must get them from
## DebugTools.read_switches(), which is empty in a release build, never from the raw
## command line: the patrol-car pose once did, and stayed live in releases (#81).

const GROUP := "release_switches"

static func run(t: SceneTree) -> void:
	var readers: Array[String] = []
	for f in DirAccess.get_files_at("res://scripts"):
		if not f.ends_with(".gd") or f == "debug_tools.gd":
			continue
		var src := FileAccess.get_file_as_string("res://scripts/" + f)
		if "get_cmdline_user_args" in src or "get_cmdline_args" in src:
			readers.append(f)
	t._check(readers.is_empty(), "only debug_tools.gd reads the command line (also: %s)" % ", ".join(readers))
	var CD = load("res://scripts/cop_director.gd")
	var cd: Node = CD.new()
	t._check(cd.pose == "", "the patrol car has no screenshot pose unless main.gd passes one")
	cd.free()
	t._finished.append(GROUP)

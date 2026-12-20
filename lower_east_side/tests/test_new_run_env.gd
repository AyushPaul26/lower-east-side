extends RefCounted
## A new run must start from the scene's own light and fog, not from the last run's
## night or rain (#64). day_night.gd and weather.gd write into the WorldEnvironment's
## Environment every frame; if two instances of main.tscn share it, the next run
## captures an already dark, foggy "day" as its baseline.

const GROUP := "new_run_env"

static func run(t: SceneTree) -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var a: Node = scene.instantiate()
	var env_a: Environment = a.get_node("WorldEnvironment").environment
	var exposure: float = env_a.tonemap_exposure
	var fog: float = env_a.fog_density
	# What a night in the rain leaves behind.
	env_a.tonemap_exposure = exposure * 0.3
	env_a.fog_density = fog * 5.0
	# New run: the scene is loaded again while the old one is still alive.
	var b: Node = load("res://scenes/main.tscn").instantiate()
	var env_b: Environment = b.get_node("WorldEnvironment").environment
	t._check(env_b != env_a, "each run gets its own Environment")
	t._check(is_equal_approx(env_b.tonemap_exposure, exposure) and is_equal_approx(env_b.fog_density, fog),
		"a new run starts from the scene's exposure and fog (%.2f, %.4f)" % [env_b.tonemap_exposure, env_b.fog_density])
	a.free()
	b.free()
	t._finished.append(GROUP)

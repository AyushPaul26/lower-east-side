extends Node
## Keeps the number of cops on foot in line with the heat level: once a second it
## sends extra cops away (farthest first) or brings one in near the player.

const Cop := preload("res://scripts/cop.gd")

var player: CharacterBody3D
var city: Node3D  # cops are added here
var places  # placement.gd, set once the city is built
var verbose := false  # print each spawn (the autotest reads it)

var _t := 0.0

func _physics_process(delta: float) -> void:
	_t += delta
	if _t > 1.0:
		_t = 0.0
		_process_cops()

func _process_cops() -> void:
	var want: int = [0, 0, 2, 4][GameState.heat_level()]
	var cops := get_tree().get_nodes_in_group("cops")
	if cops.size() > want:
		cops.sort_custom(func(a, b): return a.global_position.distance_to(player.global_position) > b.global_position.distance_to(player.global_position))
		for i in cops.size() - want:
			cops[i].queue_free()
	elif cops.size() < want and places != null and not places.street_samples.is_empty():
		var samples: Array = places.street_samples
		var pp := Vector2(player.global_position.x, player.global_position.z)
		# First choice: a spot 18-45 m away with a clear line of sight, so the cop
		# walks into view down your street. Fall back to anywhere nearby.
		var spot = null
		for tries in 60:
			var s = samples[randi() % samples.size()]
			var d: float = s.p.distance_to(pp)
			if d > 18 and d < 45 and places.is_open(s.p) and _can_see(s.p, player.global_position):
				spot = s.p
				break
		if spot == null:
			for tries in 30:
				var s = samples[randi() % samples.size()]
				var d: float = s.p.distance_to(pp)
				if d > 25 and d < 70 and places.is_open(s.p):
					spot = s.p
					break
		if spot != null:
			var cop := Cop.new()
			cop.target = player
			city.add_child(cop)
			cop.global_position = Vector3(spot.x, 1.0, spot.y)
			GameState.toast.emit("Police on the block.")
			if verbose:
				print("cop spawn dist=%.1f" % spot.distance_to(pp))

func _can_see(from: Vector2, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(Vector3(from.x, 1.5, from.y), to + Vector3(0, 0.5, 0))
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

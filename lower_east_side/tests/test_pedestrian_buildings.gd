extends RefCounted

const GROUP := "pedestrian_buildings"
const CityBuilder := preload("res://scripts/city_builder.gd")
const Placement := preload("res://scripts/placement.gd")

static func run(t: SceneTree) -> void:
	var city := Node3D.new()
	t.root.add_child(city)
	var builder := CityBuilder.new()
	var outline := []
	for p: Vector2 in [Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10), Vector2(0, 0)]:
		outline.append({
			"lat": builder._lat0 - p.y / builder.M_PER_LAT,
			"lon": builder._lon0 + p.x / builder._m_per_lon,
		})
	builder.build({"elements": [
		{"type": "way", "id": 1, "tags": {"building": "yes"}, "geometry": outline},
	]}, city)
	var places := Placement.new(city.get_world_3d(), builder.roads, [])
	var actor := CharacterBody3D.new()
	actor.position = Vector3(15, 1, 5)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	actor.add_child(shape)
	city.add_child(actor)
	await t.physics_frame
	await t.physics_frame

	t._check(not places.is_under_building(Vector2(15, 5)), "a dynamic body on open ground is not a building")
	t._check(places.is_under_building(Vector2(5, 5)), "the mapped building remains blocked")
	t._check(not places.is_under_building(Vector2(12, 5)), "bare ground is not a building")
	t._check(not places.is_open(Vector2(15, 5)), "general placement still detects the dynamic body")
	t._check(not places.ray(Vector3(5, 150, 5), Vector3(5, 0, 5)).is_empty(),
		"normal layer-one rays still detect the mapped building")
	city.free()
	t._finished.append(GROUP)

extends RefCounted
## Every place from its own generator on a fixed world (#77): a place's generator is
## the same on every launch and differs from every other place's, the catalog covers
## the start and every business, and the waypoint copes with a business left off the map.

const GROUP := "places"

static func run(t: SceneTree) -> void:
	var World = load("res://scripts/world/world.gd")
	var PlaceCatalog = load("res://scripts/catalog/places.gd")
	var BusinessCatalog = load("res://scripts/catalog/businesses.gd")
	var W = load("res://scripts/waypoint.gd")
	var gs: Node = t.root.get_node("GameState")

	var a: int = World.rng_for("bodega").randi()
	var b: int = World.rng_for("bodega").randi()
	t._check(a == b, "a place's generator is the same every launch")
	t._check(World.rng_for("bodega").randi() != World.rng_for("fence").randi(), "places have their own generators")
	# Pinned, so CI (Godot 4.5 and 4.7) catches an engine whose hash would give players another map.
	t._check(World.SEED != 1 or a == 3676628684, "the bodega's generator gives the same numbers on every Godot version (%d)" % a)
	t._check(World.rng_for("car_0").randi() != World.rng_for("car_1").randi(), "each parked car has its own generator")
	var run_seed_before: int = gs.run_seed
	gs.run_seed = run_seed_before + 1
	t._check(World.rng_for("bodega").randi() == a, "a run's seed moves no place")
	gs.run_seed = run_seed_before

	var ids: Array = PlaceCatalog.ALL.map(func(p): return p.id)
	t._check(ids.has("start"), "the player start is a place")
	t._check(ids[0] == "start", "the start is placed first, since every distance is measured from it")
	var unique := {}
	for id in ids:
		unique[id] = true
	t._check(unique.size() == ids.size(), "place ids are unique")
	var fields_ok := true
	for p in PlaceCatalog.ALL:
		fields_ok = fields_ok and p.has_all(["id", "kind", "min_d", "max_d", "spacing", "gap", "min_free"]) \
			and p.kind in ["business", "hustle", "contact", "start", "cars"] and p.min_d <= p.max_d
	t._check(fields_ok, "every place has its kind and pick arguments")
	t._check(BusinessCatalog.ids().all(func(id): return PlaceCatalog.by_id(id).get("kind") == "business"),
		"every business in the catalog has a place on the map")
	t._check(PlaceCatalog.by_id("cars").get("count", 0) == 10 and PlaceCatalog.car_id(3) == "car_3", "ten parked cars, each its own place")
	t._check(PlaceCatalog.by_id("nope").is_empty(), "an unknown place id finds nothing")

	# A business that found no spot is never pointed to, but still holds its place in the order.
	var gone := {"id": "laundromat", "owned": false, "price": 1500, "register": 0, "placed": false}
	var bodega := {"id": "bodega", "owned": true, "price": 600, "register": 0}
	var pizza := {"id": "pizzeria", "owned": false, "price": 2500, "register": 0}
	t._check(W.choose("", 5000, [bodega, gone, pizza]) == "", "an unplaced business is not pointed to, and the next one still waits for it")
	var gone_owned: Dictionary = gone.merged({"owned": true}, true)
	t._check(W.choose("", 5000, [bodega, gone_owned, pizza]) == "pizzeria", "an owned but unplaced business unlocks the next one")
	t._check(W.choose("", 0, [bodega.merged({"register": 300}, true), gone, pizza]) == "bodega", "the businesses before it work as usual")

	# A business given an unknown id is left clearly invalid, and owning it records nothing.
	var biz = load("res://scripts/business.gd").new()
	biz.configure("bodega")
	t._check(biz.is_valid() and biz.id == "bodega", "a known id configures the business")
	var bad = load("res://scripts/business.gd").new()
	bad.configure("no_such_shop")
	t._check(not bad.is_valid() and bad.id == "", "an unknown id leaves the business invalid")
	biz.free()
	bad.free()
	var saved_owned: Dictionary = gs.owned.duplicate()
	gs.owned = {}
	gs.add_business("")
	t._check(gs.owned.is_empty(), "owning a business with no id records nothing")
	gs.owned = saved_owned
	t._finished.append(GROUP)

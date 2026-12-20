extends RefCounted
## The places you walk to from afar keep a readable title at any distance (#66):
## the businesses and the fence use fixed-size labels; other interactables don't.

const GROUP := "landmarks"

static func run(t: SceneTree) -> void:
	var biz: Node3D = load("res://scripts/business.gd").new()
	t.root.add_child(biz)
	t._check(biz.label.fixed_size and biz.label.visibility_range_end >= 80.0, "a business's FOR SALE title reads from across the street")
	biz.free()
	var fence: Node3D = load("res://scripts/fence.gd").new()
	t.root.add_child(fence)
	t._check(fence.label.fixed_size, "the fence's title reads from afar")
	fence.free()
	var table: Node3D = load("res://scripts/card_table.gd").new()
	t.root.add_child(table)
	t._check(not table.label.fixed_size, "the card table's title shrinks with distance as before")
	table.free()
	t._finished.append(GROUP)

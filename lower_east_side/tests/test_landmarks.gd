extends RefCounted
## The places you walk to from afar keep a readable title at any distance (#66):
## the businesses and the fence use fixed-size labels; other interactables don't.

const GROUP := "landmarks"

static func run(t: SceneTree) -> void:
	var B = load("res://scripts/business.gd")
	var cheap: Node3D = B.new()
	var dear: Node3D = B.new()
	dear.price = 1500
	t.root.add_child(cheap)
	t.root.add_child(dear)
	cheap._refresh()
	dear._refresh()
	t._check(cheap.label.fixed_size and cheap.label.visibility_range_end >= 80.0, "the next business for sale reads from across the street")
	t._check(not dear.label.fixed_size, "a dearer business for sale keeps the ordinary title, so they don't all shout")
	cheap.restore(true, 0)
	dear._refresh()
	t._check(cheap.label.fixed_size and dear.label.fixed_size, "once the first is owned, the next one for sale becomes the landmark")
	t._check(B.next_for_sale([cheap, dear]) == dear, "the next for sale is the cheapest not owned")
	cheap.free()
	dear.free()
	var fence: Node3D = load("res://scripts/fence.gd").new()
	t.root.add_child(fence)
	t._check(fence.label.fixed_size, "the fence's title reads from afar")
	fence.free()
	var table: Node3D = load("res://scripts/card_table.gd").new()
	t.root.add_child(table)
	t._check(not table.label.fixed_size, "the card table's title shrinks with distance as before")
	table.free()
	t._finished.append(GROUP)

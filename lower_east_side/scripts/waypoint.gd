extends Control
## HUD arrow at the top of the screen that points to where the loop goes next:
## the drop-off while a package run is on, the fence while you carry goods, the bodega when you can buy it or its
## register is worth collecting, then the laundromat the same way once the bodega
## is yours, then the pizzeria once the laundromat is, otherwise the nearest car to break into while money is short,
## and failing all that the nearest gate left to tag. Hidden when the target is on screen and close,
## where its floating title takes over.

const COLLECT_AT := 100  # register cash worth walking back for
const NEAR := 40.0  # metres; floating titles show up to 45 m
const TOP := 100.0  # pixels from the top of the screen
const BELOW_INFO := 6.0  # gap under the HUD's goal and controls while they show

## How far from the top to put the arrow: TOP, or lower while the HUD's info block
## (ending at info_bottom, 0 once faded) would otherwise sit under it.
static func top_for(info_bottom: float) -> float:
	return maxf(TOP, info_bottom + BELOW_INFO)

var player: Node3D  # player.gd
var places := {}  # main.gd's placed objects: "fence", "bodega", "laundromat", "pizzeria", "cars"

var _arrow: Polygon2D
var _label: Label
var target := ""  # "drop", "fence", "bodega", "laundromat", "pizzeria", "car", "tag" or ""

## Which place the player should head for next, or "" for none. car_ready says
## there is a car left to break into; it is the fallback while money is short.
## laundry and pizza are the laundromat's and the pizzeria's {"owned", "price", "register"},
## or {} if there is none.
## tag_ready says there is a spot left to tag (graffiti.gd); it comes last of all.
static func choose(carrying: String, cash: int, bodega_owned: bool, bodega_price: int, register: int, car_ready := false, laundry := {}, pizza := {}, tag_ready := false) -> String:
	if carrying != "":
		return "fence"
	if not bodega_owned and cash >= bodega_price:
		return "bodega"
	if bodega_owned and register >= COLLECT_AT:
		return "bodega"
	if not laundry.is_empty():
		if bodega_owned and not laundry.owned and cash >= laundry.price:
			return "laundromat"
		if laundry.owned and laundry.register >= COLLECT_AT:
			return "laundromat"
		if not pizza.is_empty():
			if laundry.owned and not pizza.owned and cash >= pizza.price:
				return "pizzeria"
			if pizza.owned and pizza.register >= COLLECT_AT:
				return "pizzeria"
	if car_ready and cash < bodega_price:
		return "car"
	if tag_ready:
		return "tag"
	return ""

## The closest tag spot that isn't tagged yet, or null.
static func nearest_tag(spots: Array, from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for s in spots:
		if not is_instance_valid(s) or s.tagged:
			continue
		var d: float = from.distance_squared_to(s.global_position if s.is_inside_tree() else s.position)
		if d < best_d:
			best_d = d
			best = s
	return best

## The closest car that hasn't been broken into yet, or null.
static func nearest_car(cars: Array, from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for car in cars:
		if not is_instance_valid(car) or car.looted:
			continue
		var d: float = from.distance_squared_to(car.global_position if car.is_inside_tree() else car.position)
		if d < best_d:
			best_d = d
			best = car
	return best

## Angle of a world point seen from a camera, in radians: 0 straight ahead,
## positive to the right, PI behind.
static func bearing(cam: Transform3D, point: Vector3) -> float:
	var local := cam.affine_inverse() * point
	return atan2(local.x, -local.z)

func _ready() -> void:
	add_to_group("waypoint")
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -200
	offset_right = 200
	offset_top = 100
	offset_bottom = 150
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow = Polygon2D.new()
	_arrow.polygon = PackedVector2Array([Vector2(0, -18), Vector2(13, 14), Vector2(0, 7), Vector2(-13, 14)])
	_arrow.color = Color(1, 0.85, 0.3)
	_arrow.position = Vector2(200, 2)
	add_child(_arrow)
	var outline := Polygon2D.new()  # dark edge so the arrow reads against bright facades
	outline.polygon = _arrow.polygon
	outline.color = Color(0, 0, 0, 0.8)
	outline.scale = Vector2(1.35, 1.35)
	outline.show_behind_parent = true
	_arrow.add_child(outline)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color(1, 0.92, 0.7))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(0, 20)
	_label.size = Vector2(400, 30)
	add_child(_label)
	visible = false

func _process(delta: float) -> void:
	var hud := get_parent()
	if hud and hud.has_method("info_bottom"):
		# Ease rather than jump back up when the info block fades.
		offset_top = move_toward(offset_top, top_for(hud.info_bottom()), 120.0 * delta)
		offset_bottom = offset_top + 50
	var bodega = places.get("bodega")
	if player == null or bodega == null:
		visible = false
		return
	var car := nearest_car(places.get("cars", []), player.global_position)
	var laundromat = places.get("laundromat")
	var laundry := {} if laundromat == null else {"owned": laundromat.owned, "price": laundromat.price, "register": laundromat.register}
	var pizzeria = places.get("pizzeria")
	var pizza := {} if pizzeria == null else {"owned": pizzeria.owned, "price": pizzeria.price, "register": pizzeria.register}
	var tag := nearest_tag(places.get("tags", []), player.global_position)
	target = choose(player.carrying, GameState.cash, bodega.owned, bodega.price, bodega.register, car != null, laundry, pizza, tag != null)
	var node = car if target == "car" else (tag if target == "tag" else places.get(target))
	var courier = places.get("courier")
	if courier and not GameState.package.is_empty():  # a package on the clock comes first
		target = "drop"
		node = courier.drop
	var cam := get_viewport().get_camera_3d()
	if node == null or cam == null:
		visible = false
		return
	var pos: Vector3 = node.global_position + Vector3(0, 1.5, 0)
	var dist := player.global_position.distance_to(node.global_position)
	var on_screen := not cam.is_position_behind(pos) and get_viewport().get_visible_rect().has_point(cam.unproject_position(pos))
	visible = not (on_screen and dist < NEAR)
	if not visible:
		return
	_arrow.rotation = bearing(cam.global_transform, pos)
	var what := "BREAK INTO A CAR"
	if target == "drop":
		what = "DELIVER THE PACKAGE"
	elif target == "tag":
		var spots: Array = places.get("tags", [])
		what = "TAG A GATE (%d LEFT)" % spots.filter(func(s): return is_instance_valid(s) and not s.tagged).size()
	elif target == "fence":
		what = "SELL AT THE FENCE"
		if node.has_method("wanted") and player.carrying == node.wanted():
			what += " (WANTED)"
	elif target in ["bodega", "laundromat", "pizzeria"]:
		var biz = places[target]
		what = ("COLLECT AT THE %s" if biz.owned else "BUY THE %s") % biz.business_name
	_label.text = "%s  %d m" % [what, roundi(dist)]

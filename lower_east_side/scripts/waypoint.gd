extends Control
## HUD arrow at the top of the screen that points to where the loop goes next:
## the fence while you carry goods, the bodega when you can buy it or its
## register is worth collecting. Hidden when the target is on screen and close,
## where its floating title takes over.

const COLLECT_AT := 100  # register cash worth walking back for
const NEAR := 40.0  # metres; floating titles show up to 45 m

var player: Node3D  # player.gd
var places := {}  # main.gd's placed objects: "fence", "bodega"

var _arrow: Polygon2D
var _label: Label
var target := ""  # "fence", "bodega" or ""

## Which place the player should head for next, or "" for none.
static func choose(carrying: String, cash: int, bodega_owned: bool, bodega_price: int, register: int) -> String:
	if carrying != "":
		return "fence"
	if not bodega_owned and cash >= bodega_price:
		return "bodega"
	if bodega_owned and register >= COLLECT_AT:
		return "bodega"
	return ""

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

func _process(_delta: float) -> void:
	var bodega = places.get("bodega")
	if player == null or bodega == null:
		visible = false
		return
	target = choose(player.carrying, GameState.cash, bodega.owned, bodega.price, bodega.register)
	var node = places.get(target)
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
	var what := "SELL AT THE FENCE" if target == "fence" else ("COLLECT AT THE BODEGA" if bodega.owned else "BUY THE BODEGA")
	_label.text = "%s  %d m" % [what, roundi(dist)]

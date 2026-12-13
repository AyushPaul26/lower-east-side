extends Interactable
## A parked car you can break into. Gives one item to carry to the fence.

const Controls := preload("res://scripts/controls.gd")
const LOOT := ["car stereo", "laptop bag", "GPS unit", "sunglasses case", "phone"]
const RESPAWN := 75.0
const HEAT := 14.0

var looted := false
var _timer := 0.0
var _model: Node3D
var _paint := Color.WHITE  # marker colour before a break-in

func _ready() -> void:
	var colors := [Color(0.2, 0.25, 0.4), Color(0.5, 0.1, 0.1), Color(0.75, 0.75, 0.72), Color(0.1, 0.1, 0.1), Color(0.75, 0.6, 0.2)]
	setup("", colors[randi() % colors.size()], Vector3(1.8, 1.4, 4.4))
	label.visible = false
	var model := Art.car_model()
	if model:
		var holder := Node3D.new()
		holder.add_child(model)
		Art.fit(holder, 4.4)
		add_child(holder)
		marker.visible = false
		_model = holder

func prompt(player) -> String:
	if looted:
		return ""
	if player.carrying != "":
		return "Hands full. Sell the %s first" % player.carrying
	return "%s: Break into car" % Controls.use_key()

func use(player) -> void:
	if looted or player.carrying != "":
		return
	looted = true
	_timer = RESPAWN
	Art.play(get_tree(), "break_in")
	_paint = marker.mesh.material.albedo_color
	marker.mesh.material.albedo_color = _paint.darkened(0.5)
	var item: String = LOOT[randi() % LOOT.size()]
	player.carry(item)
	GameState.cars_hit += 1
	GameState.add_heat(HEAT)
	GameState.toast.emit("Grabbed a %s. Take it to the fence." % item)

func _process(delta: float) -> void:
	if looted:
		_timer -= delta
		if _timer <= 0.0:
			looted = false
			# Restore the stored colour: lightened() does not undo darkened().
			marker.mesh.material.albedo_color = _paint

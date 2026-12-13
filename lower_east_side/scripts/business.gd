extends Interactable
## A front business. Buy it once, then it fills its register while you're out.

const Controls := preload("res://scripts/controls.gd")

@export var business_name := "BODEGA"
@export var price := 600
@export var income := 25        # per tick
@export var tick := 5.0         # seconds
@export var register_cap := 400
@export var front_title := "DELI  GROCERY"  # the storefront's sign board
@export var awning := Color(0.85, 0.65, 0.1)
@export var board := Color(0.45, 0.06, 0.06)
@export var stand := true  # fruit stand on the sidewalk
@export var sidewalk_sign := ""  # text for an A-frame board on the sidewalk, or "" for none

var owned := false
var register := 0
var _t := 0.0
var _full_told := false  # the "register is full" toast was shown for this fill

func _ready() -> void:
	setup("%s\nFOR SALE $%d" % [business_name, price], Color(0.3, 0.55, 0.8), Vector3(2.0, 2.6, 0.6))
	marker.visible = false
	label.position.y = 5.4
	var front := Art.bodega_front(front_title, awning, board, stand)
	front.position.z = -0.4
	add_child(front)
	if sidewalk_sign != "":
		var sign := Art.sidewalk_board(sidewalk_sign)
		sign.position = Vector3(1.1, 0, 0.9)
		add_child(sign)

func prompt(_player) -> String:
	if not owned:
		if GameState.cash < price:
			return "%s for sale: $%d (you have $%d)" % [business_name, price, GameState.cash]
		return "%s: Buy the %s for $%d" % [Controls.use_key(), business_name.to_lower(), price]
	if register <= 0:
		return "Register is empty. Come back later."
	return "%s: Collect $%d from the register" % [Controls.use_key(), register]

func use(_player) -> void:
	if not owned:
		if GameState.spend(price):
			owned = true
			GameState.toast.emit("You own the %s. It earns while you're out." % business_name.to_lower())
			GameState.add_business(business_name)
			marker.mesh.material.albedo_color = Color(0.25, 0.75, 0.4)
			_refresh()
		return
	if register > 0:
		var amt := register
		register = 0
		_full_told = false
		GameState.add_cash(amt, business_name.to_lower() + " takings")
		_refresh()

## Puts back a saved state (from a continued run) without charging for it.
func restore(is_owned: bool, saved_register: int) -> void:
	owned = is_owned
	register = clampi(saved_register, 0, register_cap) if is_owned else 0
	if owned:
		marker.mesh.material.albedo_color = Color(0.25, 0.75, 0.4)
	_refresh()

func _process(delta: float) -> void:
	if not owned:
		return
	_t += delta
	if _t >= tick:
		_t = 0.0
		register = min(register + income, register_cap)
		_refresh()
		# Income stops at the cap, so say so once; collecting rearms the warning.
		if register >= register_cap and not _full_told:
			_full_told = true
			GameState.toast.emit("The %s register is full ($%d). Go collect." % [business_name.to_lower(), register_cap])

func _refresh() -> void:
	label.text = "%s (yours)\nregister: $%d" % [business_name, register] if owned else "%s\nFOR SALE $%d" % [business_name, price]

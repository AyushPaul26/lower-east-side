extends Interactable
## The courier contact: hands you a package and names a drop-off 120 to 300 m
## away. Get it there before the clock runs out and it pays $120 to $200, more
## for the longer runs. Run out of time or get busted and the package is gone,
## with no pay. One run at a time, and a short wait between them.
## The run in progress lives in GameState.package, so it saves with the run.

const Controls := preload("res://scripts/controls.gd")
const MIN_DIST := 120.0  # metres from the contact to the drop-off
const MAX_DIST := 300.0
const MIN_PAY := 120
const MAX_PAY := 200
# Time allowed: a sprint (8 m/s) the long way round the blocks makes it with
# time to spare; a stroll doesn't.
const TIME_BASE := 10.0
const TIME_PER_M := 0.2
const PICKUP_HEAT := 6.0  # carrying for a stranger is a small risk, less than half a car
const COOLDOWN := 45.0

var drops: Array = []  # open-sidewalk spots (Vector2) a package can go to; main.gd fills this
var drop: Drop  # the drop-off, shown while a run is on
var _rng := RandomNumberGenerator.new()

## Pay for a run of this many metres, straight line.
static func pay_for(dist: float) -> int:
	var t := clampf((dist - MIN_DIST) / (MAX_DIST - MIN_DIST), 0.0, 1.0)
	return roundi(lerpf(MIN_PAY, MAX_PAY, t))

## Seconds allowed for a run of this many metres, straight line.
static func time_for(dist: float) -> float:
	return TIME_BASE + dist * TIME_PER_M

## A random spot MIN_DIST to MAX_DIST from from, or null if none is in range.
static func pick_drop(from: Vector2, spots: Array, rng: RandomNumberGenerator):
	var ok := spots.filter(func(p): return p.distance_to(from) >= MIN_DIST and p.distance_to(from) <= MAX_DIST)
	if ok.is_empty():
		return null
	return ok[rng.randi() % ok.size()]

## Spots on open sidewalk at the building line, with room to stand.
static func drop_spots(places, samples: Array) -> Array:
	var out := []
	for s in samples:
		for side in [1.0, -1.0]:
			var r = places.curb_spot(s, side, 0.8)
			if r != null and places.clearance(r[0], 1.2) >= 3:
				out.append(r[0])
	return out

## The drop-off: someone waiting by the building line for the package.
class Drop extends Interactable:
	var courier  # courier.gd

	func _ready() -> void:
		setup("DROP-OFF\npackage", Color(0.75, 0.55, 0.3), Vector3(0.6, 0.6, 0.6))
		marker.visible = false
		label.position.y = 3.2
		var guy := Art.person({"Azul": Color(0.25, 0.3, 0.45), "Blanco": Color(0.7, 0.68, 0.62), "Negro": Color(0.12, 0.1, 0.1)})
		if guy:
			add_child(guy)
			Art.animate(guy, false)

	func prompt(_player) -> String:
		if GameState.package.is_empty():
			return ""
		return "%s: Hand over the package ($%d)" % [Controls.use_key(), GameState.package.pay]

	func use(_player) -> void:
		courier.deliver()

func _ready() -> void:
	_rng.randomize()
	setup("COURIER\npackage runs", Color(0.55, 0.4, 0.25), Vector3(0.8, 1.0, 0.6))
	marker.visible = false
	label.position.y = 3.2
	var guy := Art.person({"Azul": Color(0.45, 0.32, 0.15), "Blanco": Color(0.2, 0.2, 0.22), "Negro": Color(0.08, 0.08, 0.08)})
	if guy:
		guy.position = Vector3(0, 0, -0.2)
		add_child(guy)
		Art.animate(guy, false)
	# A hand truck of parcels beside him.
	Art._box(self, Vector3(0.05, 1.1, 0.05), Vector3(0.75, 0.55, -0.35), Color(0.2, 0.2, 0.2), 0.4, 0.6)
	Art._box(self, Vector3(0.05, 1.1, 0.05), Vector3(1.15, 0.55, -0.35), Color(0.2, 0.2, 0.2), 0.4, 0.6)
	Art._box(self, Vector3(0.5, 0.35, 0.4), Vector3(0.95, 0.2, -0.15), Color(0.6, 0.45, 0.28), 0.95)
	Art._box(self, Vector3(0.42, 0.3, 0.36), Vector3(0.95, 0.52, -0.17), Color(0.66, 0.5, 0.32), 0.95)
	drop = Drop.new()
	drop.courier = self
	drop.top_level = true  # placed in the world, not with the contact
	add_child(drop)
	GameState.busted.connect(func(_lost): if not GameState.package.is_empty(): _lose("The cops took the package."))
	_show_drop()  # a continued run picks up where it was

func prompt(_player) -> String:
	if not GameState.package.is_empty():
		return "Get the package to the drop-off. %d s left." % ceili(GameState.package.left)
	if GameState.courier_wait > 0.0:
		return "Nothing right now. Come back in %d s." % ceili(GameState.courier_wait)
	if GameState.heat_level() >= 2:
		return "Not with the cops on you. Lose them first."
	return "%s: Take a package run ($%d to $%d)" % [Controls.use_key(), MIN_PAY, MAX_PAY]

func use(_player) -> void:
	if not GameState.package.is_empty() or GameState.courier_wait > 0.0 or GameState.heat_level() >= 2:
		return
	var here := Vector2(global_position.x, global_position.z)
	var to = pick_drop(here, drops, _rng)
	if to == null:
		GameState.toast.emit("No packages going out today.")
		return
	var dist: float = here.distance_to(to)
	GameState.package = {"x": to.x, "z": to.y, "left": time_for(dist), "pay": pay_for(dist)}
	GameState.add_heat(PICKUP_HEAT)
	GameState.toast.emit("Package for a drop-off %d m away. You've got %d s." % [roundi(dist), roundi(time_for(dist))])
	_show_drop()

## Hands the package over at the drop-off.
func deliver() -> void:
	if GameState.package.is_empty():
		return
	var pay: int = GameState.package.pay
	GameState.package = {}
	GameState.courier_wait = COOLDOWN
	GameState.deliveries += 1
	_show_drop()
	GameState.add_cash(pay, "package delivered")

func _lose(why: String) -> void:
	GameState.package = {}
	GameState.courier_wait = COOLDOWN
	_show_drop()
	GameState.toast.emit(why)

func _show_drop() -> void:
	var on := not GameState.package.is_empty()
	drop.visible = on
	if on:
		drop.global_position = Vector3(GameState.package.x, 0.0, GameState.package.z)

func _process(delta: float) -> void:
	GameState.courier_wait = maxf(GameState.courier_wait - delta, 0.0)
	if GameState.package.is_empty():
		return
	GameState.package.left -= delta
	if GameState.package.left <= 0.0:
		_lose("Too slow. The package is gone, and so is the pay.")

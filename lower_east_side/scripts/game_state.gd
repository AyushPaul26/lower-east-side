extends Node
## Global run state: cash, heat, owned businesses. Autoloaded as GameState.

const BusinessCatalog := preload("res://scripts/catalog/businesses.gd")
signal cash_changed(amount: int)
signal heat_changed(heat: float)
signal toast(text: String)
signal busted(lost: int)
signal goal_reached

const SaveGame := preload("res://scripts/save_game.gd")

const GOAL_CASH := 2000
const HEAT_DECAY_PER_SEC := 1.2
const HEAT_DECAY_DELAY := 6.0  # seconds after a crime before heat starts dropping
const BUST_GRACE := 3.0  # seconds after a bust during which further busts are ignored

var cash := 0
var heat := 0.0
var owned := {}  # business id -> true
var goal_done := false
var elapsed := 0.0  # seconds of play in this run (pauses with the game)
var busts := 0
# How the run was played, for the results screen.
var cars_hit := 0
var goods_sold := 0
var hands_won := 0
var hands_lost := 0
# The package run in progress (courier.gd): the drop-off's x and z, the seconds
# left and the pay, or {} for none. Kept here so it saves with the run.
var package := {}
var courier_wait := 0.0  # seconds before the courier has another package
var deliveries := 0
var wallets := 0  # wallets lifted (pickpocket.gd)
var tags: Array[Vector2] = []  # where the crew's tags are up (graffiti.gd's spots), saved with the run
var heat_scale := 1.0  # share of a crime's heat that counts; day_night.gd lowers it at night
var run_seed := 0  # weather, car alarms, tag spots and the fence's wanted item; places come from world.gd
var _since_crime := 999.0
var _bust_grace := 0.0

func add_cash(amount: int, reason := "") -> void:
	cash = max(cash + amount, 0)
	cash_changed.emit(cash)
	if reason != "":
		toast.emit(("+$%d  %s" if amount >= 0 else "-$%d  %s") % [abs(amount), reason])
	_check_goal()

## Records a business as owned. Buying one can complete the goal when the
## cash left over is already enough, so check it here as well as on income.
func add_business(id: String) -> void:
	if id == "":
		return  # a business that was never configured owns nothing
	owned[id] = true
	_check_goal()

## True for a moment after a bust, so things the bust cut short can skip their penalties.
func just_busted() -> bool:
	return _bust_grace > 0.0

func _check_goal() -> void:
	if not goal_done and cash >= GOAL_CASH and owned.size() > 0:
		goal_done = true
		goal_reached.emit()

func spend(amount: int) -> bool:
	if cash < amount:
		return false
	cash -= amount
	cash_changed.emit(cash)
	return true

func add_heat(amount: float) -> void:
	heat = clamp(heat + (amount * heat_scale if amount > 0.0 else amount), 0.0, 100.0)
	_since_crime = 0.0
	heat_changed.emit(heat)

func bust() -> void:
	# Several cops can reach the player in the same moment; one arrest per chase.
	if _bust_grace > 0.0:
		return
	_bust_grace = BUST_GRACE
	busts += 1
	var lost := int(cash * 0.5)
	cash -= lost
	heat = 0.0
	cash_changed.emit(cash)
	heat_changed.emit(heat)
	busted.emit(lost)

## Takes heat off straight away (laying low), never below zero.
func cool(amount: float) -> void:
	if heat <= 0.0:
		return
	heat = maxf(heat - amount, 0.0)
	heat_changed.emit(heat)

## Whether heat is going down on its own right now: there's heat and the last crime
## was long enough ago (#69). Laying low cools it too; the business prompt says so.
func heat_cooling() -> bool:
	return heat > 0.0 and _since_crime > HEAT_DECAY_DELAY

func heat_level() -> int:
	# 0 calm, 1 noticed, 2 wanted, 3 hunted
	if heat >= 75: return 3
	if heat >= 50: return 2
	if heat >= 25: return 1
	return 0

## What GameState keeps in the save file.
func to_save() -> Dictionary:
	return {"cash": cash, "owned": owned.keys(), "goal_done": goal_done,
		"elapsed": elapsed, "busts": busts, "seed": run_seed, "heat": heat,
		"cars_hit": cars_hit, "goods_sold": goods_sold, "hands_won": hands_won, "hands_lost": hands_lost,
		"package": package, "courier_wait": courier_wait, "deliveries": deliveries, "wallets": wallets,
		"tags": tags.map(func(p: Vector2): return [p.x, p.y])}

## True if a tag is up at the spot p (within a metre, so a save's rounding still matches).
func tagged_at(p: Vector2) -> bool:
	return tags.any(func(q: Vector2): return q.distance_to(p) < 1.0)

## Tag spots from a save ([[x, z], ...]); anything else in the list is skipped.
static func saved_tags(list) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for item in list:
		if typeof(item) == TYPE_ARRAY and item.size() == 2 and typeof(item[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(item[1]) in [TYPE_INT, TYPE_FLOAT]:
			out.append(Vector2(float(item[0]), float(item[1])))
	return out

## Restores a run from SaveGame.read(). Bad or missing fields keep their defaults.
func load_save(d: Dictionary) -> void:
	reset()
	cash = maxi(SaveGame.num(d, "cash"), 0)
	if typeof(d.get("owned")) == TYPE_ARRAY:
		for id in d.owned:
			if typeof(id) == TYPE_STRING:
				# Saves from before the catalog stored display names ("BODEGA").
				var named := BusinessCatalog.id_for_name(id)
				owned[named if named != "" else id] = true
	goal_done = d.get("goal_done") == true
	var secs = d.get("elapsed")
	elapsed = maxf(float(secs), 0.0) if typeof(secs) in [TYPE_INT, TYPE_FLOAT] else 0.0
	run_seed = SaveGame.num(d, "seed")
	busts = maxi(SaveGame.num(d, "busts"), 0)
	cars_hit = maxi(SaveGame.num(d, "cars_hit"), 0)
	goods_sold = maxi(SaveGame.num(d, "goods_sold"), 0)
	hands_won = maxi(SaveGame.num(d, "hands_won"), 0)
	hands_lost = maxi(SaveGame.num(d, "hands_lost"), 0)
	deliveries = maxi(SaveGame.num(d, "deliveries"), 0)
	wallets = maxi(SaveGame.num(d, "wallets"), 0)
	tags = saved_tags(d.get("tags"))
	package = saved_package(d.get("package"))
	var wait = d.get("courier_wait")
	courier_wait = maxf(float(wait), 0.0) if typeof(wait) in [TYPE_INT, TYPE_FLOAT] else 0.0
	# Heat comes back too, so quitting isn't a way to shake the cops. It waits the
	# usual delay before cooling, as if the last crime had just happened.
	var h = d.get("heat")
	heat = clampf(float(h), 0.0, 100.0) if typeof(h) in [TYPE_INT, TYPE_FLOAT] else 0.0
	if heat > 0.0:
		_since_crime = 0.0
	cash_changed.emit(cash)
	heat_changed.emit(heat)

## A package run from a save, or {} if there is none or it doesn't make sense.
static func saved_package(p) -> Dictionary:
	if typeof(p) != TYPE_DICTIONARY:
		return {}
	for key in ["x", "z", "left", "pay"]:
		if not typeof(p.get(key)) in [TYPE_INT, TYPE_FLOAT]:
			return {}
	if p.left <= 0.0:
		return {}
	return {"x": float(p.x), "z": float(p.z), "left": float(p.left), "pay": int(p.pay)}

## Back to a fresh run: no cash, no heat, nothing owned.
func reset() -> void:
	cash = 0
	heat = 0.0
	owned = {}
	goal_done = false
	elapsed = 0.0
	run_seed = 0
	busts = 0
	cars_hit = 0
	goods_sold = 0
	hands_won = 0
	hands_lost = 0
	package = {}
	courier_wait = 0.0
	deliveries = 0
	wallets = 0
	tags.clear()
	_since_crime = 999.0
	_bust_grace = 0.0
	cash_changed.emit(cash)
	heat_changed.emit(heat)

## Deletes the save and rebuilds the city for a fresh run.
func new_run() -> void:
	SaveGame.erase()
	reset()
	get_tree().paused = false
	get_tree().reload_current_scene()

func _process(delta: float) -> void:
	elapsed += delta
	_bust_grace = max(_bust_grace - delta, 0.0)
	_since_crime += delta
	if heat > 0.0 and _since_crime > HEAT_DECAY_DELAY:
		heat = max(heat - HEAT_DECAY_PER_SEC * delta, 0.0)
		heat_changed.emit(heat)

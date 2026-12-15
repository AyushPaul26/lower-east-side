extends Interactable
## Lifting a wallet from someone strolling the sidewalk. Rides on each walker
## (pedestrian.gd adds it) as a small area with no marker or title: come up from
## behind or beside and press E. Not from the front, not on someone running, and
## each walker has a cooldown so one person can't be farmed. The victim may notice
## and run, which adds heat, more with a cop close by; anyone who saw it close up
## is a witness, the same as at a break-in.

const Controls := preload("res://scripts/controls.gd")
const Pedestrian := preload("res://scripts/pedestrian.gd")

# The slow, safe money: about 3 lifts a minute at $20 is $60 a minute, under a package
# run (~$95) or a car and the fence (~$140), and the heat it draws decays faster than
# it builds, so a careful pickpocket stays calm (tests/test_rainpick.gd checks this).
const PAY_MIN := 10
const PAY_MAX := 30
const HEAT := 4.0  # a quiet crime: well under a break-in (14) or a package pickup (6)
const REACH := 1.6  # metres from the walker's centre
const FRONT_DOT := 0.5  # within 60 degrees of the way they face is "in front": they'd see you
const COOLDOWN := 180.0  # seconds before the same walker can be lifted again
const NOTICE_CHANCE := 0.25
const NOTICED_HEAT := 8.0  # a shout on top of HEAT, before heat_scale
const COP_HEAT := 10.0  # more again if a cop is within COP_DIST when they shout
const COP_DIST := 25.0

var victim: Node3D  # the pedestrian this rides on
var notice_chance := NOTICE_CHANCE  # tests set 0 or 1
var rng := RandomNumberGenerator.new()
var cooldown := 0.0  # seconds left before this walker has a wallet again

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = REACH
	cs.shape = sph
	cs.position.y = 1.0
	add_child(cs)
	body_entered.connect(func(b): if b.has_method("set_nearby"): b.set_nearby(self, true))
	body_exited.connect(func(b): if b.has_method("set_nearby"): b.set_nearby(self, false))
	rng.randomize()

## True if a player at player_pos can reach a walker at ped_pos facing heading
## without being seen: close enough, and behind or beside them rather than in front.
static func reachable(ped_pos: Vector3, heading: Vector3, player_pos: Vector3) -> bool:
	var d := player_pos - ped_pos
	d.y = 0.0
	if d.length() > REACH:
		return false
	if d.length() < 0.01:
		return true
	return d.normalized().dot(heading) < FRONT_DOT

## The heat a noticed lift adds on top of HEAT, before heat_scale.
static func shout_heat(cop_near: bool) -> float:
	return NOTICED_HEAT + (COP_HEAT if cop_near else 0.0)

## The average take of a lift.
static func expected_pay() -> float:
	return (PAY_MIN + PAY_MAX) / 2.0

## The average heat of a lift, before heat_scale and witnesses.
static func expected_heat(cop_near := false) -> float:
	return HEAT + NOTICE_CHANCE * shout_heat(cop_near)

func can_lift(player) -> bool:
	if victim == null or not is_instance_valid(victim) or cooldown > 0.0 or victim.fleeing():
		return false
	if victim.path.size() < 2:
		return false
	return reachable(victim.global_position, victim.heading3(), player.global_position)

func prompt(player) -> String:
	if not can_lift(player):
		return ""
	return "%s: Lift wallet" % Controls.use_key()

func use(player) -> void:
	if not can_lift(player):
		return
	cooldown = COOLDOWN
	var amount := rng.randi_range(PAY_MIN, PAY_MAX)
	GameState.wallets += 1
	Art.play(get_tree(), "cash")
	GameState.add_heat(HEAT)
	var noticed := rng.randf() < notice_chance
	# Bystanders close by saw it; the victim is counted apart, by whether they noticed.
	var seen := Pedestrian.react_to_crime(get_tree(), victim.global_position, Pedestrian.WITNESS_DIST, victim) > 0
	var told := ""
	if noticed:
		victim.scare(player.global_position)
		var cop := cop_near(victim.global_position)
		GameState.add_heat(shout_heat(cop))
		told = " They noticed!" + (" A cop heard it." if cop else "")
	elif seen:
		told = " Someone saw you!"
	if seen:
		GameState.add_heat(Pedestrian.WITNESS_HEAT)
	GameState.add_cash(amount, "Lifted a wallet." + told)

func cop_near(at: Vector3) -> bool:
	for c in get_tree().get_nodes_in_group("cops"):
		if c is Node3D and Vector2(c.global_position.x - at.x, c.global_position.z - at.z).length() <= COP_DIST:
			return true
	return false

func _process(delta: float) -> void:
	if cooldown > 0.0:
		cooldown = maxf(cooldown - delta, 0.0)

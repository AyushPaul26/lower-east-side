extends RefCounted
## Pickpocketing (scripts/pickpocket.gd): lift a wallet from behind or beside a
## walker, never from the front or off someone running; a cooldown per walker;
## heat like the other crimes, more if the victim notices and more again with a
## cop near; bystanders close by are witnesses; the count is saved and shown.

const GROUP := "pickpocket"
const Ped := preload("res://scripts/pedestrian.gd")
const Pick := preload("res://scripts/pickpocket.gd")

static func _walker(t: SceneTree, x: float) -> Node3D:
	# On the right-hand sidewalk of a street along x, walking towards +x (z = 6.8).
	var w: Node3D = Ped.new()
	t.root.add_child(w)
	w.start(PackedVector2Array([Vector2(-100, 0), Vector2(100, 0)]), 5.0, 0, 1.0, 1, x + 100.0)
	return w

static func run(t: SceneTree) -> void:
	var state: Node = t.root.get_node("GameState")
	var saved := [state.cash, state.heat, state.heat_scale, state.wallets]
	var f := Vector3(1, 0, 0)
	t._check(Pick.reachable(Vector3.ZERO, f, Vector3(-1, 0, 0)), "a wallet can be lifted from behind")
	t._check(Pick.reachable(Vector3.ZERO, f, Vector3(0, 0, 1.2)), "a wallet can be lifted from beside")
	t._check(not Pick.reachable(Vector3.ZERO, f, Vector3(1, 0, 0.2)), "not from in front")
	t._check(not Pick.reachable(Vector3.ZERO, f, Vector3(-3, 0, 0)), "not from out of reach")
	t._check(Pick.PAY_MIN == 10 and Pick.PAY_MAX == 30, "a wallet holds $10 to $30")
	t._check(Pick.HEAT > 0.0 and Pick.HEAT < 14.0, "a lift draws heat, less than a break-in")
	t._check(Pick.shout_heat(true) > Pick.shout_heat(false) and Pick.shout_heat(false) > 0.0, "a victim's shout adds heat, more with a cop near")

	var victim := _walker(t, 0.0)
	var pick: Area3D = victim.pickpocket
	t._check(pick != null and pick.get_parent() == victim and pick is Interactable, "every walker carries a wallet to lift")
	var player := Node3D.new()
	t.root.add_child(player)
	pick.notice_chance = 0.0
	player.global_position = victim.global_position - f
	t._check(pick.prompt(player).ends_with("Lift wallet"), "the prompt offers the lift from behind (got '%s')" % pick.prompt(player))
	player.global_position = victim.global_position + f
	t._check(pick.prompt(player) == "", "no prompt from in front")
	player.global_position = victim.global_position - f
	victim.scare(victim.global_position - f * 3.0)  # runs on the way it faces, away from the player
	t._check(pick.prompt(player) == "", "no prompt on someone running away")
	victim._flee = 0.0

	# A quiet lift: pays, counts, draws HEAT scaled at night, and blocks a second try.
	for scale in [1.0, 0.75]:
		state.cash = 0
		state.heat = 0.0
		state.heat_scale = scale
		state.wallets = 0
		pick.cooldown = 0.0
		pick.use(player)
		t._check(state.cash >= Pick.PAY_MIN and state.cash <= Pick.PAY_MAX and state.wallets == 1, "a lift pays $%d and is counted" % state.cash)
		t._check(is_equal_approx(state.heat, Pick.HEAT * scale), "a quiet lift adds %.1f heat x%.2f (got %.2f)" % [Pick.HEAT, scale, state.heat])
		t._check(not victim.fleeing(), "a victim who didn't notice strolls on")
	var cash: int = state.cash
	pick.use(player)
	t._check(state.cash == cash and state.wallets == 1 and pick.prompt(player) == "", "the same walker can't be lifted again straight away")
	pick._process(Pick.COOLDOWN + 0.1)
	t._check(pick.prompt(player) != "", "after the cooldown they have a wallet again")

	# Noticed: the victim runs and shouts, more heat with a cop near.
	state.heat_scale = 1.0
	pick.notice_chance = 1.0
	state.heat = 0.0
	pick.cooldown = 0.0
	pick.use(player)
	t._check(victim.fleeing(), "a victim who notices runs off")
	t._check(is_equal_approx(state.heat, Pick.HEAT + Pick.shout_heat(false)), "a noticed lift adds extra heat (got %.1f)" % state.heat)
	victim._flee = 0.0
	var cop := Node3D.new()
	cop.add_to_group("cops")
	t.root.add_child(cop)
	cop.global_position = victim.global_position + Vector3(10, 0, 0)
	state.heat = 0.0
	pick.cooldown = 0.0
	player.global_position = victim.global_position - f
	pick.use(player)
	t._check(is_equal_approx(state.heat, Pick.HEAT + Pick.shout_heat(true)), "with a cop near, a noticed lift adds more (got %.1f)" % state.heat)
	cop.free()
	victim._flee = 0.0

	# Witnesses: a bystander close by runs and adds WITNESS_HEAT; one farther off doesn't notice.
	pick.notice_chance = 0.0
	player.global_position = victim.global_position - f
	var near := _walker(t, -4.0)
	var far := _walker(t, 10.0)
	state.heat = 0.0
	pick.cooldown = 0.0
	pick.use(player)
	t._check(near.fleeing() and not far.fleeing() and not victim.fleeing(), "a bystander within %d m sees it and runs; the victim doesn't notice" % Ped.WITNESS_DIST)
	t._check(is_equal_approx(state.heat, Pick.HEAT + Ped.WITNESS_HEAT), "a witnessed lift adds %d heat (got %.1f)" % [Ped.WITNESS_HEAT, state.heat])
	near.free()
	far.free()

	# The count is saved, reset and shown on the results screen.
	var gs: Node = load("res://scripts/game_state.gd").new()
	var gs2: Node = load("res://scripts/game_state.gd").new()
	gs.wallets = 4
	gs2.load_save(JSON.parse_string(JSON.stringify(gs.to_save())))
	t._check(gs2.wallets == 4, "wallets lifted are saved")
	gs2.load_save({"wallets": "lots"})
	t._check(gs2.wallets == 0, "a bad wallet count loads as zero")
	gs2.wallets = 3
	gs2.reset()
	t._check(gs2.wallets == 0, "a new run starts with no wallets")
	gs.free()
	gs2.free()
	var results: CanvasLayer = load("res://scripts/results.gd").new()
	results._build()
	results.record = false
	state.wallets = 3
	t._check("Wallets lifted  3" in results.summary(), "the results screen shows wallets lifted")
	results.free()

	victim.free()
	player.free()
	state.cash = saved[0]
	state.heat = saved[1]
	state.heat_scale = saved[2]
	state.wallets = saved[3]
	t._finished.append(GROUP)

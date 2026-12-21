extends RefCounted
## The rules the street hustles share: how close a cop must be to matter, when the
## heat is too high to start something, and what a witnessed crime costs. They lived
## as copies in each hustle and drifted (#78); the distances below keep each
## hustle's own number.

const Pedestrian := preload("res://scripts/pedestrian.gd")

const LAY_LOW_COP_DIST := 15.0  # a cop this close and a business won't hide you
const SPRAY_COP_DIST := 15.0  # a cop this close and you stop spraying
const PICKPOCKET_COP_DIST := 25.0  # a cop this close hears a shout

## True if any cop is within dist metres of pos on the ground plane. Cops not yet in
## the tree are measured by their local position, like a test's bare nodes.
static func cop_within(pos: Vector3, dist: float, cops: Array) -> bool:
	for c in cops:
		if not c is Node3D:
			continue
		var p: Vector3 = c.global_position if c.is_inside_tree() else c.position
		if Vector2(p.x - pos.x, p.z - pos.z).length() <= dist:
			return true
	return false

## True when the cops are on you (heat level 2 or more): no hustle starts then.
static func too_hot() -> bool:
	return GameState.heat_level() >= 2

## A crime at pos: adds heat, sends walkers within scare_dist running (skip, a
## pickpocket's victim, is left out), and adds witness_heat once if anyone was close
## enough to see it. Returns whether someone saw it.
static func crime(tree: SceneTree, pos: Vector3, heat: float, witness_heat := Pedestrian.WITNESS_HEAT,
		scare_dist := Pedestrian.SCARE_DIST, skip: Node = null) -> bool:
	GameState.add_heat(heat)
	var seen := Pedestrian.react_to_crime(tree, pos, scare_dist, skip) > 0
	if seen:
		GameState.add_heat(witness_heat)
	return seen

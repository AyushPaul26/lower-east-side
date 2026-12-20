extends RefCounted
## The fixed world: one seed, chosen once, that every place draws from. Each place
## gets its own generator from its id, so adding, removing or reordering places
## never moves another one, and every run (and every player) finds the same
## neighbourhood. A run's own seed (GameState.run_seed) only drives what should
## vary between runs: weather, car alarms, the fence's wanted item.

## Chosen so that every place in places.gd finds a spot and the autotest passes.
const SEED := 1

## A fresh generator for one place, the same on every launch.
static func rng_for(place_id: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([SEED, place_id])
	return r

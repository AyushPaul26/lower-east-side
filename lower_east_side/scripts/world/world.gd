extends RefCounted
## The fixed world: one seed, chosen once, that every place draws from. Each place
## gets its own generator from its id, so what a place draws never depends on
## another place's draws, and every run (and every player) finds the same
## neighbourhood. Spacing still looks at the spots already taken, so adding or
## removing a place can move a later one that would otherwise have landed too close. A run's own seed (GameState.run_seed) only drives what should
## vary between runs: weather, car alarms, the fence's wanted item.

## Chosen so that every place in places.gd finds a spot and the autotest passes.
const SEED := 3

## A fresh generator for one place, the same on every launch and every Godot
## version: seeded by our own hash, never the engine's, which may change.
static func rng_for(place_id: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = fnv1a_32(("%d:%s" % [SEED, place_id]).to_utf8_buffer())
	return r

## FNV-1a, 32 bits, over bytes: a small fixed hash, always 0..2^32-1.
static func fnv1a_32(bytes: PackedByteArray) -> int:
	var h := 0x811c9dc5
	for b in bytes:
		h = ((h ^ b) * 0x01000193) & 0xffffffff
	return h

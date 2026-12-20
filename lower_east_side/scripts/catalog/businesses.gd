extends RefCounted
## Every business the player can buy, as data. Ownership, saves, the waypoint and
## the results screen all key on `id`, so adding a business is one entry here.
## `order` is the buying order the waypoint follows (each unlocks the next).

const ALL: Array[Dictionary] = [
	{"id": "bodega", "name": "BODEGA", "price": 600, "income": 25, "tick": 5.0, "cap": 400,
		"front_title": "DELI  GROCERY", "awning": Color(0.85, 0.65, 0.1), "board": Color(0.45, 0.06, 0.06),
		"stand": true, "sidewalk_sign": "", "order": 0},
	{"id": "laundromat", "name": "LAUNDROMAT", "price": 1500, "income": 40, "tick": 5.0, "cap": 600,
		"front_title": "LAUNDROMAT", "awning": Color(0.2, 0.45, 0.75), "board": Color(0.08, 0.18, 0.38),
		"stand": false, "sidewalk_sign": "", "order": 1},
	{"id": "pizzeria", "name": "PIZZERIA", "price": 2500, "income": 60, "tick": 5.0, "cap": 900,
		"front_title": "PIZZA", "awning": Color(0.75, 0.1, 0.1), "board": Color(0.12, 0.3, 0.14),
		"stand": false, "sidewalk_sign": "SLICE $1", "order": 2},
]

## The entry for an id, or {} if there is none.
static func by_id(id: String) -> Dictionary:
	for b in ALL:
		if b.id == id:
			return b
	return {}

## All ids in buying order.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for b in ALL:
		out.append(b.id)
	return out

## The id for a display name ("BODEGA"), or "" if none. Old saves stored names.
static func id_for_name(display: String) -> String:
	for b in ALL:
		if b.name == display.to_upper():
			return b.id
	return ""

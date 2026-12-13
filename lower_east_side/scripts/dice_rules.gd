extends RefCounted
## The rules of street dice, apart from the scene so they can be tested.
## Two dice: 7 or 11 on the first roll wins; 2, 3 or 12 loses. Any other total is
## the point, rolled again until the point comes back (win) or a 7 (lose).

const STAKES := [25, 50, 100]

## The stakes the player can cover.
static func stakes_for(cash: int) -> Array:
	return STAKES.filter(func(s): return s <= cash)

## Rolls until the game is decided. roll returns one die, 1 to 6.
## Returns {"rolls": [[a, b], ...], "point": the point or 0, "win": bool}.
static func shoot(roll: Callable) -> Dictionary:
	var rolls := []
	var first := _roll_pair(roll, rolls)
	if first in [7, 11]:
		return {"rolls": rolls, "point": 0, "win": true}
	if first in [2, 3, 12]:
		return {"rolls": rolls, "point": 0, "win": false}
	var total := 0
	while total != first and total != 7:
		total = _roll_pair(roll, rolls)
	return {"rolls": rolls, "point": first, "win": total == first}

static func _roll_pair(roll: Callable, rolls: Array) -> int:
	var pair := [int(roll.call()), int(roll.call())]
	rolls.append(pair)
	return pair[0] + pair[1]

## What the panel says once a roll lands. i is the roll's index in the game.
static func roll_text(game: Dictionary, i: int, stake: int) -> String:
	var pair: Array = game.rolls[i]
	var total: int = pair[0] + pair[1]
	var last: bool = i == game.rolls.size() - 1
	if last:
		if game.win:
			return "%d%s. You win $%d." % [total, "" if i == 0 else ", the point", stake]
		if i == 0:
			return "Craps, %d. You lose $%d." % [total, stake]
		return "Seven out. You lose $%d." % stake
	if i == 0:
		return "Point is %d. Roll it again before a 7." % total
	return "%d. Point is %d." % [total, game.point]

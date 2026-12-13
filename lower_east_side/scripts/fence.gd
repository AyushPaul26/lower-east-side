extends Interactable
## Buys stolen goods. No questions asked.

const Controls := preload("res://scripts/controls.gd")
const PRICES := {"car stereo": 140, "laptop bag": 220, "GPS unit": 90, "sunglasses case": 60, "phone": 160}

func _ready() -> void:
	setup("FENCE\nbuys stolen goods", Color(0.85, 0.7, 0.15), Vector3(1.2, 2.2, 1.2))
	marker.visible = false
	# Keep the floating title well clear of the shop's own sign board.
	label.position.y = 5.4
	var front := Art.bodega_front("PAWN  &  GOLD", Color(0.1, 0.1, 0.12), Color(0.08, 0.08, 0.1), false)
	front.position.z = -0.4
	add_child(front)
	var guy := Art.person({"Azul": Color(0.13, 0.13, 0.14), "Blanco": Color(0.85, 0.7, 0.2), "Negro": Color(0.05, 0.05, 0.05)})
	if guy:
		guy.position = Vector3(0.9, 0, 0.3)
		add_child(guy)
		Art.animate(guy, false)

func prompt(player) -> String:
	if player.carrying == "":
		return "The fence only buys goods. Hit some cars."
	return "%s: Sell %s ($%d)" % [Controls.use_key(), player.carrying, _price(player.carrying)]

func use(player) -> void:
	if player.carrying == "":
		return
	var item: String = player.carrying
	player.carry("")
	GameState.goods_sold += 1
	GameState.add_cash(_price(item), "sold " + item)

func _price(item: String) -> int:
	return PRICES.get(item, 80)

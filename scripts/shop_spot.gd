extends Area3D
## The village store counter: prices in one list, buying and selling through the same panel.

# EVERY price lives here. Change a number in this list and the shop follows: nothing
# else in the game hard-codes a price. `sell` is written out rather than computed from
# `buy`, so the two can be rebalanced without one silently dragging the other.
const CATALOG := [
	{"name": "خبز", "buy": 5, "sell": 3},
	{"name": "بن", "buy": 9, "sell": 5},
	{"name": "فانوس", "buy": 20, "sell": 11},
]

var mode := "buy"   # "buy" | "sell"

func prompt() -> String:
	return "اتكلم مع البيّاع"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("show_shop"):
		hud.show_shop(self, "متجر القرية", "")

func money_of() -> int:
	var game := get_tree().get_first_node_in_group("game")
	return int(game.money) if game else 0

func set_mode(m: String) -> void:
	mode = "sell" if m == "sell" else "buy"

## the rows the panel draws: what is for sale, or what the player can actually sell
func rows() -> Array:
	var out: Array = []
	var game := get_tree().get_first_node_in_group("game")
	for i in range(CATALOG.size()):
		var it: Dictionary = CATALOG[i]
		if mode == "buy":
			out.append({"label": "%s — %d $" % [it.name, it.buy], "idx": i})
		else:
			var have: int = int(game.inventory.get(it.name, 0)) if game else 0
			if have > 0:
				out.append({"label": "%s ×%d — %d $" % [it.name, have, it.sell], "idx": i})
	return out

func activate(i: int) -> void:
	if mode == "sell":
		sell(i)
	else:
		buy(i)

func buy(i: int) -> void:
	if i < 0 or i >= CATALOG.size():
		return
	var game := get_tree().get_first_node_in_group("game")
	if game == null:
		return
	var it: Dictionary = CATALOG[i]
	var price := int(it.buy)
	var hud := get_tree().get_first_node_in_group("hud")
	if int(game.money) < price:
		if hud:
			hud.show_message("مش معاك فلوس كفاية")
		return
	game.add_money(-price)
	game.add_item(String(it.name), 1)
	if hud:
		hud.refresh_shop()
		hud.show_message("اشتريت %s بـ %d $" % [it.name, price])

func sell(i: int) -> void:
	if i < 0 or i >= CATALOG.size():
		return
	var game := get_tree().get_first_node_in_group("game")
	if game == null:
		return
	var it: Dictionary = CATALOG[i]
	var hud := get_tree().get_first_node_in_group("hud")
	if int(game.inventory.get(it.name, 0)) <= 0:
		if hud:
			hud.show_message("معاكش %s تبيعه" % it.name)
		return
	game.add_item(String(it.name), -1)
	game.add_money(int(it.sell))
	if hud:
		hud.refresh_shop()
		hud.show_message("بعت %s بـ %d $" % [it.name, int(it.sell)])

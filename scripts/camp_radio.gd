extends Area3D
## The old radio on the plank table in the forest camp: the reason the wall has a frequency.

var taken := false

func _ready() -> void:
	collision_layer = 1
	collision_mask = 2
	_refresh()

func _process(_delta: float) -> void:
	_refresh()

func _refresh() -> void:
	var g := get_tree().get_first_node_in_group("game")
	var st := 0
	if g != null and g.get("stage") != null:
		st = int(g.get("stage"))
	var want := st == 10 and not taken
	if want and not is_in_group("interactable"):
		add_to_group("interactable")
	elif not want and is_in_group("interactable"):
		remove_from_group("interactable")

func prompt() -> String:
	return "خد الراديو"

func interact(_player: Node) -> void:
	if taken:
		return
	taken = true
	remove_from_group("interactable")
	visible = false
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.toast("خدت الراديو")
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_radio_taken"):
		game.on_radio_taken()

extends Area3D
## The middle desk at the station: where the radio from the camp has to end up.

var placed := false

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
	var want := st == 11 and not placed
	if want and not is_in_group("interactable"):
		add_to_group("interactable")
	elif not want and is_in_group("interactable"):
		remove_from_group("interactable")

func prompt() -> String:
	return "حط الراديو على المكتب"

func interact(_player: Node) -> void:
	if placed:
		return
	placed = true
	remove_from_group("interactable")
	var parent := get_parent()
	if parent:
		var dr := parent.find_child("DeskRadio", true, false)
		if dr is Node3D:
			(dr as Node3D).visible = true
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.toast("الراديو على المكتب")
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_radio_placed"):
		game.on_radio_placed()

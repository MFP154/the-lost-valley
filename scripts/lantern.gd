extends Area3D
## Daniel's lantern, left at the camp. Picking it up starts the side task's
## second half: carry it back to him.

var taken := false

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("lantern")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "خد الكشاف" if not taken else ""

func interact(_player: Node) -> void:
	if taken:
		return
	taken = true
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.toast("لمّيت الكشاف. رجّعه لدانيال")
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_lantern_taken"):
		game.on_lantern_taken()
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.25)
	tw.tween_callback(func() -> void: visible = false)

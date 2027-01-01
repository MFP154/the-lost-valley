extends Area3D
## The flashlight on the store counter: the one thing Daniel tells you to take.

var taken := false

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "خد الكشاف"

func interact(_player: Node) -> void:
	if taken:
		return
	taken = true
	visible = false
	set_deferred("monitorable", false)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_flashlight"):
		game.on_flashlight()

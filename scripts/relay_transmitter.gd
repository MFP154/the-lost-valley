extends Area3D
## The old transmitter inside the north relay hut: the other end of 47.2.
## The scene text lives in game.gd, because what it says depends on the stage.

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("relay_prompt"):
		return game.relay_prompt()
	return "افحص جهاز الإرسال"

func interact(_player: Node) -> void:
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_relay_transmitter"):
		game.on_relay_transmitter()

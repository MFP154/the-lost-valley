extends Area3D
## The trigger around a horse: it only forwards to the horse it belongs to.

func prompt() -> String:
	var h := get_parent()
	return h.prompt() if h and h.has_method("prompt") else ""

func interact(player: Node) -> void:
	var h := get_parent()
	if h and h.has_method("interact"):
		h.interact(player)

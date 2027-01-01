extends Area3D
## Reaching the old eastern gate closes stage 18.

var fired := false

func _ready() -> void:
	body_entered.connect(_on_body)

func _on_body(b: Node) -> void:
	if fired or b == null:
		return
	if not b.is_in_group("player"):
		return
	var g := get_tree().get_first_node_in_group("game")
	if g == null or int(g.get("stage")) < 18:
		return
	fired = true
	if g.has_method("on_reached_east"):
		g.on_reached_east()

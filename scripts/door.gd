extends Area3D
## A door that swings open and shut when Adam interacts with it.

var pivot: Node3D
var open := false
var _busy := false

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "أغلق الباب" if open else "افتح الباب"

func interact(_player: Node) -> void:
	if _busy or pivot == null:
		return
	_busy = true
	if Engine.has_singleton("SFX") == false and get_node_or_null("/root/SFX"):
		get_node("/root/SFX").door()
	var target := deg_to_rad(-105.0) if not open else 0.0
	var tw := create_tween()
	tw.tween_property(pivot, "rotation:y", target, 0.55).set_trans(Tween.TRANS_SINE)
	tw.finished.connect(func(): _busy = false)
	open = not open
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.toast("الباب" + ("اتفتح" if open else "اتقفل"))

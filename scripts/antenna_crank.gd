extends Area3D
## The winch at the foot of the mast: it brings the dropped antenna boom back up.

var done := false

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
	# a save taken after the boom was raised must load with it up: the boom angle
	# is geometry, not saved state, so it has to be rebuilt from the stage
	if st >= 16 and not done:
		done = true
		var beacon0 := get_tree().get_first_node_in_group("signal_beacon")
		if beacon0:
			var bm: Node3D = beacon0.find_child("AntennaPivot", true, false) as Node3D
			if bm:
				bm.rotation.z = 0.0
			if beacon0.has_method("antenna_up"):
				beacon0.call("antenna_up")
	var want := st == 15 and not done
	if want and not is_in_group("interactable"):
		add_to_group("interactable")
	elif not want and is_in_group("interactable"):
		remove_from_group("interactable")

func prompt() -> String:
	return "ارفع الأريل"

func interact(_player: Node) -> void:
	if done:
		return
	done = true
	remove_from_group("interactable")
	var beacon := get_tree().get_first_node_in_group("signal_beacon")
	var boom: Node3D = null
	if beacon:
		boom = beacon.find_child("AntennaPivot", true, false) as Node3D
	var hud := get_tree().get_first_node_in_group("hud")
	if boom:
		if hud:
			hud.toast("الونش بيلف… الأريل طالع")
		var tw := create_tween()
		tw.tween_property(boom, "rotation:z", 0.0, 2.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await tw.finished
	if beacon and beacon.has_method("antenna_up"):
		beacon.antenna_up()
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_antenna_up"):
		game.on_antenna_up()

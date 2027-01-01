extends Area3D
## The village well. Pull the bucket up, then drink. Visible state: the bucket
## travels down the shaft and comes back with water in it.

var bucket: Node3D
var rope: Node3D
var water_disc: Node3D
var filled := false
var _busy := false
var _top_y := 0.0
var _low_y := 0.0

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2
	if bucket:
		_top_y = bucket.position.y
		_low_y = _top_y - 1.5

func prompt() -> String:
	if filled:
		return "اشرب من الجردل"
	return "اسحب جردل من البئر"

func interact(_player: Node) -> void:
	if _busy:
		return
	_busy = true
	var hud := get_tree().get_first_node_in_group("hud")
	if filled:
		# drink: the bucket empties, so the state change is visible in both directions
		filled = false
		if water_disc:
			water_disc.visible = false
		var s := get_node_or_null("/root/SFX")
		if s:
			s.splash()
		if hud:
			hud.toast("شربت ميه ساقعة، والجردل فضى")
		_busy = false
		return

	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.splash()
	if bucket == null:
		filled = true
		if hud:
			hud.toast("الجردل بقى مليان")
		_busy = false
		return

	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE)
	tw.tween_property(bucket, "position:y", _low_y, 0.55).set_ease(Tween.EASE_IN)
	tw.tween_interval(0.22)
	if rope:
		tw.parallel().tween_property(rope, "scale:y", 1.75, 0.55)
	tw.tween_property(bucket, "position:y", _top_y, 0.6).set_ease(Tween.EASE_OUT)
	if rope:
		tw.parallel().tween_property(rope, "scale:y", 1.0, 0.6)
	tw.tween_callback(func() -> void:
		filled = true
		if water_disc:
			water_disc.visible = true
		if hud:
			hud.toast("طلّع الجردل، مليان ميه")
		_busy = false)

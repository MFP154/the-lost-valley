extends Area3D
## The camp fire: Adam can put it out and light it again.

var lit := true

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "اطفي النار" if lit else "ولّع النار"

func _set_lit(on: bool) -> void:
	var fire := get_parent()
	var snd := fire.get_node_or_null("FireSound")
	if snd and snd is AudioStreamPlayer3D:
		var sp := snd as AudioStreamPlayer3D
		var tw := create_tween()
		if on:
			if not sp.playing:
				sp.volume_db = -40.0
				sp.play()
			tw.tween_property(sp, "volume_db", -5.0, 1.2)
		else:
			tw.tween_property(sp, "volume_db", -40.0, 1.0)
			tw.tween_callback(sp.stop)
	for n in fire.get_children():
		var nm := str(n.name)
		if nm.begins_with("Flame") or nm == "FireLight" or nm == "FireGlow" or nm == "Ember":
			if n is Node3D:
				(n as Node3D).visible = on

func interact(_player: Node) -> void:
	lit = not lit
	_set_lit(lit)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.toast("آدم طفى النار. الدخان لسه طالع." if not lit else "آدم ولّع النار تاني، والضوء رجع على الخيمة.")
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_camp_fire"):
		game.on_camp_fire(lit)

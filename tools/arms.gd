extends SceneTree
func _initialize() -> void:
	var path := OS.get_environment("LV_GLB")
	var src: Node3D = load(path).instantiate()
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	var a: Animation = ap.get_animation("mixamo_com")
	for i in a.get_track_count():
		var tp: String = str(a.track_get_path(i))
		if tp.find("Arm") >= 0 or tp.find("Shoulder") >= 0:
			var v = a.track_get_key_value(i, 0)
			print(tp, " type=", a.track_get_type(i), " keys=", a.track_get_key_count(i), " v0=", v)
	quit()

extends SceneTree
var _f := 0
func _initialize() -> void:
	var p := OS.get_environment("LV_GLB")
	var src: Node3D = load(p).instantiate()
	root.add_child(src)
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	if ap != null:
		ap.play("mixamo_com")
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.look_at_from_position(Vector3(0.9, 1.35, 3.0), Vector3(0.0, 1.0, 0.0))
	cam.current = true
	root.add_child(cam)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	l.shadow_enabled = false
	root.add_child(l)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.42, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 1.0
	we.environment = env
	root.add_child(we)
	print("RAW ", p)
func _process(_d: float) -> bool:
	_f += 1
	if _f < 40:
		return false
	var img := root.get_texture().get_image()
	var out := OS.get_environment("LV_OUT")
	img.save_png(out)
	print("SAVED ", out, " ", img.get_size())
	return true

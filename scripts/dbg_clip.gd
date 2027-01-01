extends SceneTree

func _init() -> void:
	var src: Node = load("res://assets/punching.glb").instantiate()
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	print("AP=", ap)
	if ap != null:
		print("ANIMS=", ap.get_animation_list())
		var a: Animation = ap.get_animation("mixamo_com")
		if a != null:
			print("TRACKS=", a.get_track_count(), " len=", a.length)
			for ti in range(mini(6, a.get_track_count())):
				print("TRACK ", ti, " type=", a.track_get_type(ti), " path=[", String(a.track_get_path(ti)), "]")
	var m: Node = load("res://assets/adam_idle_20k.glb").instantiate()
	for n in m.find_children("*", "Skeleton3D", true, false):
		var s := n as Skeleton3D
		print("SKEL ", s.name, " bones=", s.get_bone_count())
		for i in range(mini(6, s.get_bone_count())):
			print("  B", i, " [", s.get_bone_name(i), "]")
		break
	src.free()
	m.free()
	quit()

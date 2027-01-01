extends SceneTree
func _init() -> void:
	var ps := load("res://assets/swat_idle.glb")
	var n: Node = ps.instantiate()
	root.add_child(n)
	var count := 0
	for s in n.find_children("*", "Skeleton3D", true, false):
		var sk := s as Skeleton3D
		count += 1
		print("SKEL ", sk.get_path(), " bones=", sk.get_bone_count())
		for i in range(sk.get_bone_count()):
			var bn := sk.get_bone_name(i)
			if bn.to_lower().contains("hand"):
				print("  B ", i, " ", bn)
	print("skeletons=", count)
	quit()

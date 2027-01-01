extends SceneTree

func _init() -> void:
	for path in ["res://assets/daniel_idle.glb", "res://assets/adam_idle_20k.glb"]:
		var ps := load(path)
		var n: Node = ps.instantiate()
		root.add_child(n)
		var sk: Skeleton3D = null
		for s in n.find_children("*", "Skeleton3D", true, false):
			sk = s as Skeleton3D
			break
		if sk == null:
			print(path, " no skel")
			continue
		await process_frame
		await process_frame
		for i in range(sk.get_bone_count()):
			var bn := sk.get_bone_name(i)
			if bn.ends_with("RightHand"):
				var g: Transform3D = sk.global_transform * sk.get_bone_global_pose(i)
				print(path.get_file(), " hand=", bn)
				print("  origin=", g.origin)
				print("  X=", g.basis.x.normalized(), " Y=", g.basis.y.normalized(), " Z=", g.basis.z.normalized())
		n.queue_free()
	quit()

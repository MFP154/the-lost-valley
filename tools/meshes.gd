extends SceneTree
func _initialize() -> void:
	var p := OS.get_environment("LV_GLB")
	var src: Node3D = load(p).instantiate()
	root.add_child(src)
	print("FILE ", p)
	var stack: Array = [src]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			print("MESH path=", str(src.get_path_to(mi)), " surf=", (mi.mesh.get_surface_count() if mi.mesh else -1), " skin=", mi.skin != null, " skelpath=", str(mi.skeleton))
			if mi.skin != null:
				print("   binds=", mi.skin.get_bind_count())
	quit()

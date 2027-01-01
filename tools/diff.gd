extends SceneTree
func names(p: String) -> Array:
	var src: Node3D = load(p).instantiate()
	var out: Array = []
	var stack: Array = [src]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Skeleton3D:
			for i in n.get_bone_count():
				out.append(str(n.get_bone_name(i)).split("_", true, 1)[1] if str(n.get_bone_name(i)).find("_") >= 0 else str(n.get_bone_name(i)))
			break
	src.free()
	return out
func _initialize() -> void:
	var boss := names("res://assets/south_elder_idle.glb")
	var brian := names("res://assets/daniel_idle.glb")
	var extra: Array = []
	for b in boss:
		if not brian.has(b):
			extra.append(b)
	var missing: Array = []
	for b in brian:
		if not boss.has(b):
			missing.append(b)
	print("BOSS ", boss.size(), " BRIAN ", brian.size())
	print("ONLY_IN_BOSS ", extra)
	print("ONLY_IN_BRIAN ", missing)
	quit()

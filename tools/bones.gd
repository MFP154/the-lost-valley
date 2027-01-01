extends SceneTree
func _initialize() -> void:
	var p := OS.get_environment("LV_GLB")
	var src: Node3D = load(p).instantiate()
	root.add_child(src)
	print("FILE ", p)
	var stack: Array = [src]
	var skels: Array = []
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Skeleton3D:
			skels.append(n)
	print("SKELETON_COUNT ", skels.size())
	for sk in skels:
		var dup: Array = []
		var seen := {}
		for i in sk.get_bone_count():
			var bn := str(sk.get_bone_name(i))
			if seen.has(bn):
				dup.append(bn)
			seen[bn] = true
		print("SKEL path=", str(src.get_path_to(sk)), " bones=", sk.get_bone_count(), " dups=", dup)
		var arm: Array = []
		for i in sk.get_bone_count():
			var bn2 := str(sk.get_bone_name(i))
			if bn2.find("Arm") >= 0 or bn2.find("Shoulder") >= 0:
				arm.append(bn2)
		print("SKEL ARM_BONES ", arm)
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	if ap == null:
		print("NO ANIMATION PLAYER")
		quit()
		return
	print("AP path=", str(src.get_path_to(ap)), " libs=", ap.get_animation_library_list())
	var lib := ap.get_animation_library("")
	var a: Animation = lib.get_animation("mixamo_com")
	var bad: Array = []
	for i in a.get_track_count():
		var tp := str(a.track_get_path(i))
		var node := src.get_node_or_null(NodePath(tp.split(":")[0]))
		if node == null:
			bad.append(tp)
	print("TRACKS ", a.get_track_count(), " UNRESOLVED_NODE ", bad.size(), " ", bad.slice(0, 6))
	quit()

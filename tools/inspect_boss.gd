extends SceneTree

func _initialize() -> void:
	var path := "res://assets/south_elder_idle.glb"
	if OS.get_environment("LV_GLB") != "":
		path = OS.get_environment("LV_GLB")
	var src: Node3D = load(path).instantiate()
	var stack: Array = [src]
	var skel: Skeleton3D = null
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Skeleton3D and skel == null:
			skel = n
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	var a: Animation = null
	if ap != null:
		a = ap.get_animation("mixamo_com")
	print("FILE ", path)
	print("BONES ", skel.get_bone_count() if skel != null else -1)
	if skel != null:
		var names: Array = []
		for i in skel.get_bone_count():
			names.append(str(skel.get_bone_name(i)))
		print("FIRST ", names.slice(0, 8))
		print("LAST ", names.slice(maxi(0, names.size() - 6), names.size()))
		var arms: Array = []
		for nm in names:
			if str(nm).to_lower().find("arm") >= 0 or str(nm).to_lower().find("shoulder") >= 0:
				arms.append(nm)
		print("ARM_BONES ", arms)
	if a != null:
		print("TRACKS ", a.get_track_count(), " len=", a.length)
		var bones := {}
		if skel != null:
			for i in skel.get_bone_count():
				bones[str(skel.get_bone_name(i))] = true
		var missing := []
		var hit := {}
		for i in a.get_track_count():
			var tp: String = str(a.track_get_path(i))
			var bn: String = tp.split(":")[1] if tp.find(":") >= 0 else tp
			hit[bn] = true
			if not bones.has(bn):
				missing.append(bn)
		print("TRACK_BONES_MISSING_IN_SKELETON ", missing)
		var unanimated := []
		for bn in bones.keys():
			if not hit.has(bn):
				unanimated.append(bn)
		print("BONES_WITHOUT_TRACK ", unanimated)
	quit()

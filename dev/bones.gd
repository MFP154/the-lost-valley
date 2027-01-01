extends SceneTree

func _init() -> void:
	var ps := load("res://assets/adam_idle_20k.glb")
	var n: Node = ps.instantiate()
	root.add_child(n)
	for s in n.find_children("*", "Skeleton3D", true, false):
		var sk := s as Skeleton3D
		print("BONES ", sk.get_bone_count())
		for i in range(sk.get_bone_count()):
			print("B ", i, " ", sk.get_bone_name(i))
	quit()

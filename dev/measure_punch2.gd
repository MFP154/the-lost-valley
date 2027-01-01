extends SceneTree

func _init() -> void:
	var ps := load("res://assets/adam_idle_20k.glb")
	var n: Node = ps.instantiate()
	root.add_child(n)
	var sk: Skeleton3D = null
	for s in n.find_children("*", "Skeleton3D", true, false):
		sk = s as Skeleton3D
		break
	var arm := -1
	var fore := -1
	var hand := -1
	for i in range(sk.get_bone_count()):
		var bn := sk.get_bone_name(i).to_lower()
		if bn.contains("rightforearm"):
			fore = i
		elif bn.contains("rightarm"):
			arm = i
		elif bn.contains("righthand"):
			hand = i
	var ra := sk.get_bone_rest(arm).basis.get_rotation_quaternion()
	var rf := sk.get_bone_rest(fore).basis.get_rotation_quaternion()
	var rs := sk.get_bone_rest(3).basis.get_rotation_quaternion()
	await process_frame
	await process_frame
	var base: Vector3 = sk.global_transform * sk.get_bone_global_pose(hand).origin
	for az in [-90.0, -75.0, -60.0]:
		for fz in [-40.0, -20.0, 0.0, 20.0, 40.0]:
			sk.set_bone_pose_rotation(arm, ra * Quaternion(Vector3.BACK, deg_to_rad(az)))
			sk.set_bone_pose_rotation(fore, rf * Quaternion(Vector3.BACK, deg_to_rad(fz)))
			await process_frame
			await process_frame
			var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(hand).origin
			print("armZ %.0f foreZ %.0f d=(%.3f, %.3f, %.3f)" % [az, fz, p.x - base.x, p.y - base.y, p.z - base.z])
	print("base=", base)
	quit()

extends SceneTree

func _init() -> void:
	var ps := load("res://assets/adam_idle_20k.glb")
	var n: Node = ps.instantiate()
	root.add_child(n)
	var sk: Skeleton3D = null
	for s in n.find_children("*", "Skeleton3D", true, false):
		sk = s as Skeleton3D
		break
	if sk == null:
		print("no skeleton")
		quit()
		return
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
	print("idx arm=", arm, " fore=", fore, " hand=", hand)
	var rest_arm := sk.get_bone_rest(arm).basis.get_rotation_quaternion()
	var rest_fore := sk.get_bone_rest(fore).basis.get_rotation_quaternion()
	await process_frame
	await process_frame
	var base: Vector3 = sk.global_transform * sk.get_bone_global_pose(hand).origin
	print("base hand=", base)
	for ax in ["X", "Y", "Z"]:
		for deg in [-90.0, -60.0, 60.0, 90.0]:
			var v := Vector3.ZERO
			if ax == "X":
				v = Vector3.RIGHT
			elif ax == "Y":
				v = Vector3.UP
			else:
				v = Vector3.BACK
			sk.set_bone_pose_rotation(arm, rest_arm * Quaternion(v, deg_to_rad(deg)))
			await process_frame
			await process_frame
			var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(hand).origin
			print("arm %s %.0f d=(%.3f, %.3f, %.3f)" % [ax, deg, p.x - base.x, p.y - base.y, p.z - base.z])
			sk.set_bone_pose_rotation(arm, rest_arm)
			await process_frame
	# forearm extension with the arm swung forward on the best axis (X)
	for deg in [-90.0, -60.0, -30.0, 30.0]:
		sk.set_bone_pose_rotation(arm, rest_arm * Quaternion(Vector3.RIGHT, deg_to_rad(-80.0)))
		sk.set_bone_pose_rotation(fore, rest_fore * Quaternion(Vector3.RIGHT, deg_to_rad(deg)))
		await process_frame
		await process_frame
		var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(hand).origin
		print("fore X %.0f d=(%.3f, %.3f, %.3f)" % [deg, p.x - base.x, p.y - base.y, p.z - base.z])
		sk.set_bone_pose_rotation(fore, rest_fore)
	await process_frame
	quit()

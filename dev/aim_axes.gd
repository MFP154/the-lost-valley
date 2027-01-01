extends SceneTree
# pure-transform measurement: which local axis of the swat rig's RightArm swings the
# arm FORWARD (toward the model's own face side)? Computed from the rest chain, so it
# does not depend on the AnimationPlayer or on a frame being processed.
func _init() -> void:
	var ps: PackedScene = load("res://assets/swat_idle.glb")
	var n: Node3D = ps.instantiate()
	root.add_child(n)
	n.rotation.y = PI
	var sk: Skeleton3D = null
	for s in n.find_children("*", "Skeleton3D", true, false):
		sk = s as Skeleton3D
		break
	var ia := sk.find_bone("mixamorig_RightArm")
	var ifa := sk.find_bone("mixamorig_RightForeArm")
	var ih := sk.find_bone("mixamorig_RightHand")
	var ihead := sk.find_bone("mixamorig_Head")
	# accumulated rest global for every bone
	var glob: Array = []
	glob.resize(sk.get_bone_count())
	for i in range(sk.get_bone_count()):
		var p := sk.get_bone_parent(i)
		var t: Transform3D = sk.get_bone_rest(i)
		glob[i] = (glob[p] * t) if p >= 0 else t
	print("HEAD rest global origin=", (glob[ihead] as Transform3D).origin)
	print("HAND rest global origin=", (glob[ih] as Transform3D).origin)
	print("ARM  rest global origin=", (glob[ia] as Transform3D).origin)
	var base: Transform3D = glob[sk.get_bone_parent(ia)] * sk.get_bone_rest(ia)
	for axis_name in ["X", "Y", "Z"]:
		for ang in [-90.0, -75.0, -45.0, 45.0, 75.0, 90.0]:
			var ax := Vector3.RIGHT
			if axis_name == "Y":
				ax = Vector3.UP
			elif axis_name == "Z":
				ax = Vector3.BACK
			var q := Quaternion(ax, deg_to_rad(ang))
			var arm_t: Transform3D = base * Transform3D(Basis(q), Vector3.ZERO)
			var hand_t: Transform3D = arm_t * sk.get_bone_rest(ifa) * sk.get_bone_rest(ih)
			var h: Vector3 = hand_t.origin
			print("AXIS %s %+.0f  hand=(%.3f, %.3f, %.3f)" % [axis_name, ang, h.x, h.y, h.z])
	quit()

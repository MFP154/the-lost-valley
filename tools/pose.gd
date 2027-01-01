extends SceneTree
var _src: Node3D
var _sk: Skeleton3D
var _n := 0
func _initialize() -> void:
	var p := OS.get_environment("LV_GLB")
	_src = load(p).instantiate()
	root.add_child(_src)
	var stack: Array = [_src]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Skeleton3D and _sk == null:
			_sk = n
	var ap: AnimationPlayer = _src.get_node_or_null("AnimationPlayer")
	ap.play("mixamo_com")
	print("FILE ", p)
func _process(_d: float) -> bool:
	_n += 1
	if _n < 20:
		return false
	for nm in ["LeftShoulder", "LeftArm", "LeftForeArm", "RightShoulder", "RightArm", "RightForeArm"]:
		for i in _sk.get_bone_count():
			if str(_sk.get_bone_name(i)).ends_with(nm):
				var rest := _sk.get_bone_rest(i).basis.get_rotation_quaternion()
				var now := _sk.get_bone_pose_rotation(i)
				print(nm, " rest=", rest, " pose=", now, " angle_diff=", rad_to_deg(rest.angle_to(now)))
				break
	return true

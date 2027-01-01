extends Node3D
## A held weapon, built from shaped pieces so it costs no download and matches the
## low-poly village. Built in the hand bone's own frame: +X is the way the fingers
## point (forward when the arm hangs), +Z is down through the palm.

static func build_pistol() -> Node3D:
	var root := Node3D.new()
	root.name = "Pistol"
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.16, 0.17, 0.19)
	steel.metallic = 0.7
	steel.roughness = 0.45
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.28, 0.17, 0.10)
	wood.roughness = 0.8
	# slide and barrel run forward along the hand
	_piece(root, Vector3(0.19, 0.032, 0.038), Vector3(0.10, 0.0, -0.005), steel)
	_piece(root, Vector3(0.05, 0.026, 0.030), Vector3(0.215, 0.0, -0.004), steel)
	# the grip drops through the palm
	var grip := _piece(root, Vector3(0.045, 0.034, 0.115), Vector3(0.020, 0.0, 0.062), wood)
	grip.rotation.y = deg_to_rad(8.0)
	# keep the slide clear of the thigh: the hand's +Y points out from the body
	root.position = Vector3(0.0, 0.035, 0.0)
	root.rotation.y = deg_to_rad(-6.0)
	# trigger guard
	_piece(root, Vector3(0.010, 0.030, 0.048), Vector3(0.055, 0.0, 0.028), steel)
	return root

static func _piece(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

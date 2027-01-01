extends Area3D
## A pile of coins lying in the world. Press E and the money goes in the purse.

var value := 3
var count := 3
var taken := false
var _spin := 0.0
var _mesh: Node3D

func _ready() -> void:
	add_to_group("interactable")
	_mesh = Node3D.new()
	add_child(_mesh)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.80, 0.34)
	gold.metallic = 0.75
	gold.roughness = 0.28
	# one merged mesh for the gold and one for the leather: same pile, 2 draws instead of up to 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(maxi(3, count)):
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.085
		cyl.bottom_radius = 0.085
		cyl.height = 0.020
		cyl.radial_segments = 12
		cyl.rings = 1
		var a := float(i) * 2.1
		var r := 0.14 + 0.05 * float(i % 3)
		var pos := Vector3(cos(a) * r, 0.011 + float(i % 3) * 0.022, sin(a) * r)
		st.append_from(cyl, 0, Transform3D(Basis(Vector3.UP, float(i) * 0.7), pos))
	var coin := MeshInstance3D.new()
	coin.mesh = st.commit()
	coin.material_override = gold
	_mesh.add_child(coin)
	# the purse the coins spilled out of, so the pile reads at a distance
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.36, 0.22, 0.12)
	leather.roughness = 0.85
	var lt := SurfaceTool.new()
	lt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sph := SphereMesh.new()
	sph.radius = 0.13
	sph.height = 0.26
	sph.radial_segments = 12
	sph.rings = 6
	lt.append_from(sph, 0, Transform3D(Basis().scaled(Vector3(1.0, 0.82, 0.9)), Vector3(0.0, 0.10, -0.02)))
	var tor := TorusMesh.new()
	tor.inner_radius = 0.045
	tor.outer_radius = 0.062
	tor.rings = 12
	tor.ring_segments = 6
	lt.append_from(tor, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.19, -0.02)))
	var pouch := MeshInstance3D.new()
	pouch.mesh = lt.commit()
	pouch.material_override = leather
	_mesh.add_child(pouch)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.1
	cs.shape = sh
	add_child(cs)

func _process(delta: float) -> void:
	if _mesh and not taken:
		_spin += delta * 0.9
		_mesh.rotation.y = _spin

func prompt() -> String:
	return "خد الفلوس (%d)" % value

func interact(_player: Node) -> void:
	if taken:
		return
	taken = true
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("add_money"):
		game.add_money(value)
	queue_free()

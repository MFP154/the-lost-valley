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
	for i in range(maxi(3, count)):
		var coin := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.085
		cyl.bottom_radius = 0.085
		cyl.height = 0.020
		coin.mesh = cyl
		coin.material_override = gold
		# a handful scattered where the purse fell, not a neat stack
		var a := float(i) * 2.1
		var r := 0.14 + 0.05 * float(i % 3)
		coin.position = Vector3(cos(a) * r, 0.011 + float(i % 3) * 0.022, sin(a) * r)
		coin.rotation.y = float(i) * 0.7
		_mesh.add_child(coin)
	# the purse the coins spilled out of, so the pile reads at a distance
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.36, 0.22, 0.12)
	leather.roughness = 0.85
	var pouch := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.13
	sph.height = 0.26
	pouch.mesh = sph
	pouch.material_override = leather
	pouch.position = Vector3(0.0, 0.10, -0.02)
	pouch.scale = Vector3(1.0, 0.82, 0.9)
	_mesh.add_child(pouch)
	var tie := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.045
	tor.outer_radius = 0.062
	tie.mesh = tor
	tie.material_override = leather
	tie.position = Vector3(0.0, 0.19, -0.02)
	tie.rotation.x = PI * 0.5
	_mesh.add_child(tie)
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

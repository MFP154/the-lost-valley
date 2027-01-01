extends CharacterBody3D
## A horse: a real rigged model (Quaternius "Animated Animal Pack", CC0) with a
## 50-bone skeleton and idle/walk/gallop clips. The player walks up, presses
## interact, and rides it; the movement input then drives the horse, not the man.

const WALK_SPEED := 3.0
const GALLOP_SPEED := 7.4
const ACCEL := 9.0
const TURN := 3.4
const GRAVITY := 18.0
const TARGET_HEIGHT := 1.62   # withers, metres
const MODEL_WITHERS := 2.95   # measured on screen: the raw model is about twice a real horse
const WANT_WITHERS := 1.56

var ridden := false
var rider: CharacterBody3D = null
var speed := 0.0
var _yaw := 0.0
var _anim: AnimationPlayer
var _anim_name := ""
var _skel: Skeleton3D
var _seat: Node3D
var _girth: MeshInstance3D
var _stirrups: Array = []

func _ready() -> void:
	add_to_group("horse")
	collision_layer = 1
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.35
	cs.shape = cap
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)
	_build_model()
	_build_saddle()
	# a wide trigger so the player can reach it without pixel-hunting the body
	var mount := Area3D.new()
	mount.name = "MountTrigger"
	mount.set_script(load("res://scripts/horse_mount.gd"))
	mount.add_to_group("interactable")
	var mcs := CollisionShape3D.new()
	var msh := SphereShape3D.new()
	msh.radius = 3.0
	mcs.shape = msh
	mount.add_child(mcs)
	mount.position = Vector3(0, 1.2, 0)
	add_child(mount)

func _build_model() -> void:
	var packed: PackedScene = load("res://assets/horse.glb")
	if packed == null:
		push_warning("horse.glb missing")
		return
	var src: Node3D = packed.instantiate()
	add_child(src)
	# the source is authored at its own scale. A skinned mesh reports a tiny local AABB,
	# so the height is measured from the rig itself: the spread of the bone origins.
	_skel = null
	for n in src.find_children("*", "Skeleton3D", true, false):
		_skel = n as Skeleton3D
		break
	var rig_h := 0.0
	if _skel and _skel.get_bone_count() > 0:
		var lo := 1.0e9
		var hi := -1.0e9
		for i in range(_skel.get_bone_count()):
			var p: Vector3 = _skel.get_bone_global_pose(i).origin
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		rig_h = hi - lo
	# the armature carries a 100x scale of its own, so the rig numbers say nothing about
	# the size the mesh draws at. The back height was measured on screen against markers
	# placed at known heights: the model's withers sits at 2.95 m in its own space.
	var fit := WANT_WITHERS / MODEL_WITHERS
	src.scale = Vector3(fit, fit, fit)
	print("HORSE rig height=", rig_h, " fit=", fit)
	# the glTF materials import fully metallic, same trap as the characters
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi2 := n as MeshInstance3D
		if mi2.mesh == null:
			continue
		for si in mi2.mesh.get_surface_count():
			var m = mi2.mesh.surface_get_material(si)
			if m is StandardMaterial3D:
				var sm: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
				sm.metallic = 0.0
				sm.roughness = clampf(sm.roughness, 0.6, 0.95)
				mi2.set_surface_override_material(si, sm)
	_anim = null
	for n in src.find_children("*", "AnimationPlayer", true, false):
		_anim = n as AnimationPlayer
		break
	if _anim:
		var clips := _anim.get_animation_list()
		var pick: Callable = func(prefix: String) -> String:
			for c in clips:
				if String(c).to_lower().ends_with(prefix):
					return String(c)
			return ""
		var idle: String = pick.call("idle")
		var walk: String = pick.call("walk")
		var gallop: String = pick.call("gallop")
		if idle != "":
			_anim.play(idle)
			_anim_name = "idle"
		# keep the clip names the state machine asks for
		_clip_idle = idle
		_clip_walk = walk
		_clip_gallop = gallop
	print("HORSE model scale=", fit, " bones=", (_skel.get_bone_count() if _skel else 0), " clips=", (_anim.get_animation_list().size() if _anim else 0))

var _clip_idle := ""
var _clip_walk := ""
var _clip_gallop := ""

func _build_saddle() -> void:
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.60, 0.39, 0.21)
	leather.roughness = 0.65
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.28, 0.17, 0.10)
	dark.roughness = 0.8
	var blanket := StandardMaterial3D.new()
	blanket.albedo_color = Color(0.55, 0.18, 0.15)
	blanket.roughness = 0.92
	# the saddle is a handful of shaped pieces, not two boxes: a seat with a rise at the
	# front and the back, a skirt hanging on each side, and a girth around the barrel
	_seat = Node3D.new()
	_seat.name = "Seat"
	add_child(_seat)
	_piece(_seat, Vector3(0.74, 0.06, 0.92), Vector3(0, -0.03, 0), blanket)      # blanket
	_piece(_seat, Vector3(0.56, 0.10, 0.70), Vector3(0, 0.02, 0), leather)       # seat base
	_piece(_seat, Vector3(0.30, 0.20, 0.16), Vector3(0, 0.10, 0.31), leather)    # pommel
	_piece(_seat, Vector3(0.44, 0.24, 0.13), Vector3(0, 0.12, -0.33), leather)   # cantle
	_piece(_seat, Vector3(0.05, 0.40, 0.54), Vector3(0.34, -0.22, -0.02), leather)  # skirt R
	_piece(_seat, Vector3(0.05, 0.40, 0.54), Vector3(-0.34, -0.22, -0.02), leather) # skirt L
	# girth and stirrups are placed from a measured belly line, not guessed heights:
	# the ring wraps the barrel and the straps end on a stirrup beside the belly
	_girth = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.26
	tor.outer_radius = 0.30
	_girth.mesh = tor
	_girth.material_override = dark
	_girth.rotation_degrees = Vector3(90, 0, 0)
	_seat.add_child(_girth)
	_stirrups.clear()
	for sx in [0.33, -0.33]:
		var strap := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.035, 0.30, 0.06)
		strap.mesh = sb
		strap.material_override = dark
		_seat.add_child(strap)
		var iron := MeshInstance3D.new()
		var it := TorusMesh.new()
		it.inner_radius = 0.055
		it.outer_radius = 0.075
		iron.mesh = it
		iron.material_override = dark
		iron.rotation_degrees = Vector3(90, 0, 0)
		_seat.add_child(iron)
		_stirrups.append({"strap": strap, "iron": iron, "x": sx})
	_place_saddle.call_deferred()

func _piece(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

func _place_saddle() -> void:
	if _seat == null:
		return
	# the seat sits at the withers height in the horse's own space and a hand's width
	# back from the neck: measured, not read from the rig (the rig lives in a 100x space)
	var sy := WANT_WITHERS
	var env_y := OS.get_environment("LV_SADDLE_Y")
	if env_y != "":
		sy = float(env_y)
	_seat.position = Vector3(0, sy, -0.20)
	# find the underside of the barrel with a ray fired up through the belly
	var belly := sy - 0.55
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(global_position.x, 0.30, global_position.z - 0.20),
		Vector3(global_position.x, sy + 0.30, global_position.z - 0.20))
	var hit := space.intersect_ray(q)
	if hit:
		belly = (hit["position"] as Vector3).y
	var mid := (belly + sy) * 0.5
	var rad := maxf(0.18, (sy - belly) * 0.5 * 0.94)
	if _girth:
		_girth.position = Vector3(0, mid - sy, 0.06)
		var m: TorusMesh = _girth.mesh
		m.inner_radius = rad - 0.035
		m.outer_radius = rad
		_girth.scale = Vector3(1.0, 1.0, 1.25)
	for it in _stirrups:
		var top: float = -0.42
		var bot: float = (belly + 0.02) - sy
		var midy: float = (top + bot) * 0.5
		var strap: MeshInstance3D = it["strap"]
		strap.position = Vector3(it["x"], midy, 0.04)
		var sb: BoxMesh = strap.mesh
		sb.size = Vector3(0.035, maxf(0.06, top - bot), 0.06)
		var iron: MeshInstance3D = it["iron"]
		iron.position = Vector3(it["x"], bot - 0.06, 0.04)
	print("SADDLE belly=", belly, " withers=", sy, " girth_center=", mid, " radius=", rad, " strap_bottom=", belly + 0.02)

func seat_point() -> Vector3:
	return _seat.global_position if _seat else global_position + Vector3(0, 1.4, 0)

func prompt() -> String:
	return "انزل من الحصان" if ridden else "اركب الحصان"

func interact(player: Node) -> void:
	if ridden:
		dismount()
	else:
		mount(player)

func mount(player: CharacterBody3D) -> void:
	if ridden or player == null:
		return
	ridden = true
	rider = player
	player.riding = true
	player.global_position = seat_point() + Vector3(0, -0.63, 0)
	player.velocity = Vector3.ZERO
	_yaw = player.yaw
	rotation.y = _yaw
	if player.spring:
		player.spring.add_excluded_object(get_rid())
		# the riding camera sits behind the horse at saddle height, not above its shoulder
		player.spring.spring_length = 5.2
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_message("اركب الحصان — الاستيك بيمشي، والجري بيجري")

func dismount() -> void:
	if not ridden:
		return
	ridden = false
	if rider:
		var side := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, rotation.y)
		rider.global_position = global_position + side * 1.35 + Vector3(0, 0.35, 0)
		rider.velocity = Vector3.ZERO
		rider.riding = false
		rider.model.visible = true
		rider._set_rider_pose(false)
		rider._rider_posed = false
		if rider.spring:
			rider.spring.spring_length = 3.4
	rider = null
	speed = 0.0

func _physics_process(delta: float) -> void:
	var wish := Vector3.ZERO
	var want_run := false
	if ridden and rider:
		var mv: Vector2 = rider.move_input
		want_run = bool(rider.run_held)
		_yaw = lerp_angle(_yaw, rider.yaw, clampf(delta * 4.0, 0.0, 1.0))
		if mv.length() > 0.08:
			wish = Basis(Vector3.UP, rider.yaw) * Vector3(mv.x, 0.0, -mv.y)
	else:
		_yaw = rotation.y

	var target_speed := 0.0
	if wish.length() > 0.05:
		target_speed = GALLOP_SPEED if want_run else WALK_SPEED
	speed = move_toward(speed, target_speed, ACCEL * delta)
	if wish.length() > 0.05:
		var want_yaw := atan2(-wish.x, -wish.z)
		rotation.y = lerp_angle(rotation.y, want_yaw, clampf(delta * TURN, 0.0, 1.0))

	var fwd := -global_transform.basis.z
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	if ridden and rider:
		# the player's origin is at his feet, so his hips sit 0.95 m up: drop the origin
		# by that much to put him on the saddle instead of standing on it
		rider.global_position = seat_point() + Vector3(0, -0.63, 0)
		rider.velocity = Vector3.ZERO
	_drive_anim()

func _drive_anim() -> void:
	if _anim == null:
		return
	var want := "idle"
	var rate := 1.0
	if speed > GALLOP_SPEED * 0.55:
		want = "gallop"
		rate = clampf(speed / GALLOP_SPEED, 0.6, 1.3)
	elif speed > 0.4:
		want = "walk"
		rate = clampf(speed / WALK_SPEED, 0.6, 1.6)
	if want != _anim_name:
		var clip := _clip_idle
		if want == "walk":
			clip = _clip_walk
		elif want == "gallop":
			clip = _clip_gallop
		if clip != "":
			_anim.play(clip, 0.22)
			_anim_name = want
	_anim.speed_scale = rate

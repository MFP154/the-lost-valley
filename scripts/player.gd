extends CharacterBody3D
## Adam - third-person controller. Keyboard/mouse on PC, virtual stick + drag on Android.

signal landed(impact_speed: float)

const WALK_SPEED := 2.1
const RUN_SPEED := 4.6
const ACCEL := 16.0
const DECEL := 20.0
const AIR_CONTROL := 0.35
const TURN_SPEED := 12.0
const GRAVITY := 18.0
const JUMP_SPEED := 4.8
const COYOTE_TIME := 0.1
const JUMP_BUFFER := 0.12
const FOV_WALK := 70.0
const FOV_SPRINT := 78.0
const MOUSE_SENS := 0.0032
const TOUCH_SENS := 0.0055

var yaw := 0.0
var pitch := -0.12
var move_input := Vector2.ZERO      # x = strafe, y = forward (set by HUD on touch)
var look_input := Vector2.ZERO      # accumulated drag delta (set by HUD on touch)
var run_held := false
var input_locked := false
var debug_input := false
var target: Node3D = null

var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var _stride := 0.0

var _bob := 0.0
var _step_acc := 0.0
var _was_on_floor := true
var _cam_dip := 0.0
var _smooth_yaw := 0.0
var _smooth_pitch := -0.12
var _bump_cooldown := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _fall_speed := 0.0
var _squash := 0.0
var _jump_was_down := false
var _lean := 0.0
var _lean_z := 0.0
var _slope_pitch := 0.0
var _slope_roll := 0.0
var _interact_was_down := false
# set by a horse while mounted: the horse moves, the man rides along
# --- the AI round ---
var health := 100.0
var stamina := 100.0
var ammo := 12
var fights := 0
var _atk_cd := 0.0
var _shoot_cd := 0.0
var _atk_was := false
var _shoot_was := false

var riding := false
var _skel: Skeleton3D = null
var _rider_posed := false

@onready var model: Node3D = $Model
var force_model_visible := false
# the real Mixamo character (20k triangles). Set false to get the blocky stand-in back.
const USE_REAL_MODEL := true
const ADAM_HEIGHT := 1.8
# ground speed at which each animation's stride lands without the feet sliding
const WALK_ANIM_SPEED := 1.59
const RUN_ANIM_SPEED := 2.98
var _anim: AnimationPlayer
var _anim_name := ""
@onready var pivot: Node3D = $CameraPivot
@onready var spring: SpringArm3D = $CameraPivot/SpringArm3D
@onready var cam: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var area: Area3D = $InteractArea

func _ready() -> void:
	floor_snap_length = 0.35
	spring.add_excluded_object(get_rid())
	var arm_shape := SphereShape3D.new()
	arm_shape.radius = 0.3
	spring.shape = arm_shape
	spring.margin = 0.25
	add_to_group("player")
	if USE_REAL_MODEL:
		_load_real_model()
	else:
		_build_model()
	pivot.rotation = Vector3(pitch, yaw, 0)

func _load_real_model() -> void:
	var src_path := "res://assets/adam_idle_20k.glb"
	if OS.get_environment("LV_MODEL") != "":
		src_path = OS.get_environment("LV_MODEL")
	if not ResourceLoader.exists(src_path):
		# a source tree without the character art: build the blocky stand-in instead
		push_warning("no character model at %s, using the stand-in body" % src_path)
		_build_model()
		return
	var src: Node3D = load(src_path).instantiate()
	model.add_child(src)
	# Mixamo exports face +Z, the player faces -Z; confirmed on a rendered frame
	src.rotation.y = PI
	var fit := ADAM_HEIGHT / 1.78
	src.scale = Vector3(fit, fit, fit)
	# the glTF materials come in fully metallic, which washes cloth out to flat grey
	var stack: Array = [src]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and n.mesh != null:
			var mi: MeshInstance3D = n
			for si in mi.mesh.get_surface_count():
				var m = mi.mesh.surface_get_material(si)
				if m is StandardMaterial3D:
					var sm: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
					sm.metallic = 0.0
					sm.roughness = clampf(sm.roughness, 0.65, 0.95)
					# earthy outfit: the source texture is white, which reads as hospital scrubs
					# against the green valley. Tinted on the material so it is one line to undo.
					var mn := str(mi.name).to_lower()
					if mn.contains("hoodie"):
						sm.albedo_color = Color(0.52, 0.50, 0.36)
					elif mn.contains("pants"):
						sm.albedo_color = Color(0.46, 0.43, 0.35)
					mi.set_surface_override_material(si, sm)
	_anim = src.get_node_or_null("AnimationPlayer")
	if _anim == null:
		push_warning("adam glb has no AnimationPlayer")
		return
	var lib: AnimationLibrary = _anim.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		_anim.add_animation_library("", lib)
	var idle: Animation = _anim.get_animation("mixamo_com")
	if idle != null:
		var a: Animation = idle.duplicate()
		a.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation("idle", a)
	for pair in [["walk", "res://assets/adam_walk_20k.glb"], ["run", "res://assets/adam_run_20k.glb"]]:
		# a source tree without the character art still runs: no clip, stand-in body
		if not ResourceLoader.exists(pair[1]):
			continue
		var other: Node3D = load(pair[1]).instantiate()
		var oap: AnimationPlayer = other.get_node_or_null("AnimationPlayer")
		if oap != null and oap.get_animation("mixamo_com") != null:
			var b: Animation = oap.get_animation("mixamo_com").duplicate()
			b.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation(pair[0], b)
		other.free()
	if lib.has_animation("idle"):
		_anim_name = "idle"
		_anim.play("idle")

## A punch is posed on the rig by hand. The rig's own clips are idle, walk and run
## only, so the arm is driven from a short curve rather than a downloaded animation.
## A real Mixamo punch clip (assets/punching.glb) overrides that curve when it loads:
## its rotation tracks are retargeted onto this rig by bone name.
var _punch_t := -1.0
var _punch_len := 0.46
## the strike is the Mixamo cross (a longer reach than the old jab clip); punching.glb
## stays in the project as the guard stance
const PUNCH_CLIP := "res://assets/cross.glb"
const KO_CLIP := "res://assets/dying.glb"
var _clip_tracks: Array = []
var _clip_len := 1.0
var _clip_ok := false
var _punch_bones: Array = []
## where in the clip the fist is furthest forward, and how far that is from the body
## the strike is found by watching the fist: the hit fires on the frame the fist stops
## travelling forward, which is the peak of the clip's own reach, and the reach is that
## same measured peak
var _fist_reach := 0.75
var _punch_peak := -99.0
var _punch_hit_done := false
## knocked out: the dying clip plays on Adam before he wakes at the village entrance
var _ko_t := -1.0
var _ko_tracks: Array = []
var _ko_len := 1.0
var _ko_ok := false

func _find_skel() -> void:
	if _skel != null:
		return
	for n in model.find_children("*", "Skeleton3D", true, false):
		_skel = n as Skeleton3D
		return

## Sitting on a horse: the idle clip keeps the arms alive, and the riding bones are
## rotated by hand to a riding pose. Angles are degrees about the bone's own X axis.
var rider_angles := {
	"upleg": -55.0,    # thigh forward and down along the barrel
	"leg": 95.0,       # knee bent around ninety degrees
	"foot": -18.0,     # foot level, just behind the girth
	"arm": Vector3(55, 0, -40),   # upper arm down and forward, as if holding reins
	"forearm": -30.0,
	"spine2": 5.0,     # slight forward lean, torso stays upright
}

func _rider_key(bn: String) -> String:
	if bn.contains("upleg"):
		return "upleg"
	if bn.contains("forearm"):
		return "forearm"
	if bn.contains("leg"):
		return "leg"
	if bn.contains("foot"):
		return "foot"
	if bn.contains("spine2"):
		return "spine2"
	if bn.contains("arm"):
		return "arm"
	return ""

func _set_rider_pose(on: bool) -> void:
	_find_skel()
	if _skel == null:
		return
	if not on:
		_skel.reset_bone_poses()
		if _anim:
			_anim.play("idle", 0.2)
		return
	for i in range(_skel.get_bone_count()):
		var bn := _skel.get_bone_name(i).to_lower()
		var key := _rider_key(bn)
		if key == "":
			continue
		var v = rider_angles.get(key, 0.0)
		var e: Vector3 = v if v is Vector3 else Vector3(float(v), 0.0, 0.0)
		var rest := _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		var q := Quaternion(Vector3.RIGHT, deg_to_rad(e.x)) * Quaternion(Vector3.UP, deg_to_rad(e.y)) * Quaternion(Vector3.BACK, deg_to_rad(e.z))
		_skel.set_bone_pose_rotation(i, rest * q)

func _drive_anim(move_speed: float) -> void:
	var want := "idle"
	var rate := 1.0
	if move_speed > 0.15:
		if move_speed > 2.2:
			want = "run"
			rate = move_speed / RUN_ANIM_SPEED
		else:
			want = "walk"
			rate = move_speed / WALK_ANIM_SPEED
	if want != _anim_name:
		if not _anim.has_animation(want):
			return
		var blend := 0.26 if (want == "idle" or _anim_name == "idle") else 0.18
		_anim_name = want
		_anim.play(want, blend)
	_anim.speed_scale = clampf(rate, 0.35, 2.5)

func _build_model() -> void:
	var skin := _mat(Color(0.68, 0.51, 0.39), 0.75)
	var jacket := _mat(Color(0.24, 0.29, 0.24), 0.85)
	var jacket_dark := _mat(Color(0.18, 0.22, 0.19), 0.9)
	var shirt := _mat(Color(0.55, 0.52, 0.45), 0.9)
	var trousers := _mat(Color(0.22, 0.23, 0.26), 0.9)
	var boots := _mat(Color(0.13, 0.11, 0.10), 0.7)
	var hair := _mat(Color(0.19, 0.15, 0.12), 0.8)
	var canvas := _mat(Color(0.36, 0.30, 0.21), 0.95)

	# hips / pelvis
	var hips := _part(model, "Hips", Vector3(0.36, 0.26, 0.24), Vector3(0, 0.94, 0), trousers)
	# torso: chest + waist, jacket over a shirt
	_part(model, "Waist", Vector3(0.34, 0.24, 0.23), Vector3(0, 1.10, 0), jacket)
	_part(model, "Chest", Vector3(0.40, 0.34, 0.26), Vector3(0, 1.34, 0), jacket)
	_part(model, "Collar", Vector3(0.20, 0.10, 0.20), Vector3(0, 1.53, 0), shirt)
	_part(model, "Zip", Vector3(0.04, 0.60, 0.02), Vector3(0, 1.24, -0.135), jacket_dark)
	_part(model, "Belt", Vector3(0.38, 0.06, 0.27), Vector3(0, 1.00, 0), boots)
	# neck + head
	_part(model, "Neck", Vector3(0.12, 0.10, 0.12), Vector3(0, 1.60, 0), skin)
	var head := SphereMesh.new()
	head.radius = 0.125
	head.height = 0.28
	var head_mi := MeshInstance3D.new()
	head_mi.mesh = head
	head_mi.material_override = skin
	head_mi.position = Vector3(0, 1.72, 0)
	head_mi.name = "Head"
	model.add_child(head_mi)
	_part(model, "Jaw", Vector3(0.16, 0.09, 0.17), Vector3(0, 1.66, -0.01), skin)
	_part(model, "Hair", Vector3(0.20, 0.09, 0.21), Vector3(0, 1.80, 0.005), hair)
	_part(model, "HairBack", Vector3(0.19, 0.12, 0.06), Vector3(0, 1.74, 0.10), hair)
	_part(model, "Fringe", Vector3(0.22, 0.05, 0.06), Vector3(0, 1.80, -0.09), hair)
	for side in [-1.0, 1.0]:
		_part(model, "Ear" + ("L" if side < 0.0 else "R"), Vector3(0.03, 0.07, 0.05), Vector3(side * 0.125, 1.71, 0.0), skin)
	# soft fill so the character silhouette never goes black indoors
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.95, 0.93, 0.88)
	fill.light_energy = 0.55
	fill.omni_range = 3.2
	fill.shadow_enabled = false
	fill.position = Vector3(0, 2.3, 0.9)
	model.add_child(fill)
	# arms and legs hang off pivots at the shoulder and hip, so they can swing
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		_sphere(model, "Shoulder" + tag, 0.095, Vector3(side * 0.185, 1.44, 0), jacket)
		var arm_pivot := Node3D.new()
		arm_pivot.name = "ArmPivot" + tag
		arm_pivot.position = Vector3(side * 0.205, 1.46, 0)
		model.add_child(arm_pivot)
		var upper := _capsule(arm_pivot, 0.062, 0.32, Vector3(0, -0.16, 0), jacket)
		upper.name = "Arm" + tag
		var fore := _capsule(arm_pivot, 0.050, 0.30, Vector3(0, -0.40, 0), jacket_dark)
		fore.name = "Fore" + tag
		_sphere(arm_pivot, "Hand" + tag, 0.058, Vector3(0, -0.575, 0), skin)
		if side < 0.0:
			arm_l = arm_pivot
		else:
			arm_r = arm_pivot
	for side in [-1.0, 1.0]:
		var tag := "0" if side < 0.0 else "1"
		var leg_pivot := Node3D.new()
		leg_pivot.name = "LegPivot" + tag
		leg_pivot.position = Vector3(side * 0.10, 0.94, 0)
		model.add_child(leg_pivot)
		var thigh := _capsule(leg_pivot, 0.085, 0.42, Vector3(0, -0.22, 0), trousers)
		thigh.name = "Leg" + tag
		var knee := Node3D.new()
		knee.name = "Knee" + tag
		knee.position = Vector3(0, -0.44, 0)
		leg_pivot.add_child(knee)
		var shin := _capsule(knee, 0.070, 0.40, Vector3(0, -0.20, 0), trousers)
		shin.name = "Shin" + tag
		_part(knee, "Boot" + tag, Vector3(0.13, 0.12, 0.26), Vector3(0, -0.40, -0.04), boots)
		if side < 0.0:
			leg_l = leg_pivot
			knee_l = knee
		else:
			leg_r = leg_pivot
			knee_r = knee
	# explorer pack
	_part(model, "Pack", Vector3(0.22, 0.26, 0.11), Vector3(0, 1.33, 0.185), canvas)
	_part(model, "PackTop", Vector3(0.18, 0.06, 0.10), Vector3(0, 1.47, 0.18), canvas)
	_part(model, "PackRoll", Vector3(0.20, 0.08, 0.09), Vector3(0, 1.26, 0.215), canvas)
	for side in [-1.0, 1.0]:
		_part(model, "Strap", Vector3(0.05, 0.30, 0.04), Vector3(side * 0.13, 1.36, -0.13), boots)
		_part(model, "StrapBack", Vector3(0.05, 0.26, 0.04), Vector3(side * 0.13, 1.36, 0.12), boots)

func _part(parent: Node3D, name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.name = name
	parent.add_child(mi)
	return mi

func _sphere(parent: Node3D, name: String, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.name = name
	parent.add_child(mi)
	return mi

func _capsule(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not input_locked:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, -1.0, 0.55)
	elif event is InputEventMouseButton and event.pressed and not input_locked:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _attack_tick(delta: float) -> void:
	_atk_cd = maxf(0.0, _atk_cd - delta)
	_shoot_cd = maxf(0.0, _shoot_cd - delta)
	if run_held and move_input.length() > 0.1 and not riding:
		stamina = maxf(0.0, stamina - 11.0 * delta)
	else:
		stamina = minf(100.0, stamina + 9.0 * delta)
	var a := Input.is_key_pressed(KEY_F) or TouchState.attack_pressed
	if a and not _atk_was and not input_locked and not riding and _atk_cd <= 0.0:
		attack()
	_atk_was = a
	var sh := Input.is_key_pressed(KEY_Q) or TouchState.shoot_pressed
	if sh and not _shoot_was and not input_locked and not riding and _shoot_cd <= 0.0:
		shoot()
	_shoot_was = sh

## Bare-handed. The hit is not fired when the key goes down: it fires on the frame the
## fist actually arrives, which is where the clip puts it, and the reach is the distance
## that clip reaches plus the target's own radius.
func attack() -> void:
	_atk_cd = 0.45
	if _punch_t < 0.0 and not riding:
		_start_punch()
	if stamina < 6.0:
		return
	stamina -= 6.0
	fights += 1

## Fire the strike at the clip's own strike frame, once per punch.
func _do_punch_hit() -> void:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	for n in get_tree().get_nodes_in_group("npc"):
		if not n.has_method("hit_by") or not bool(n.get("alive")):
			continue
		var d: Vector3 = n.global_position - global_position
		d.y = 0.0
		if d.length() < 0.01:
			continue
		if fwd.dot(d.normalized()) < 0.45:
			continue
		var radius := _body_radius(n)
		var gap: float = d.length() - _fist_reach - radius
		if OS.has_environment("LV_TEST"):
			print("PUNCHHIT dist=%.3f fist=%.3f radius=%.3f gap=%.3f" % [d.length(), _fist_reach, radius, gap])
		if gap > 0.02:
			continue
		n.hit_by(self)
		break

func _body_radius(n: Node) -> float:
	for c in n.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
			return (c as CollisionShape3D).shape.radius
		if c is CollisionShape3D and (c as CollisionShape3D).shape is CylinderShape3D:
			return (c as CollisionShape3D).shape.radius
	return 0.30

func shoot() -> void:
	_shoot_cd = 0.7
	var h := get_tree().get_first_node_in_group("hud")
	if ammo <= 0:
		if h:
			h.toast("مفيش رصاص")
		return
	ammo -= 1
	fights += 1
	var from := global_position + Vector3(0, 1.35, 0)
	var fwd := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 40.0)
	q.collide_with_areas = true
	q.collision_mask = 1
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and hit.get("collider") != null:
		var c = hit.collider
		if c.has_method("hit_by"):
			c.hit_by(self, true)
	var g = get_tree().get_first_node_in_group("game")
	if g == null:
		g = get_parent()
	if g and g.has_method("on_gunshot"):
		g.on_gunshot(global_position, true)

func _start_punch() -> void:
	_find_skel()
	if _skel == null:
		return
	_punch_bones.clear()
	for i in range(_skel.get_bone_count()):
		var bn := _skel.get_bone_name(i).to_lower()
		var kind := ""
		if bn.contains("rightforearm"):
			kind = "forearm"
		elif bn.contains("rightarm"):
			kind = "arm"
		elif bn.contains("rightshoulder"):
			kind = "shoulder"
		elif bn.contains("spine2"):
			kind = "spine2"
		elif bn.contains("spine1"):
			kind = "spine1"
		elif bn.contains("leftforearm"):
			kind = "lforearm"
		elif bn.contains("leftarm"):
			kind = "larm"
		if kind == "":
			continue
		_punch_bones.append({"i": i, "rest": _skel.get_bone_rest(i).basis.get_rotation_quaternion(), "kind": kind})
	if _punch_bones.is_empty():
		return
	_load_clip()
	_punch_hit_done = false
	_punch_peak = -99.0
	_punch_t = 0.0
	if _anim:
		_anim.pause()

## Load the Mixamo punch clip and retarget its rotation tracks onto this rig by bone
## name. The clip was exported without skin, so only the bones travel, never a mesh.
func _load_clip() -> bool:
	if _clip_ok:
		return true
	if _skel == null or not ResourceLoader.exists(PUNCH_CLIP):
		print("CLIP missing ", PUNCH_CLIP)
		return false
	var src: Node = load(PUNCH_CLIP).instantiate()
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	var a: Animation = null
	if ap != null:
		a = ap.get_animation("mixamo_com")
		if a == null and ap.get_animation_list().size() > 0:
			a = ap.get_animation(ap.get_animation_list()[0])
	if a == null:
		print("CLIP no animation in ", PUNCH_CLIP)
		src.free()
		return false
	_clip_len = a.length
	var byname := {}
	var byshort := {}
	for i in range(_skel.get_bone_count()):
		var bn := _skel.get_bone_name(i).to_lower()
		byname[bn] = i
		var cut := bn.rfind(":")
		if cut >= 0 and not byshort.has(bn.substr(cut + 1)):
			byshort[bn.substr(cut + 1)] = i
	var found := 0
	var total := 0
	for ti in range(a.get_track_count()):
		if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		total += 1
		var np := String(a.track_get_path(ti))
		var seg := np.split("/")
		var bone_name := seg[seg.size() - 1].to_lower()
		var cut2 := bone_name.rfind(":")
		if cut2 >= 0:
			bone_name = bone_name.substr(cut2 + 1)
		var bidx := -1
		if byname.has(bone_name):
			bidx = int(byname[bone_name])
		elif byshort.has(bone_name):
			bidx = int(byshort[bone_name])
		if bidx < 0:
			continue
		var keys: Array = []
		for k in range(a.track_get_key_count(ti)):
			keys.append([a.track_get_key_time(ti, k), a.track_get_key_value(ti, k)])
		if keys.size() > 0:
			_clip_tracks.append({"i": bidx, "keys": keys})
			found += 1
	src.free()
	_clip_ok = found > 0
	if _clip_ok:
		# the Mixamo clip carries a wind-up and a return; play it a bit faster than real
		# time so the strike lands inside the 0.45 s attack cooldown
		_punch_len = maxf(0.30, _clip_len * 0.65)
	print("CLIP punch bones=%d/%d len=%.2f s" % [found, total, _clip_len])
	return _clip_ok


## Sample every retargeted bone at time t and write the rotations onto the skeleton.
func _clip_sample(t: float) -> void:
	for tr in _clip_tracks:
		var keys: Array = tr["keys"]
		var q: Quaternion = keys[0][1]
		var last: int = keys.size() - 1
		if t >= keys[last][0]:
			q = keys[last][1]
		elif t > keys[0][0]:
			for k in range(1, keys.size()):
				if keys[k][0] >= t:
					var t0: float = keys[k - 1][0]
					var t1: float = keys[k][0]
					var u := 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
					q = (keys[k - 1][1] as Quaternion).slerp(keys[k][1], u)
					break
		_skel.set_bone_pose_rotation(int(tr["i"]), q)

func _clip_reset() -> void:
	for tr in _clip_tracks:
		var i := int(tr["i"])
		_skel.set_bone_pose_rotation(i, _skel.get_bone_rest(i).basis.get_rotation_quaternion())

func _punch_tick(delta: float) -> void:
	if _punch_t < 0.0:
		return
	_punch_t += delta
	var p := _punch_t / _punch_len
	if p >= 1.0:
		for b in _punch_bones:
			_skel.set_bone_pose_rotation(int(b["i"]), b["rest"])
		if _clip_ok:
			_clip_reset()
		_punch_t = -1.0
		if _anim:
			_anim.play(_anim_name, 0.12)
		return
	# weight goes into it: the body steps into the strike and is carried by collision,
	# so he cannot walk through a wall to punch
	if p > 0.26 and p < 0.62:
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		move_and_collide(fwd * 1.05 * delta)
	_punch_pose(p)
	if not _punch_hit_done:
		var fwd2 := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var chest2: Vector3 = global_position + Vector3(0, 1.35, 0)
		var af2: float = (hand_point() - chest2).dot(fwd2)
		if af2 > _fist_reach:
			_fist_reach = af2
		if af2 < _punch_peak - 0.004 and _punch_peak > 0.25:
			_punch_hit_done = true
			_do_punch_hit()
		_punch_peak = maxf(_punch_peak, af2)

func _punch_pose(p: float) -> void:
	if _clip_ok:
		_clip_sample(p * _clip_len)
		return
	# measured on the rig: the arm swings forward about its own Z axis, -90 puts the
	# fist a hand's length ahead of the chest at shoulder height (forward 0.645 m, up 0.074 m)
	var swing := 0.0
	var ext := 0.0
	if p < 0.30:
		var u := p / 0.30
		swing = lerpf(0.0, 32.0, u)
		ext = lerpf(0.0, 55.0, u)
	elif p < 0.58:
		var u := (p - 0.30) / 0.28
		swing = lerpf(32.0, -90.0, u)
		ext = lerpf(55.0, -20.0, u)
	else:
		var u := (p - 0.58) / 0.42
		swing = lerpf(-90.0, 0.0, u)
		ext = lerpf(-20.0, 0.0, u)
	_apply_punch(swing, ext)

## Set the punch bones directly, for measuring which way the arm actually travels.
func debug_swing(swing: float, ext: float) -> void:
	if _punch_bones.is_empty():
		_start_punch()
	_apply_punch(swing, ext)

func _apply_punch(swing: float, ext: float) -> void:
	for b in _punch_bones:
		var kind: String = b["kind"]
		var q := Quaternion.IDENTITY
		match kind:
			"arm":
				q = Quaternion(Vector3.BACK, deg_to_rad(swing)) * Quaternion(Vector3.RIGHT, deg_to_rad(-8.0))
			"forearm":
				q = Quaternion(Vector3.BACK, deg_to_rad(ext))
			"shoulder":
				q = Quaternion(Vector3.BACK, deg_to_rad(swing * 0.18))
			"spine2":
				q = Quaternion(Vector3.UP, deg_to_rad(-swing * 0.16))
			"spine1":
				# the torso goes into the punch, so it is a strike and not a pointing arm
				q = Quaternion(Vector3.RIGHT, deg_to_rad(clampf(-swing, 0.0, 90.0) * 0.10))
			"larm":
				q = Quaternion.IDENTITY
			"lforearm":
				q = Quaternion.IDENTITY
		_skel.set_bone_pose_rotation(int(b["i"]), (b["rest"] as Quaternion) * q)

## World position of the right hand, for measuring a punch instead of eyeballing it.
func hand_point() -> Vector3:
	_find_skel()
	if _skel == null:
		return global_position
	for i in range(_skel.get_bone_count()):
		var bn := _skel.get_bone_name(i).to_lower()
		if bn.contains("righthand"):
			return _skel.global_transform * _skel.get_bone_global_pose(i).origin
	return global_position

func take_hit(dmg: float) -> void:
	health = maxf(0.0, health - dmg)
	fights += 1
	if health <= 0.0:
		# knocked out rather than dead: he goes down, then wakes at the village entrance
		_start_ko()

func _start_ko() -> void:
	if _ko_t >= 0.0:
		return
	_find_skel()
	if _skel != null and _load_ko_clip():
		_ko_t = 0.0
		velocity = Vector3.ZERO
		if _anim:
			_anim.pause()
		return
	_finish_ko()

func _finish_ko() -> void:
	health = 100.0
	global_position = Vector3(-6.0, 4.0, 30.0)
	velocity = Vector3.ZERO
	_ko_t = -1.0
	if _ko_ok and _skel != null:
		for tr in _ko_tracks:
			var i := int(tr["i"])
			_skel.set_bone_pose_rotation(i, _skel.get_bone_rest(i).basis.get_rotation_quaternion())
	if _anim and _anim_name != "":
		_anim.play(_anim_name, 0.2)
	var h := get_tree().get_first_node_in_group("hud")
	if h:
		h.toast("اغمى عليك… صحيت عند مدخل القرية")

func _load_ko_clip() -> bool:
	if _ko_ok:
		return true
	if _skel == null or not ResourceLoader.exists(KO_CLIP):
		print("KOCLIP missing ", KO_CLIP)
		return false
	var src: Node = load(KO_CLIP).instantiate()
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	var a: Animation = null
	if ap != null:
		a = ap.get_animation("mixamo_com")
		if a == null and ap.get_animation_list().size() > 0:
			a = ap.get_animation(ap.get_animation_list()[0])
	if a == null:
		print("KOCLIP no animation in ", KO_CLIP)
		src.free()
		return false
	_ko_len = minf(a.length, 2.6)
	var byname := {}
	for i in range(_skel.get_bone_count()):
		var bn := _skel.get_bone_name(i).to_lower()
		byname[bn] = i
		if bn.begins_with("mixamorig"):
			var us := bn.find("_")
			if us >= 0 and not byname.has(bn.substr(us + 1)):
				byname[bn.substr(us + 1)] = i
	var found := 0
	for ti in range(a.get_track_count()):
		if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var np := String(a.track_get_path(ti))
		var seg := np.split("/")
		var bone_name := seg[seg.size() - 1].to_lower()
		var cut := bone_name.rfind(":")
		if cut >= 0:
			bone_name = bone_name.substr(cut + 1)
		if bone_name.begins_with("mixamorig"):
			var us2 := bone_name.find("_")
			if us2 >= 0:
				bone_name = bone_name.substr(us2 + 1)
		if not byname.has(bone_name):
			continue
		var keys: Array = []
		for k in range(a.track_get_key_count(ti)):
			keys.append([a.track_get_key_time(ti, k), a.track_get_key_value(ti, k)])
		if keys.size() > 0:
			_ko_tracks.append({"i": int(byname[bone_name]), "keys": keys})
			found += 1
	src.free()
	_ko_ok = found > 0
	print("KOCLIP bones=%d len=%.2f s" % [found, _ko_len])
	return _ko_ok

func _ko_sample(t: float) -> void:
	for tr in _ko_tracks:
		var keys: Array = tr["keys"]
		var q: Quaternion = keys[0][1]
		var last: int = keys.size() - 1
		if t >= keys[last][0]:
			q = keys[last][1]
		elif t > keys[0][0]:
			for k in range(1, keys.size()):
				if keys[k][0] >= t:
					var t0: float = keys[k - 1][0]
					var t1: float = keys[k][0]
					var u := 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
					q = (keys[k - 1][1] as Quaternion).slerp(keys[k][1], u)
					break
		_skel.set_bone_pose_rotation(int(tr["i"]), q)

func shove(dir: Vector3) -> void:
	velocity += dir * 4.2

func note_fight() -> void:
	fights += 1

func _physics_process(delta: float) -> void:
	if _ko_t >= 0.0:
		_ko_t += delta
		_ko_sample(minf(_ko_t, _ko_len))
		velocity = Vector3.ZERO
		if _ko_t >= _ko_len:
			_finish_ko()
		return
	_punch_tick(delta)
	_attack_tick(delta)
	var jump_down := Input.is_physical_key_pressed(KEY_SPACE) or TouchState.jump_held
	var jump_pressed := jump_down and not _jump_was_down
	_jump_was_down = jump_down

	if not input_locked:
		var kx := Input.get_axis("ui_left", "ui_right")
		var ky := Input.get_axis("ui_down", "ui_up")
		# W is +1 here and the wish vector below reads move_input.y as "forward", the same
		# convention the touch joystick writes. With the old -ky the keyboard walked Adam
		# away from where the camera looks while the joystick walked him the right way.
		var keys := Vector2(kx, ky)
		if keys.length() > 0.01:
			move_input = keys.limit_length(1.0)
		elif not TouchState.touch_active and not debug_input:
			move_input = Vector2.ZERO
		run_held = Input.is_key_pressed(KEY_SHIFT) or TouchState.run_held
		if stamina <= 1.0:
			run_held = false
		if look_input != Vector2.ZERO:
			yaw -= look_input.x * TOUCH_SENS
			pitch = clampf(pitch - look_input.y * TOUCH_SENS, -1.0, 0.55)
			look_input = Vector2.ZERO

	# camera easing
	_smooth_yaw = lerp_angle(_smooth_yaw, yaw, clampf(delta * 14.0, 0.0, 1.0))
	_smooth_pitch = lerpf(_smooth_pitch, pitch, clampf(delta * 14.0, 0.0, 1.0))
	_cam_dip = lerpf(_cam_dip, 0.0, clampf(delta * 6.0, 0.0, 1.0))
	pivot.rotation = Vector3(_smooth_pitch, _smooth_yaw, 0)
	pivot.position.y = 1.5 - _cam_dip + (0.35 if riding else 0.0)

	if riding:
		# the saddle position is written by the horse every physics frame; the player
		# body and its walk cycle are skipped so the two do not fight for the transform
		velocity = Vector3.ZERO
		if model:
			model.visible = true
		# the animation player writes the pose before this runs, so the legs have to be
		# re-applied every frame or the clip pulls them straight again
		_set_rider_pose(true)
		_rider_posed = true
		return

	var on_floor := is_on_floor()

	# coyote time and jump buffering
	if on_floor:
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(0.0, _coyote - delta)
		_fall_speed = maxf(_fall_speed, -velocity.y)
	_jump_buffer = JUMP_BUFFER if jump_pressed else maxf(0.0, _jump_buffer - delta)

	if _jump_buffer > 0.0 and _coyote > 0.0 and not input_locked:
		velocity.y = JUMP_SPEED
		_jump_buffer = 0.0
		_coyote = 0.0
		_squash = -0.06
	elif not on_floor:
		velocity.y -= GRAVITY * delta
		# variable jump height: letting go early cuts the rise
		if not jump_down and velocity.y > 0.0:
			velocity.y = lerpf(velocity.y, 0.0, clampf(delta * 7.0, 0.0, 1.0))

	var wish := Basis(Vector3.UP, yaw) * Vector3(move_input.x, 0.0, -move_input.y)
	var moving := wish.length() > 0.15
	if moving:
		wish = wish.normalized()
	var speed := RUN_SPEED if run_held else WALK_SPEED
	var goal := wish * speed
	var rate := ACCEL if moving else DECEL
	if not on_floor:
		rate *= AIR_CONTROL
	var t := clampf(rate * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, goal.x, t)
	velocity.z = lerpf(velocity.z, goal.z, t)
	move_and_slide()

	_bump_cooldown = maxf(0.0, _bump_cooldown - delta)
	if _bump_cooldown <= 0.0 and planar_speed_before() > 2.6:
		for ci in get_slide_collision_count():
			var col := get_slide_collision(ci)
			var n := col.get_normal()
			if n.dot(Vector3(velocity.x, 0.0, velocity.z).normalized()) < -0.55:
				_bump_cooldown = 0.45
				_cam_dip = 0.05
				var sfx2 := get_node_or_null("/root/SFX")
				if sfx2:
					sfx2.thud(clampf(planar_speed_before() / RUN_SPEED, 0.2, 1.0))
				break

	# landing reaction, scaled by how hard he hit the ground
	if is_on_floor() and not _was_on_floor:
		var impact := _fall_speed
		if impact > 1.0:
			_squash = clampf(impact / 11.0, 0.06, 0.30)
			_cam_dip = clampf(impact / 14.0, 0.04, 0.16)
			landed.emit(impact)
			var sfx := get_node_or_null("/root/SFX")
			if sfx:
				sfx.footstep()
		_fall_speed = 0.0
	_was_on_floor = is_on_floor()

	var planar := Vector2(velocity.x, velocity.z).length()
	# a step every stride, on whatever he is standing on
	if is_on_floor() and planar > 0.6:
		_step_acc += planar * delta
		var stride := 1.35 if run_held else 0.95
		if _step_acc >= stride:
			_step_acc = 0.0
			var sfx3 := get_node_or_null("/root/SFX")
			if sfx3:
				sfx3.footstep(_ground_surface())
	else:
		_step_acc = 0.0
	var speed_frac := clampf(planar / RUN_SPEED, 0.0, 1.0)
	if planar > 0.35:
		var want := atan2(-velocity.x, -velocity.z)
		model.rotation.y = lerp_angle(model.rotation.y, want, clampf(delta * TURN_SPEED, 0.0, 1.0))
		_bob += delta * (9.0 if run_held else 6.5)
		model.position.y = sin(_bob) * 0.045
		var swing := sin(_bob) * 0.5
		for tag in ["0", "1"]:
			var leg := model.get_node_or_null("Leg" + tag)
			var shin := model.get_node_or_null("Shin" + tag)
			var sgn := 1.0 if tag == "0" else -1.0
			if leg:
				leg.rotation.x = swing * sgn
			if shin:
				shin.position.z = -absf(swing) * 0.06 * sgn
		var arm_sgn := -1.0
		for tag in ["L", "R"]:
			var arm := model.get_node_or_null("Arm" + tag)
			var fore := model.get_node_or_null("Fore" + tag)
			if arm:
				arm.rotation.x = swing * 0.6 * arm_sgn
			if fore:
				fore.rotation.x = -absf(swing) * 0.5
			arm_sgn = -arm_sgn
	else:
		model.position.y = lerpf(model.position.y, 0.0, clampf(delta * 6.0, 0.0, 1.0))

	# body leans into speed, and into the turn
	_lean = lerpf(_lean, clampf(speed_frac * 0.10, 0.0, 0.10), clampf(delta * 5.0, 0.0, 1.0))
	_lean_z = lerpf(_lean_z, -move_input.x * 0.07, clampf(delta * 6.0, 0.0, 1.0))
	# stand on the slope instead of standing straight through it: the body's up axis
	# follows the ground normal, clamped so a steep bank does not lay him over
	var want_pitch := 0.0
	var want_roll := 0.0
	if is_on_floor():
		var n := get_floor_normal()
		var cy := cos(-model.rotation.y)
		var sy := sin(-model.rotation.y)
		var nx := n.x * cy + n.z * sy
		var nz := -n.x * sy + n.z * cy
		var ny := maxf(n.y, 0.15)
		want_pitch = clampf(atan2(nz, ny), -0.26, 0.26)
		want_roll = clampf(-atan2(nx, ny), -0.26, 0.26)
	_slope_pitch = lerpf(_slope_pitch, want_pitch, clampf(delta * 6.0, 0.0, 1.0))
	_slope_roll = lerpf(_slope_roll, want_roll, clampf(delta * 6.0, 0.0, 1.0))
	model.rotation.x = _lean + _slope_pitch
	model.rotation.z = _lean_z + _slope_roll

	# in a tight room the spring arm collapses onto the character and the camera
	# ends up inside his back; hide him when the arm gets that short
	var arm_len := spring.get_hit_length()
	# a screenshot camera can frame the player from anywhere, but the spring arm
	# behind his own camera can still be collapsed against a wall or a hillside and
	# would hide him from a camera that is not using it
	# only hide him when the arm has collapsed into his own back: hiding him at
	# 1.35 m made Adam vanish every time he stood near a wall in normal play
	model.visible = force_model_visible or arm_len > 0.7
	# when the arm is short the camera drops into a near first-person view: raise it
	# a little so the view is not stuck at chest height
	cam.v_offset = clampf((1.35 - arm_len) * 0.75, 0.0, 0.55)

	# walk cycle: arms and legs swing with the speed of travel and settle when he stops
	var move_speed := Vector2(velocity.x, velocity.z).length()
	if _anim != null:
		_drive_anim(move_speed)
	elif on_floor and move_speed > 0.15:
		_stride += delta * (2.4 + move_speed * 1.7)
		var amp := clampf(move_speed / RUN_SPEED, 0.0, 1.0) * 0.62
		var swing := sin(_stride) * amp
		if arm_l:
			arm_l.rotation.x = lerpf(arm_l.rotation.x, -swing, clampf(delta * 14.0, 0.0, 1.0))
		if arm_r:
			arm_r.rotation.x = lerpf(arm_r.rotation.x, swing, clampf(delta * 14.0, 0.0, 1.0))
		if leg_l:
			leg_l.rotation.x = lerpf(leg_l.rotation.x, swing * 1.1, clampf(delta * 14.0, 0.0, 1.0))
		if leg_r:
			leg_r.rotation.x = lerpf(leg_r.rotation.x, -swing * 1.1, clampf(delta * 14.0, 0.0, 1.0))
		# knees only bend backwards, and only on the leg that is behind
		if knee_l:
			knee_l.rotation.x = lerpf(knee_l.rotation.x, maxf(0.0, -swing) * 1.4, clampf(delta * 14.0, 0.0, 1.0))
		if knee_r:
			knee_r.rotation.x = lerpf(knee_r.rotation.x, maxf(0.0, swing) * 1.4, clampf(delta * 14.0, 0.0, 1.0))
		model.position.y = lerpf(model.position.y, absf(sin(_stride)) * 0.035, clampf(delta * 12.0, 0.0, 1.0))
	else:
		for node in [arm_l, arm_r, leg_l, leg_r, knee_l, knee_r]:
			if node:
				node.rotation.x = lerpf(node.rotation.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		model.position.y = lerpf(model.position.y, 0.0, clampf(delta * 10.0, 0.0, 1.0))

	# landing squash, eased back out
	_squash = lerpf(_squash, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	model.scale = Vector3(1.0 + _squash * 0.5, 1.0 - _squash, 1.0 + _squash * 0.5)

	# sprint widens the lens, eased
	var target_fov := FOV_SPRINT if (run_held and planar > WALK_SPEED + 0.3) else FOV_WALK
	cam.fov = lerpf(cam.fov, target_fov, clampf(delta * 4.0, 0.0, 1.0))

	_update_target()

## What the boots are on: the roads are one StaticBody called "Roads", everything else is ground.
func _ground_surface() -> String:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.5, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -2.5, 0.0))
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return "grass"
	var col: Object = hit.get("collider")
	if col and str(col.name).begins_with("Road"):
		return "dirt"
	return "grass"

func planar_speed_before() -> float:
	return Vector2(velocity.x, velocity.z).length()

func _update_target() -> void:
	var best: Node3D = null
	var best_d := 1e9
	for body in area.get_overlapping_bodies():
		if body.is_in_group("interactable"):
			var d := global_position.distance_to(body.global_position)
			if d < best_d:
				best_d = d
				best = body
	for a in area.get_overlapping_areas():
		if a.is_in_group("interactable"):
			var d := global_position.distance_to(a.global_position)
			if d < best_d:
				best_d = d
				best = a
	target = best
	var down := Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_ENTER) or TouchState.interact_pressed
	if down and not _interact_was_down and target and not input_locked:
		if target.has_method("interact"):
			target.interact(self)
	_interact_was_down = down

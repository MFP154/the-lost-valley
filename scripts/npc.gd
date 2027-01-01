extends Area3D
## A villager. Placeholder body, real dialogue, and a small ambient action
## (sweeping / carrying a crate) so the village is not full of statues.

var display_name := "إلياس"
# --- the AI round ---
# who this person is when something goes wrong: what a first hit makes them do
var personality := ""          # "" = picked from the name; else "brave" | "nervous" | "greedy" | "loyal"
var armed := false             # carries a weapon: fights back with it
var role := ""                 # "police": a bump goes straight to drawing and firing
var health := 2
var alive := true
var ai_state := "idle"         # idle | flee | surrender | fight | help | guarded | dead
var ai_timer := 0.0
var _bumps := 0
var _shove_cd := 0.0
var _shot_cd := 0.0
var _reaction_done := false
var _flee_from := Vector3.ZERO
# the economy round: what this person is actually carrying. The purse is rolled once
# when the NPC is built and stays with them, so a kill drops what they really hold
# instead of a fresh random number every time.
var social_class := "working"   # "poor" | "working" | "rich"
var purse := 0
var coat_color := Color(0.34, 0.30, 0.26)
var ambient := ""            # "" | "sweep" | "carry"
var lines: Array = []
var _index := 0

var hat := true
var use_real_model := false
# which Mixamo character this NPC wears: "pete" (the elder) or "swat" (the unit)
var model_set := "pete"
# other file stems to try when assets/<model_set>_idle.glb is not there: the art arrives
# under the Mixamo character name (brian, martha, lewis, peasantman, leonard) while the code
# calls the role by its own name
var model_aliases: Array = []
# an extra clip played instead of the idle one, from assets/<stem>_<model_anim>.glb:
# "carry" gives Daniel the box he stands with
var model_anim := ""
var _stem := ""
var _walk_nat := 1.57
var _run_nat := 2.93
var _anim: AnimationPlayer
var _carry_on := false
var _crate: Node3D
var _ground_done := false
var _ground_off := 0.0
var _ground_min := 1.0e9

func purse_value() -> int:
	_roll_purse()
	return purse

func _roll_purse() -> void:
	if purse > 0:
		return
	var base := 0
	match social_class:
		"rich":
			base = 45
		"poor":
			base = 3
		_:
			base = 14
	# stable per person: the same villager always carries the same amount
	var h: int = absi(hash(display_name))
	purse = base + (h % (base / 2 + 1))
var _frames := 0
var _skel: Skeleton3D
var _weapon: Node3D
var _flash: MeshInstance3D
var _flash_t := 0.0
var _rounds := 6
var _falling := false
var _fall_t := 0.0
## A real Mixamo dying clip (assets/dying.glb) replaces the rigid 0.7 s tip when it
## loads: its rotation tracks are retargeted onto this character's bones by name.
const DEATH_CLIP := "res://assets/dying.glb"
var _dclip_tracks: Array = []
var _dclip_ok := false
var _dclip_len := 1.0
var _die_t := -1.0
var _tick_n := 0
var _tick_ms := 0
var _fall_y0 := 0.0
var _bone_r := -1
var _bone_l := -1
var rig: Node3D
var head_node: MeshInstance3D
var arm_l: Node3D
var arm_r: Node3D
var _breath := 0.0
var _amb_t := 0.0
var _player: Node3D

func _ready() -> void:
	_roll_purse()
	if personality == "":
		# stable per person: the same villager always answers a hit the same way
		var ph: int = absi(hash(display_name + "p")) % 4
		personality = ["brave", "nervous", "greedy", "loyal"][ph]
	add_to_group("interactable")
	add_to_group("npc")
	collision_layer = 1
	collision_mask = 2
	# a model is used if one exists for this character: drop assets/<set>_idle.glb in and
	# the NPC switches from the blocky stand-in to the real character with no code change
	# aliases too, so the file can carry the Mixamo name instead of the role name. If nothing
	# is in assets/ (a source archive without the character art) fall back to the blocky body
	# instead of instantiating a null
	_stem = _resolve_stem()
	use_real_model = _stem != ""
	if use_real_model:
		_build_real_body()
	else:
		_build_body()
	if use_real_model:
		_find_hands()
	if ambient != "" and not use_real_model:
		_build_props()

# Pete: the same pipeline as Adam (one skeleton, three animations, rate tied to speed)
func _resolve_stem() -> String:
	var cands: Array = [model_set]
	cands.append_array(model_aliases)
	for c in cands:
		if ResourceLoader.exists("res://assets/%s_idle.glb" % str(c)):
			return str(c)
	return ""

func _build_real_body() -> void:
	if model_set == "swat":
		_walk_nat = 1.59
		_run_nat = 3.00
	else:
		_walk_nat = 1.57
		_run_nat = 2.93
	rig = Node3D.new()
	rig.name = "Rig"
	add_child(rig)
	var src: Node3D = load("res://assets/%s_idle.glb" % _stem).instantiate()
	rig.add_child(src)
	src.rotation.y = PI
	_anim = src.get_node_or_null("AnimationPlayer")
	if _anim == null:
		# a body-only export (one skin, no clip) takes its clip from <stem>_anim.glb
		var apath := "res://assets/%s_anim.glb" % _stem
		if ResourceLoader.exists(apath):
			var asrc: Node3D = load(apath).instantiate()
			var aap: AnimationPlayer = asrc.get_node_or_null("AnimationPlayer")
			var clip: Animation = aap.get_animation("mixamo_com") if aap != null else null
			if clip != null:
				_anim = AnimationPlayer.new()
				_anim.name = "AnimationPlayer"
				src.add_child(_anim)
				_anim.root_node = aap.root_node
				var l2: AnimationLibrary = AnimationLibrary.new()
				l2.add_animation("mixamo_com", clip.duplicate())
				_anim.add_animation_library("", l2)
			asrc.free()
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
					mi.set_surface_override_material(si, sm)
	# the swat glb puts the skeleton one level deeper (RootNode/Geo/Skeleton3D) than its
	# animation tracks claim (RootNode/Skeleton3D), so every track silently misses and the
	# soldier stands in a T-pose. Rewrite each track path to the skeleton's real path.
	var skel_path := ""
	var skel_node: Skeleton3D = null
	var scan: Array = [src]
	while scan.size() > 0:
		var sn: Node = scan.pop_back()
		for c in sn.get_children():
			scan.append(c)
		if sn is Skeleton3D:
			skel_path = str(src.get_path_to(sn))
			if skel_node == null:
				skel_node = sn
			if _skel == null:
				_skel = sn
	if _anim == null and skel_node != null:
		# still no clip: borrow another character's idle and match bones by name suffix
		# (each Mixamo export carries its own prefix: mixamorig12_LeftArm vs mixamorig_LeftArm)
		for donor in ["res://assets/daniel_idle.glb", "res://assets/adam_idle.glb", "res://assets/pete_idle.glb"]:
			if not ResourceLoader.exists(donor):
				continue
			var dsrc: Node3D = load(donor).instantiate()
			var dap: AnimationPlayer = dsrc.get_node_or_null("AnimationPlayer")
			var dclip: Animation = dap.get_animation("mixamo_com") if dap != null else null
			if dclip != null:
				var mapped := _map_by_suffix(dclip, skel_node, skel_path)
				if mapped != null:
					_anim = AnimationPlayer.new()
					_anim.name = "AnimationPlayer"
					src.add_child(_anim)
					_anim.root_node = dap.root_node
					var l3: AnimationLibrary = AnimationLibrary.new()
					l3.add_animation("mixamo_com", mapped)
					_anim.add_animation_library("", l3)
			dsrc.free()
			if _anim != null:
				break

	if _anim == null:
		return
	var lib: AnimationLibrary = _anim.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		_anim.add_animation_library("", lib)
	var idle: Animation = _anim.get_animation("mixamo_com")
	if idle != null:
		var a: Animation = idle.duplicate()
		a.loop_mode = Animation.LOOP_LINEAR
		_retarget(a, skel_path)
		lib.add_animation("idle", a)
	for pair in [["walk", "res://assets/%s_walk.glb" % _stem], ["run", "res://assets/%s_run.glb" % _stem]]:
		# a character that only stands still ships an idle file only; the walk and run
		# files are optional, so a missing one must not break the load
		if not ResourceLoader.exists(pair[1]):
			continue
		var other: Node3D = load(pair[1]).instantiate()
		var oap: AnimationPlayer = other.get_node_or_null("AnimationPlayer")
		if oap != null and oap.get_animation("mixamo_com") != null:
			var b: Animation = oap.get_animation("mixamo_com").duplicate()
			b.loop_mode = Animation.LOOP_LINEAR
			_retarget(b, skel_path)
			lib.add_animation(pair[0], b)
		other.free()
	# a character that ships only an idle file still walks: the clip is copied from a
	# donor rig by matching bone names with the per-character prefix stripped
	for pair in [["walk", "pete"], ["run", "pete"]]:
		if lib.has_animation(pair[0]):
			continue
		var dpath := "res://assets/%s_%s.glb" % [str(pair[1]), str(pair[0])]
		if not ResourceLoader.exists(dpath):
			continue
		var dn: Node3D = load(dpath).instantiate()
		var dap: AnimationPlayer = dn.get_node_or_null("AnimationPlayer")
		if dap != null and dap.get_animation("mixamo_com") != null:
			var b: Animation = dap.get_animation("mixamo_com").duplicate()
			b.loop_mode = Animation.LOOP_LINEAR
			_retarget_by_bone(b, skel_path)
			lib.add_animation(pair[0], b)
			if str(pair[0]) == "walk":
				_walk_nat = 1.57
			else:
				_run_nat = 2.93
			print("CLIP %s <- donor %s" % [display_name, dpath.get_file()])
		dn.free()
	# a prop clip (Daniel carrying the box) replaces the plain idle: the rest of the code
	# only ever asks for "idle" when he stands still, so this is all it takes
	if model_anim != "":
		var ap := "res://assets/%s_%s.glb" % [_stem, model_anim]
		if ResourceLoader.exists(ap):
			var prop: Node3D = load(ap).instantiate()
			var pap: AnimationPlayer = prop.get_node_or_null("AnimationPlayer")
			if pap != null and pap.get_animation("mixamo_com") != null:
				var c: Animation = pap.get_animation("mixamo_com").duplicate()
				c.loop_mode = Animation.LOOP_LINEAR
				_retarget(c, skel_path)
				lib.add_animation("idle", c)
				_carry_on = true
			prop.free()
	if lib.has_animation("idle"):
		_anim.play("idle")
	if _carry_on:
		_build_carry_crate()

# copy a clip authored on one Mixamo rig onto another by matching bone names with the
# per-character prefix stripped; a bone the target does not have simply loses its track
func _find_hands() -> void:
	if _skel == null:
		return
	for i in _skel.get_bone_count():
		var bn := str(_skel.get_bone_name(i))
		if bn.ends_with("RightHand"):
			_bone_r = i
		elif bn.ends_with("LeftHand"):
			_bone_l = i
	if armed and _bone_r >= 0:
		_hold_weapon()

## An armed character carries the pistol in his right hand, parented to the bone so it
## moves with the arm instead of floating beside him.
func _hold_weapon() -> void:
	if _weapon != null:
		return
	var ba := BoneAttachment3D.new()
	ba.name = "WeaponHold"
	_skel.add_child(ba)
	ba.bone_name = str(_skel.get_bone_name(_bone_r))
	_weapon = load("res://scripts/weapon.gd").build_pistol()
	ba.add_child(_weapon)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.86, 0.45)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.72, 0.25)
	fm.emission_energy_multiplier = 6.0
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	_flash.mesh = sm
	_flash.material_override = fm
	# on the muzzle of the pistol, not on the hand: the pistol is aimed independently of
	# the palm, so a flash parented to the hand drifts off the barrel
	_flash.position = Vector3(0.255, 0.0, 0.0)
	_flash.visible = false
	_weapon.add_child(_flash)

## the two world-space vectors that decide whether he is aiming or holding a prop up:
## the pistol's own forward axis, and the line from his shoulder through his hand.
## close the hand on the grip: the fingers were splayed open because nothing posed them
func _curl_fingers(on: bool) -> void:
	if _skel == null:
		return
	for i in range(_skel.get_bone_count()):
		var bn := str(_skel.get_bone_name(i)).to_lower()
		if not bn.contains("right"):
			continue
		_finger_n += 1
		var is_finger := bn.contains("index") or bn.contains("middle") or bn.contains("ring") or bn.contains("pinky") or bn.contains("thumb")
		if not is_finger:
			continue
		var rest: Quaternion = _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		var q := Quaternion.IDENTITY
		if on:
			var ang := -38.0 if bn.contains("thumb") else -62.0
			q = Quaternion(Vector3.BACK, deg_to_rad(ang))
		_skel.set_bone_pose_rotation(i, rest * q)

func aim_report() -> String:
	if _weapon == null or _skel == null:
		return "no weapon"
	var arm_i := -1
	for i in range(_skel.get_bone_count()):
		if str(_skel.get_bone_name(i)).to_lower().ends_with("rightarm"):
			arm_i = i
			break
	if arm_i < 0:
		return "no arm bone"
	var sh: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(arm_i).origin
	var hp := hand_point()
	var d := (hp - sh).normalized()
	var px := _weapon.global_transform.basis.x.normalized()
	var pw2: Basis = (_weapon.get_parent() as Node3D).global_transform.basis
	var ldes: Vector3 = (pw2.inverse() * d).normalized()
	print("AIMLOCAL want_local_x=(%.4f,%.4f,%.4f)" % [ldes.x, ldes.y, ldes.z])
	var lx := _weapon.transform.basis.x.normalized()
	return "pistol_x=(%.2f,%.2f,%.2f) arm_dir=(%.2f,%.2f,%.2f) angle=%.1fdeg local_x=(%.2f,%.2f,%.2f) fixes=%d" % [px.x, px.y, px.z, d.x, d.y, d.z, rad_to_deg(px.angle_to(d)), lx.x, lx.y, lx.z, _aim_fixes]

func hand_point() -> Vector3:
	if _skel == null or _bone_r < 0:
		return global_position + Vector3(0, 1.3, 0)
	return _skel.global_transform * _skel.get_bone_global_pose(_bone_r).origin

func _map_by_suffix(clip: Animation, skel: Skeleton3D, skel_path: String) -> Animation:
	var target := {}
	for i in skel.get_bone_count():
		var bn := str(skel.get_bone_name(i))
		var cut := bn.find("_")
		target[bn.substr(cut + 1) if cut >= 0 else bn] = bn
	var out := Animation.new()
	out.length = clip.length
	out.loop_mode = Animation.LOOP_LINEAR
	var used := 0
	for ti in clip.get_track_count():
		var tp := str(clip.track_get_path(ti))
		var colon := tp.find(":")
		if colon < 0:
			continue
		var bone := tp.substr(colon + 1)
		var cut2 := bone.find("_")
		var suf := bone.substr(cut2 + 1) if cut2 >= 0 else bone
		if not target.has(suf):
			continue
		# the donor's hip translation belongs to the donor's leg length: keep the rotations
		# and drop the hips position track, or the borrowed idle bobs the character off the ground
		if suf == "Hips" and clip.track_get_type(ti) == Animation.TYPE_POSITION_3D:
			continue
		var nt := out.add_track(clip.track_get_type(ti))
		out.track_set_path(nt, NodePath(skel_path + ":" + str(target[suf])))
		for k in clip.track_get_key_count(ti):
			out.track_insert_key(nt, clip.track_get_key_time(ti, k), clip.track_get_key_value(ti, k))
		used += 1
	if used < 8:
		return null
	return out

## Copy a clip from another character's rig: bone names differ only by the
## mixamorig<N>_ prefix, so match them with the prefix stripped.
func _retarget_by_bone(a: Animation, skel_path: String) -> void:
	if skel_path == "" or _skel == null:
		return
	var map := {}
	for i in _skel.get_bone_count():
		var bn := str(_skel.get_bone_name(i))
		map[_bone_suffix(bn)] = bn
	for ti in a.get_track_count():
		var s := str(a.track_get_path(ti))
		var colon := s.find(":")
		if colon < 0:
			continue
		var bone := s.substr(colon + 1)
		var key := _bone_suffix(bone)
		if not map.has(key):
			continue
		a.track_set_path(ti, NodePath(skel_path + ":" + str(map[key])))

func _bone_suffix(n: String) -> String:
	if n.begins_with("mixamorig"):
		var i := n.find("_")
		if i > 0:
			return n.substr(i + 1)
	return n

func _retarget(a: Animation, skel_path: String) -> void:
	if skel_path == "":
		return
	for ti in a.get_track_count():
		var tp: NodePath = a.track_get_path(ti)
		var s := str(tp)
		var colon := s.find(":")
		if colon < 0:
			continue
		var fixed := skel_path + s.substr(colon)
		if fixed != s:
			a.track_set_path(ti, NodePath(fixed))

func _build_body() -> void:
	rig = Node3D.new()
	rig.name = "Rig"
	add_child(rig)
	var skin := StandardMaterial3D.new(); skin.albedo_color = Color(0.68, 0.52, 0.40); skin.roughness = 0.9
	var coat := StandardMaterial3D.new(); coat.albedo_color = coat_color; coat.roughness = 0.95
	var dark := StandardMaterial3D.new(); dark.albedo_color = coat_color.darkened(0.35); dark.roughness = 0.9
	var shirt := StandardMaterial3D.new(); shirt.albedo_color = Color(0.60, 0.57, 0.50); shirt.roughness = 0.95
	var trousers := StandardMaterial3D.new(); trousers.albedo_color = Color(0.26, 0.24, 0.21); trousers.roughness = 0.95
	var boots := StandardMaterial3D.new(); boots.albedo_color = Color(0.15, 0.12, 0.10); boots.roughness = 0.7
	var hair := StandardMaterial3D.new(); hair.albedo_color = Color(0.55, 0.52, 0.48); hair.roughness = 0.9

	# a real figure, not a pill: boots, legs, coat, arms, neck, head
	for side in [-1.0, 1.0]:
		var t := "0" if side < 0.0 else "1"
		_part(rig, Vector3(0.13, 0.12, 0.25), Vector3(side * 0.10, 0.06, -0.03), boots, "Boot" + t)
		_capsule(rig, 0.075, 0.40, Vector3(side * 0.10, 0.34, 0), trousers)
		_capsule(rig, 0.088, 0.44, Vector3(side * 0.10, 0.72, 0), trousers)
	_capsule(rig, 0.24, 0.62, Vector3(0, 1.16, 0), coat)     # coat over the torso
	_part(rig, Vector3(0.42, 0.06, 0.30), Vector3(0, 0.94, 0), dark, "Belt")
	_part(rig, Vector3(0.20, 0.12, 0.20), Vector3(0, 1.47, 0), shirt, "Collar")
	# arms hang from shoulder pivots so they can move
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.name = "ArmR" if side > 0.0 else "ArmL"
		arm.position = Vector3(side * 0.20, 1.38, 0)
		rig.add_child(arm)
		_sphere(arm, 0.09, Vector3(0, 0, 0), coat)
		_capsule(arm, 0.055, 0.30, Vector3(side * 0.01, -0.19, 0), coat)
		_capsule(arm, 0.048, 0.26, Vector3(side * 0.015, -0.42, 0), dark)
		_sphere(arm, 0.055, Vector3(side * 0.015, -0.57, 0), skin)
		if side > 0.0:
			arm_r = arm
		else:
			arm_l = arm
	_part(rig, Vector3(0.12, 0.10, 0.12), Vector3(0, 1.55, 0), skin, "Neck")
	head_node = _sphere(rig, 0.125, Vector3(0, 1.67, 0), skin)
	_part(rig, Vector3(0.20, 0.08, 0.20), Vector3(0, 1.75, 0.005), hair, "Hair")
	if hat:
		var brim := CylinderMesh.new()
		brim.top_radius = 0.19
		brim.bottom_radius = 0.19
		brim.height = 0.025
		var brim_mi := MeshInstance3D.new()
		brim_mi.mesh = brim
		brim_mi.material_override = dark
		brim_mi.position = Vector3(0, 1.78, 0)
		rig.add_child(brim_mi)
		var crown := CylinderMesh.new()
		crown.top_radius = 0.105
		crown.bottom_radius = 0.115
		crown.height = 0.14
		var crown_mi := MeshInstance3D.new()
		crown_mi.mesh = crown
		crown_mi.material_override = dark
		crown_mi.position = Vector3(0, 1.85, 0)
		rig.add_child(crown_mi)

## Broom in the right hand, or a crate in the arms.
func _build_props() -> void:
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color(0.45, 0.33, 0.20); wood.roughness = 0.9
	var straw := StandardMaterial3D.new(); straw.albedo_color = Color(0.72, 0.62, 0.36); straw.roughness = 0.95
	var crate_mat := StandardMaterial3D.new(); crate_mat.albedo_color = Color(0.52, 0.40, 0.24); crate_mat.roughness = 0.9
	if ambient == "sweep" and arm_r:
		var hand := Node3D.new()
		hand.position = Vector3(0.015, -0.57, 0)
		arm_r.add_child(hand)
		# the broom leans down and forward from the fist
		var tilt := -0.5
		var dir := Vector3(0, -cos(tilt), -sin(tilt))
		var handle := _cyl(hand, 0.022, 0.80, wood)
		handle.rotation.x = tilt
		handle.position = dir * 0.38
		var head := _part(hand, Vector3(0.18, 0.20, 0.30), Vector3.ZERO, straw, "Bristles")
		head.position = dir * 0.74
		head.rotation.x = tilt
		# a band where the bristles are tied to the handle
		var band := _part(hand, Vector3(0.13, 0.05, 0.13), Vector3.ZERO, wood)
		band.position = dir * 0.60
		band.rotation.x = tilt
	elif ambient == "carry" and rig:
		var crate := _part(rig, Vector3(0.42, 0.30, 0.34), Vector3(-0.02, 1.00, 0.40), crate_mat, "Crate")
		crate.rotation.x = 0.04
		# slats so it reads as a crate, not a box
		var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.36, 0.27, 0.16); dark.roughness = 0.9
		for yy in [-0.09, 0.09]:
			var slat := _part(rig, Vector3(0.44, 0.03, 0.36), Vector3(-0.02, 1.00 + yy, 0.40), dark)
			slat.rotation.x = 0.04

# Daniel's box. The carry clip folds his arms in front of his chest but the glb ships no
# prop, so the crate is built here and rides between the two hand bones every frame. It is
# shown only while the carry clip is the animation playing, so it is never left in the air.
func _build_carry_crate() -> void:
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color(0.52, 0.40, 0.24); wood.roughness = 0.9
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.36, 0.27, 0.16); dark.roughness = 0.9
	_crate = Node3D.new()
	_crate.name = "Crate"
	add_child(_crate)
	_part(_crate, Vector3(0.42, 0.30, 0.34), Vector3.ZERO, wood, "CrateBody")
	for yy in [-0.10, 0.10]:
		_part(_crate, Vector3(0.44, 0.03, 0.36), Vector3(0, yy, 0), dark)
	_crate.visible = false
	var scan: Array = [rig]
	while scan.size() > 0:
		var n: Node = scan.pop_back()
		for c in n.get_children():
			scan.append(c)
		if n is Skeleton3D and _skel == null:
			_skel = n
	if _skel != null:
		for i in _skel.get_bone_count():
			var bn := str(_skel.get_bone_name(i))
			if bn.ends_with("RightHand"):
				_bone_r = i
			elif bn.ends_with("LeftHand"):
				_bone_l = i
	if armed and _skel != null and _bone_r >= 0:
		_hold_weapon()

func _update_crate() -> void:
	var on: bool = _carry_on and _anim != null and _anim.current_animation == "idle"
	_crate.visible = on
	if not on:
		return
	if _skel != null and _bone_r >= 0 and _bone_l >= 0:
		var hr: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(_bone_r).origin
		var hl: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(_bone_l).origin
		var mid: Vector3 = (hr + hl) * 0.5
		var span: Vector3 = hl - hr
		var width: float = maxf(span.length() + 0.06, 0.20)
		var axis: Vector3 = span.normalized() if span.length() > 0.0001 else Vector3.RIGHT
		var z: Vector3 = axis.cross(Vector3.UP)
		if z.length() < 0.001:
			z = Vector3(0, 0, 1)
		z = z.normalized()
		var up: Vector3 = z.cross(axis).normalized()
		var b := Basis(axis, up, z)
		b = Basis(axis * (width / 0.42), up, z)
		_crate.global_transform = Transform3D(b, mid)
	else:
		# no skeleton found: park it in front of the chest rather than in the air
		_crate.global_transform = Transform3D(Basis(), global_position + Vector3(0, 1.0, 0.35))

func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if node_name != "":
		mi.name = node_name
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

func _sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _game() -> Node:
	return get_parent()

func _ground_y(x: float, z: float) -> float:
	var g := _game()
	var w = g.get("world") if g else null
	if w and w.has_method("height_at"):
		return w.height_at(x, z)
	return global_position.y

func _hud() -> Node:
	return get_tree().get_first_node_in_group("hud")

func _say(text: String) -> void:
	var h := _hud()
	if h and h.has_method("toast"):
		h.toast(text)

## The first hit decides what this person does. Five responses, chosen by who they are.
func hit_by(by: Node, lethal := false) -> void:
	if not alive:
		return
	health -= 1
	if lethal or health <= 0:
		die()
		return
	if _reaction_done:
		# already reacting: a second hit on someone fighting just keeps them fighting
		return
	_reaction_done = true
	if role == "police" or armed:
		ai_state = "fight"
		ai_timer = 14.0
		_say("%s: الشرطة! ارفع إيدك!" % display_name)
	elif personality == "greedy":
		ai_state = "surrender"
		ai_timer = 12.0
		_say("%s: خد! خد اللي معايا وسيبني في حالي!" % display_name)
	elif personality == "nervous":
		ai_state = "flee"
		ai_timer = 8.0
		_flee_from = by.global_position if by else global_position
		_say("%s: لا لا لا… أنا مش عايز مشاكل!" % display_name)
	elif personality == "loyal":
		ai_state = "help"
		ai_timer = 8.0
		_say("%s: حد يلحقني! فيه واحد هنا بيتخانق!" % display_name)
		var g := _game()
		if g and g.has_method("call_for_help"):
			g.call_for_help(global_position, 14.0)
	else:
		ai_state = "fight"
		ai_timer = 14.0
		_say("%s: إنت جاي عليّا؟ يبقى خد!" % display_name)
	if by and by.has_method("note_fight"):
		by.note_fight()

## Walking into someone is the lightest tier of the same machine.
func bump_by(by: Node) -> void:
	if not alive or _shove_cd > 0.0:
		return
	_shove_cd = 1.2
	if role == "police":
		ai_state = "fight"
		ai_timer = 16.0
		_say("%s: قف مكانك! إيدك فوق!" % display_name)
		return
	_bumps += 1
	if _bumps == 1:
		_say("%s: شوف قدامك يا ابن الناس." % display_name)
	elif _bumps == 2:
		_say("%s: إنت بترمي نفسك عليّا؟" % display_name)
		if by and by.has_method("shove"):
			by.shove((by.global_position - global_position).normalized())
	else:
		hit_by(by)

func _load_death_clip() -> bool:
	if _dclip_ok:
		return true
	if _skel == null or not ResourceLoader.exists(DEATH_CLIP):
		print("DEATHCLIP missing ", DEATH_CLIP)
		return false
	var src: Node = load(DEATH_CLIP).instantiate()
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	var a: Animation = null
	if ap != null:
		a = ap.get_animation("mixamo_com")
		if a == null and ap.get_animation_list().size() > 0:
			a = ap.get_animation(ap.get_animation_list()[0])
	if a == null:
		print("DEATHCLIP no animation in ", DEATH_CLIP)
		src.free()
		return false
	_dclip_len = a.length
	var byname := {}
	for i in range(_skel.get_bone_count()):
		var bn := _skel.get_bone_name(i).to_lower()
		byname[bn] = i
		# a Mixamo clip and a Mixamo body can carry different rig prefixes
		# (mixamorig7_Hips vs mixamorig_Hips), so the short name is a second key
		if bn.begins_with("mixamorig"):
			var us := bn.find("_")
			if us >= 0 and not byname.has(bn.substr(us + 1)):
				byname[bn.substr(us + 1)] = i
	var found := 0
	for ti in range(a.get_track_count()):
		var ttype := a.track_get_type(ti)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var np := String(a.track_get_path(ti))
		var seg := np.split("/")
		var bone_name := seg[seg.size() - 1].to_lower()
		var cut := bone_name.rfind(":")
		if cut >= 0:
			bone_name = bone_name.substr(cut + 1)
		if bone_name.begins_with("mixamorig"):
			var us := bone_name.find("_")
			if us >= 0:
				bone_name = bone_name.substr(us + 1)
		var is_pos := ttype == Animation.TYPE_POSITION_3D
		# the hips position is the fall itself: without it the body rotates on the spot
		# and ends up squatting in the air instead of lying on the ground
		if is_pos and bone_name != "hips":
			continue
		if not byname.has(bone_name):
			continue
		var keys: Array = []
		for k in range(a.track_get_key_count(ti)):
			keys.append([a.track_get_key_time(ti, k), a.track_get_key_value(ti, k)])
		if keys.size() > 0:
			_dclip_tracks.append({"i": int(byname[bone_name]), "keys": keys, "pos": is_pos})
			found += 1
	src.free()
	_dclip_ok = found > 0
	print("DEATHCLIP bones=%d len=%.2f s" % [found, _dclip_len])
	return _dclip_ok

func _dclip_sample(t: float) -> void:
	for tr in _dclip_tracks:
		var keys: Array = tr["keys"]
		var is_pos: bool = tr.get("pos", false)
		var v: Variant = keys[0][1]
		var last: int = keys.size() - 1
		if t >= keys[last][0]:
			v = keys[last][1]
		elif t > keys[0][0]:
			for k in range(1, keys.size()):
				if keys[k][0] >= t:
					var t0: float = keys[k - 1][0]
					var t1: float = keys[k][0]
					var u := 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
					if is_pos:
						v = (keys[k - 1][1] as Vector3).lerp(keys[k][1], u)
					else:
						v = (keys[k - 1][1] as Quaternion).slerp(keys[k][1], u)
					break
		if is_pos:
			_skel.set_bone_pose_position(int(tr["i"]), v)
		else:
			_skel.set_bone_pose_rotation(int(tr["i"]), v)

func die() -> void:
	if not alive:
		return
	alive = false
	ai_state = "dead"
	health = 0
	# the body goes down over most of a second, tipping from the soles, not snapping flat
	if rig:
		if _load_death_clip():
			_die_t = 0.0
			if _anim:
				_anim.pause()
		else:
			_fall_t = 0.0
			_falling = true
			_fall_y0 = rig.position.y
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	remove_from_group("interactable")
	var g := _game()
	if g and g.has_method("on_npc_killed"):
		g.on_npc_killed(self, global_position, purse_value())

## A round leaves the barrel: a flash at the pistol, a ray that can miss, and it costs
## him one of six rounds, so the threat runs out instead of firing forever.
## An armed man with rounds left raises the pistol instead of standing with it at his hip.
## Angles measured on the rig: arm Z -75 and forearm Z +20 bring the hand up and forward.
var _aiming := false
var _aim_dbg := 0.0
var _aim_fixes := 0
var _finger_n := 0
var _aim_calls := 0
var _last_speed := 0.0
var _aim_bones: Array = []

func _set_aim(on: bool) -> void:
	if on == _aiming:
		return
	_find_hands()
	if _skel == null:
		return
	_aiming = on
	if _aim_bones.is_empty():
		for i in range(_skel.get_bone_count()):
			var bn := str(_skel.get_bone_name(i)).to_lower()
			if bn.ends_with("rightarm"):
				_aim_bones.append({"i": i, "rest": _skel.get_bone_rest(i).basis.get_rotation_quaternion(), "kind": "arm"})
			elif bn.ends_with("rightforearm"):
				_aim_bones.append({"i": i, "rest": _skel.get_bone_rest(i).basis.get_rotation_quaternion(), "kind": "fore"})
	_apply_aim_pose(on)
	print("AIM ", display_name, " on=", on, " bones=", _aim_bones.size())
	if _anim:
		if on:
			_anim.pause()
		else:
			_anim.play("idle", 0.15)

func _apply_aim_pose(on: bool) -> void:
	_aim_calls += 1
	if _skel == null:
		return
	# measured on the swat rig (dev/aim_axes.gd): the rest pose is a T-pose, the arm
	# swings forward on its own Z, and +80 puts the hand 0.61 m in front of the chest at
	# shoulder height. -75 (what I had) swung it 0.48 m BEHIND him, which is why the
	# raised arm never appeared in the frame.
	for b in _aim_bones:
		var q := Quaternion.IDENTITY
		if on:
			if str(b["kind"]) == "arm":
				q = Quaternion(Vector3.BACK, deg_to_rad(-84.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(-6.0))
			else:
				q = Quaternion(Vector3.BACK, deg_to_rad(-12.0))
		_skel.set_bone_pose_rotation(int(b["i"]), (b["rest"] as Quaternion) * q)
	_curl_fingers(on)
	if _weapon != null:
		# solved by measurement, not by eye: with the aim pose on, the arm line in the
		# hand's own frame is (-0.088, 0.984, -0.154), so that is where the pistol's +X
		# (its barrel) has to sit. A fixed local basis holds because the aim pose is the
		# same angles every time; the per-frame world solve could not work here because
		# this NPC's _process does not run every frame (measured: 3 calls in a whole shot).
		if on:
			var xa := Vector3(-0.0884, 0.9841, -0.1543).normalized()
			var yref := Vector3(0.0, 0.0, 1.0)
			var ya: Vector3 = (yref - xa * yref.dot(xa)).normalized()
			var za: Vector3 = xa.cross(ya).normalized()
			_weapon.transform = Transform3D(Basis(xa, ya, za), _weapon.transform.origin)
		else:
			_weapon.transform = Transform3D(Basis.IDENTITY, _weapon.transform.origin)
	# the pistol is a child of the hand, and its barrel is the pistol's own +X (weapon.gd
	# builds the slide along +X), which is the way the fingers point. With the arm
	# extended that is the aim line, so the pistol only needs the hand it is already on.
	# Driving its world basis from here fought the BoneAttachment3D and flung it 0.8 m
	# off the hand, so it is left to follow the bone.

func _fire_at_player(dist: float) -> void:
	_rounds -= 1
	_flash_t = 0.13
	if _flash:
		_flash.visible = true
	var g := _game()
	if g and g.has_method("on_gunshot"):
		g.on_gunshot(global_position, false)
	if _rounds == 0:
		_say("%s: خلص الرصاص!" % display_name)
	if _player == null:
		return
	var from: Vector3 = hand_point() + Vector3(0.0, 0.04, 0.0)
	var to: Vector3 = _player.global_position + Vector3(0.0, 1.10, 0.0)
	var spread := clampf(dist / 9.5, 0.0, 1.0) * 0.30
	var dir := (to - from).normalized()
	dir = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 30.0)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and hit.get("collider") == _player:
		_player.take_hit(10.0)
		if _player.has_method("note_fight"):
			_player.note_fight()
	print("NPCFIRE %s dist=%.2f rounds=%d hit=%s" % [display_name, dist, _rounds, str(hit != null and hit.get("collider") == _player)])

func _combat_tick(delta: float) -> void:
	if _falling and rig:
		_fall_t += delta
		var u := clampf(_fall_t / 0.7, 0.0, 1.0)
		var e := u * u
		rig.rotation_degrees = Vector3(-88.0 * e, rig.rotation_degrees.y, 0.0)
		rig.position.y = lerpf(_fall_y0, _ground_off + 0.18, e)
		if u >= 1.0:
			_falling = false
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0 and _flash:
			_flash.visible = false
	if _shove_cd > 0.0:
		_shove_cd -= delta
	if ai_timer > 0.0:
		ai_timer -= delta
	if ai_state == "fight" or ai_state == "help" or ai_state == "guarded" or ai_state == "flee":
		if ai_timer <= 0.0 and ai_state != "guarded":
			ai_state = "idle"
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	if _player == null or not alive:
		return
	var to_p: Vector3 = _player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if ai_state != "fight" and _aiming:
		_set_aim(false)
	if ai_state == "flee":
		var away := -to_p.normalized()
		if dist < 0.4:
			away = Vector3(1, 0, 0).rotated(Vector3.UP, float(absi(hash(display_name)) % 360))
		var step := away * 3.4 * delta
		var np := global_position + step
		np.y = _ground_y(np.x, np.z)
		global_position = np
		if rig:
			rig.rotation.y = lerp_angle(rig.rotation.y, atan2(away.x, away.z), clampf(delta * 5.0, 0.0, 1.0))
		return
	if ai_state == "fight":
		# a man with rounds left holds his ground and shoots; he only closes in once
		# the magazine is empty, which is also what makes the shot readable on screen
		var holding := armed and role == "police" and _rounds > 0 and dist > 1.9
		_set_aim(holding)
		# re-apply here, in the tick that actually runs: _process is not guaranteed every
		# frame for an NPC, and that is why the aim pose was set twice and never corrected
		if holding:
			_apply_aim_pose(true)
		if dist > 1.35 and not holding:
			var step := to_p.normalized() * 2.6 * delta
			var np := global_position + step
			np.y = _ground_y(np.x, np.z)
			global_position = np
		if holding and rig:
			# the rig's own +Z is its back (the model is turned PI inside), so facing the
			# player is the negated direction: measured on the frame, he shot backwards before
			rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-to_p.x, -to_p.z), clampf(delta * 6.0, 0.0, 1.0))
		_shot_cd -= delta
		if armed and role == "police" and _rounds > 0 and dist > 1.9 and dist < 9.5 and _shot_cd <= 0.0:
			_shot_cd = 1.5
			_fire_at_player(dist)
		elif dist < 1.6 and _shot_cd <= 0.0:
			_shot_cd = 0.9
			if armed:
				_player.take_hit(12.0)
				var g := _game()
				if g and g.has_method("on_gunshot"):
					g.on_gunshot(global_position, false)
				_say("%s: ابعد عني!" % display_name)
			else:
				_player.take_hit(5.0)
				_say("%s: خد! ابعد!" % display_name)

## Word of a killing spreads: everyone who saw it turns guarded.
func witness_kill(_pos: Vector3) -> void:
	if not alive:
		return
	if ai_state == "idle":
		ai_state = "guarded"
		ai_timer = 30.0
		_say("%s: أنا شفتك. ابعد عني." % display_name)

func fear_gunshot(pos: Vector3) -> void:
	if not alive or ai_state == "fight" or ai_state == "dead":
		return
	if global_position.distance_to(pos) < 24.0:
		ai_state = "flee"
		ai_timer = 6.0
		_flee_from = pos
		_say("%s: طلقات! اجري!" % display_name)

func _process(delta: float) -> void:
	if rig == null:
		return
	if OS.has_environment("LV_TICKS"):
		_tick_n += 1
		var now_ms := Time.get_ticks_msec()
		if _tick_ms == 0:
			_tick_ms = now_ms
		elif now_ms - _tick_ms >= 1000:
			var span := float(now_ms - _tick_ms)
			print("TICKS ", display_name, " calls=", _tick_n, " ms=", int(span), " per_s=%.1f" % (_tick_n * 1000.0 / span), " state=", ai_state)
			_tick_n = 0
			_tick_ms = now_ms
	_combat_tick(delta)
	if _die_t >= 0.0:
		var dstep := delta
		if OS.has_environment("LV_DEATHFAST"):
			dstep *= 12.0
		_die_t += dstep
		_dclip_sample(minf(_die_t, _dclip_len))
		if _die_t >= _dclip_len:
			_die_t = -2.0
			if OS.has_environment("LV_TICKS"):
				var hips_y := -1.0
				var head_y := -1.0
				for bi in _skel.get_bone_count():
					var bn2 := str(_skel.get_bone_name(bi)).to_lower()
					if bn2.ends_with("hips"):
						hips_y = (_skel.global_transform * _skel.get_bone_global_pose(bi).origin).y
					elif bn2.ends_with("head"):
						head_y = (_skel.global_transform * _skel.get_bone_global_pose(bi).origin).y
				print("DEATHEND ", display_name, " hips_y=%.3f head_y=%.3f ground=%.3f" % [hips_y, head_y, global_position.y])
	if rig == null:
		return
	_breath += delta
	# slow breathing so they are not statues, but never while the body is going down
	if not _falling and alive:
		rig.position.y = _ground_off + sin(_breath * 1.5) * 0.012
	# one measured ground fix per character: the export's origin is not always at the soles
	# (the south elder floated 0.904 m), so drop the rig by the lowest foot bone once the
	# first posed frame exists, then keep breathing on top of that offset
	if use_real_model and _skel != null and _anim != null:
		_frames += 1
		if _frames > 3:
			# the export's origin is not always at the soles (the south elder floated 0.904 m)
			# and a borrowed idle can lift the hips: hold the lowest foot bone on the ground
			var lowest := 1.0e9
			for bi in _skel.get_bone_count():
				var bn := str(_skel.get_bone_name(bi))
				if bn.ends_with("Toe_End") or bn.ends_with("ToeBase") or bn.ends_with("Foot"):
					lowest = minf(lowest, (_skel.global_transform * _skel.get_bone_global_pose(bi).origin).y)
			if lowest < 1.0e8:
				var want := clampf(global_position.y - lowest, -1.5, 0.5)
				if not _ground_done:
					_ground_off = want
					_ground_done = true
					if OS.get_environment("LV_POSE") == "1":
						print("GROUND ", display_name, " off=", _ground_off, " frames=", _frames)
				else:
					_ground_off = lerpf(_ground_off, want, clampf(delta * 6.0, 0.0, 1.0))
	_ambient_motion(delta)
	if _anim != null:
		_drive_anim(delta)
	# outside the _anim check: the swat body has no AnimationPlayer of its own, and this
	# being nested under it is why the aim pose was applied once and never corrected
	if _aiming:
		_apply_aim_pose(true)
		_aim_dbg -= delta
		if _aim_dbg <= 0.0 and OS.has_environment("LV_AIMDBG"):
			_aim_dbg = 0.6
			var tp: Vector3 = Vector3.ZERO
			if _player:
				tp = _player.global_position - global_position
				tp.y = 0.0
				tp = tp.normalized()
			print("AIMPOSE hand=", hand_point() - global_position, " zface=", "%.2f" % (rig.global_transform.basis.z.normalized().dot(tp) if rig else 0.0), " ", aim_report())
	if _crate != null:
		_update_crate()
	# turn to face Adam when he is close
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	if _player:
		var to_p := _player.global_position - global_position
		to_p.y = 0.0
		if to_p.length() < 6.0 and to_p.length() > 0.1 and ai_state != "fight":
			# the rig is turned PI inside (src.rotation.y = PI), so the model's own front is
			# -Z: aiming the rig's +Z at the player turned every NPC's back to him, and while
			# fighting it fought the combat facing at a different rate, settling ~80 deg off
			var want := atan2(-to_p.x, -to_p.z)
			rig.rotation.y = lerp_angle(rig.rotation.y, want, clampf(delta * 2.6, 0.0, 1.0))
			if head_node:
				head_node.rotation.x = lerpf(head_node.rotation.x, -0.08, clampf(delta * 3.0, 0.0, 1.0))
		elif head_node:
			head_node.rotation.x = lerpf(head_node.rotation.x, 0.0, clampf(delta * 2.0, 0.0, 1.0))

func _ambient_motion(delta: float) -> void:
	_amb_t += delta
	if ambient == "sweep" and arm_r:
		# slow, uneven sweeps: push out, pull back, small pause
		var t := fmod(_amb_t, 2.6)
		var swing: float
		if t < 1.5:
			swing = lerpf(0.30, -0.42, smoothstep(0.0, 1.5, t))
		elif t < 2.0:
			swing = lerpf(-0.42, 0.30, smoothstep(2.0, 1.5, t))
		else:
			swing = 0.30
		arm_r.rotation.x = swing
		if arm_l:
			arm_l.rotation.x = -0.25 + sin(_amb_t * 2.2) * 0.05
		rig.rotation.z = sin(_amb_t * 2.0) * 0.025
	elif ambient == "carry" and arm_l and arm_r:
		# lifting the crate and setting it back down, with a small dip of the body
		var t := fmod(_amb_t, 3.4)
		var lift: float
		if t < 1.2:
			lift = lerpf(0.0, 1.0, smoothstep(0.0, 1.2, t))
		elif t < 1.9:
			lift = 1.0
		elif t < 3.1:
			lift = lerpf(1.0, 0.0, smoothstep(1.9, 3.1, t))
		else:
			lift = 0.0
		var a := -0.95 + lift * 0.28
		arm_l.rotation.x = a
		arm_r.rotation.x = a
		rig.rotation.z = sin(_amb_t * 1.7) * 0.02

func _nod() -> void:
	if head_node == null:
		return
	var tw := create_tween()
	tw.tween_property(head_node, "rotation:x", 0.16, 0.16)
	tw.tween_property(head_node, "rotation:x", -0.04, 0.20)
	tw.tween_property(head_node, "rotation:x", 0.0, 0.18)

func prompt() -> String:
	return "اتكلم مع " + display_name

const ELIAS_TRANSMITTER := """إلياس بياخد الورقة ويقراها مرتين. مرة بسرعة، ومرة وهو ساكت خالص.

«مرسل… يعني حد كان بيبعت من هنا، مش بيستقبل.»

«أنا قلت لك الأضواء بتتحرك، وإنت قلت لي نجوم. طلعت مش نجوم.»

بيلف الورقة وبيحطها على الترابيزة.

«الجهاز ده شغال من سنين. يعني فيه حد لسه بيطلع هناك.»

«روح نام دلوقتي. بكرة الصبح نطلع المحطة مع بعض.»"""

const ELIAS_RADIO := """إلياس حط إيده على الراديو وسابه ساكت شوية.

«ده راديو أبوك. عارفه من الخدوش اللي على جنبه، أنا عملتها.»

«التردد اللي على الحيطة هو نفسه اللي على الزرار. يعني اللي بيبعت، بيسمع.»

«سنين وإحنا بنقول الوادي ساكت. الوادي مكانش ساكت، إحنا اللي سدّينا ودانا.»

«سيبه على المكتب. أول ما يجي رد، هيبان هنا.»"""

const ELIAS_REPLY := """إلياس رفع راسه من الراديو.

«ردّوا. فيه حد لسه هناك. إحنا مش الوحيدين الساكتين.»

«البرج اللي على التل التاني هو اللي هما سامعينه. لازم نرفعله الأريل تاني عشان يسمعونا.»

«روح إنت. أنا قاعد هنا على الراديو.»"""


const UNIT_ARRIVES := """قائد الوحدة بينزل من الطريق وبيقف قدام آدم، وراه واحد تاني ساكت.

«إنت اللي بعت؟ صوتك كان بيقطع، بس وصل.»

«ماشيين من الشرق من يومين. المحطة دي آخر واحدة لسه شغالة على الخط.»

«الوادي ده مش على أي خريطة معانا. عايزين نعرف مين فتح المحطة، وليه.»

«امشي معانا. الطريق للقرية طويل، ومش هسيب حد لوحده في الضلمة.»

قائد الوحدة بيشاور لواحده، والاتنين واقفين مستنيين آدم يتحرك."""

const ELIAS_FOURTH := """إلياس بيبص على الراديو، وبعدين بيبص عليك.

«دليل. يعني عايزين واحد من الوادي يمشي معاهم.»

«مفيش حد هنا هيمشي مع ناس مش عارفها. إلا اللي يروح بنفسه الأول.»

«يعني إنت. خد الراديو معاك، وأنا هجهز الباقي.»

«الطريق الشرقي ورا المحطة. سيب سكة الوادي، دي بتلف يومين.»"""

## Any spoken line: a short hum, then the text. No words, no voice acting promised.
func _speak(hud: Node, title: String, body: String) -> void:
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.murmur()
	hud.show_note(title, body)

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	var game0 := get_tree().get_first_node_in_group("game")
	# after the transmitter is found, Elias gets his own scene instead of a stock line
	if display_name == "إلياس" and game0 and int(game0.get("stage")) == 8:
		_nod()
		if hud:
			_speak(hud, "إلياس", ELIAS_TRANSMITTER)
		if game0.has_method("on_told_elias"):
			game0.on_told_elias()
		return
	if display_name == "إلياس" and game0 and int(game0.get("stage")) == 9:
		_nod()
		if hud:
			_speak(hud, "إلياس", "«أنا قلت لك. الحيطة اللي ورا المكاتب دي مش خرايط. دي أرقام.\n\nاقراها إنت بنفسك، أنا مش عايز أكون اللي بيقول الكلام ده.»")
		return
	if display_name == "إلياس" and game0 and int(game0.get("stage")) == 12:
		_nod()
		if hud:
			_speak(hud, "إلياس", ELIAS_RADIO)
		if game0.has_method("on_radio_handed"):
			game0.on_radio_handed()
		return
	if display_name == "إلياس" and game0 and int(game0.get("stage")) == 14:
		_nod()
		if hud:
			_speak(hud, "إلياس", ELIAS_REPLY)
		if game0.has_method("on_told_elias_reply"):
			game0.on_told_elias_reply()
		return
	if display_name == "قائد الوحدة" and game0 and int(game0.get("stage")) == 20:
		_nod()
		if hud:
			_speak(hud, "قائد الوحدة", UNIT_ARRIVES)
		if game0.has_method("on_met_east_unit"):
			game0.on_met_east_unit()
		return
	if display_name == "قائد الوحدة":
		_nod()
		if hud:
			_speak(hud, "قائد الوحدة", "«امشي معانا. الطريق للقرية طويل.»")
		return
	if display_name == "إلياس" and game0 and int(game0.get("stage")) == 17:
		_nod()
		if hud:
			_speak(hud, "إلياس", ELIAS_FOURTH)
		if game0.has_method("on_told_elias_fourth"):
			game0.on_told_elias_fourth()
		return
	if display_name == "إلياس" and game0 and int(game0.get("stage")) == 27:
		_nod()
		if hud:
			_speak(hud, "إلياس", "«الوحدة هتفضل هنا لحد ما تيجي اللجنة. وأنا مش هسيب المحطة تقفل تاني.»\n\n«الوادي رجع على الخريطة يا آدم. ده اللي أبويا كان عايزه.»")
		if game0.has_method("on_told_elias_sixth"):
			game0.on_told_elias_sixth()
		return
	if display_name == "إلياس" and game0 and int(game0.get("stage")) >= 18:
		_nod()
		if hud:
			_speak(hud, "إلياس", "«الطريق الشرقي ورا المحطة. خد الراديو معاك ومتنساش البطارية.»")
		return
	if display_name == "إلياس" and game0 and int(game0.get("stage")) >= 13:
		_nod()
		if hud:
			_speak(hud, "إلياس", "«مفيش حاجة تانية نعملها النهاردة. اقعد، خلّينا نسمع.»")
		return
	if lines.is_empty():
		return
	var line: String = str(lines[mini(_index, lines.size() - 1)])
	_index = mini(_index + 1, lines.size() - 1)
	_nod()
	if hud:
		_speak(hud, display_name, line)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_talked"):
		game.on_talked(display_name)

# Pete's animations, tied to how fast he is actually moving (measured: walk 1.57 m/s,
# run 2.93 m/s natural). Elias stands still, so this is idle in practice.
var _last_pos := Vector3.ZERO
var _npc_anim := ""

func planar_speed() -> float:
	# the measured speed from the last animation frame; reading the position delta here
	# instead always came back 0.00 because _last_pos has already been advanced
	return _last_speed

func _drive_anim(delta: float) -> void:
	var p := global_position
	var speed := 0.0
	if delta > 0.0001 and _last_pos != Vector3.ZERO:
		speed = Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length() / delta
	_last_pos = p
	_last_speed = speed
	var want := "idle"
	var rate := 1.0
	if speed > 0.15:
		if speed > 2.2:
			want = "run"
			rate = speed / _run_nat
		else:
			want = "walk"
			rate = speed / _walk_nat
	if want != _npc_anim:
		if not _anim.has_animation(want):
			return
		_npc_anim = want
		_anim.play(want)
	_anim.speed_scale = clampf(rate, 0.35, 2.5)

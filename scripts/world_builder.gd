extends Node3D
## Green Valley - region 1 of THE LOST VALLEY, built procedurally so the whole
## map lives in one readable script while the game is still a prototype.

var glass_mat: ShaderMaterial = null

const WORLD_HALF := 85.0
const GRID := 68
const VILLAGE_CENTER := Vector3(-6.0, 0.0, -6.0)
# chapter eight: the source on 47.2 sits north of the station, at the old relay
const NORTH_RELAY := Vector3(-24.0, 0.0, -70.0)
const HOUSE_PADS := [
	{"p": Vector2(-16.0, 4.0), "r": 18.0, "s": Vector2(7.0, 6.0)},
	{"p": Vector2(2.0, -14.0), "r": -22.0, "s": Vector2(6.0, 5.5)},
	{"p": Vector2(-20.0, -16.0), "r": 8.0, "s": Vector2(6.5, 5.5)},
	{"p": Vector2(6.0, 6.0), "r": 200.0, "s": Vector2(8.5, 7.0)},
	{"p": Vector2(-24.0, 20.0), "r": 40.0, "s": Vector2(5.5, 5.0)},
]
var _pad_targets := {}
var _no_pads := false
var _house_rects: Array = []
const RIVER_X := 16.0
const SIGNAL_HILL := Vector2(44.0, -50.0)
const CAMP_PT := Vector2(-40.0, -38.0)
const SEED := 20261227

var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var _mats := {}

func _ready() -> void:
	noise.seed = SEED
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	rng.seed = SEED
	_build_terrain()
	_build_water()
	_build_riverbank()
	_build_roads()
	_build_east_road()
	_build_north_road()
	_build_woodcamp()
	_build_village()
	_build_station()
	_build_signal()
	_build_farms()
	_build_forest()
	_build_bushes()
	_build_grass()
	_build_forest_leg()
	_build_rocks()
	# one draw call per material instead of one per object: 2,900 draw calls a frame is
	# what made the web build render a frame every six seconds. The geometry, the
	# materials and every transform are unchanged, so the picture is the same.
	if OS.get_environment("LV_NOMERGE") == "":
		_merge_statics.call_deferred()
	# the mobile profile only: a MultiMesh is culled by the bounds of the whole thing, so a
	# valley-wide grass mesh draws every blade whenever one blade is on screen
	if OS.has_feature("mobile") or OS.get_environment("LV_MOBILE") != "":
		_chunk_multimeshes.call_deferred()

## Split every big MultiMesh into square cells, each its own node with its own visibility
## range, so whole cells are dropped before they are drawn. The instances themselves never
## move or change; only which node holds them. The range fades rather than cuts.
func _chunk_multimeshes() -> void:
	var made := 0
	for nd in find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := nd as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var mm := mmi.multimesh
		if mm.instance_count < 24:
			continue
		var nm := String(mmi.name).to_lower()
		var rend := 110.0
		var cell := 45.0
		if nm.contains("grass") or nm.contains("undergrowth") or nm.contains("reed") or nm.contains("pebble"):
			# small things go in small cells: a whole 45 m band of grass leaving at once
			# was visible in the walk test, a 22 m patch is not
			rend = 70.0
			cell = 22.5
		elif nm.contains("rock") or nm.contains("bush"):
			rend = 85.0
		var buckets := {}
		for i in mm.instance_count:
			var g := mmi.transform * mm.get_instance_transform(i)
			var key := Vector2i(floori(g.origin.x / cell), floori(g.origin.z / cell))
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append(i)
		if buckets.size() < 2:
			mmi.visibility_range_end = rend
			mmi.visibility_range_end_margin = 10.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			continue
		var parent := mmi.get_parent()
		var has_col := mm.use_colors
		for key in buckets.keys():
			var idx: Array = buckets[key]
			var nmesh := MultiMesh.new()
			nmesh.transform_format = mm.transform_format
			nmesh.use_colors = has_col
			nmesh.mesh = mm.mesh
			nmesh.instance_count = idx.size()
			for j in idx.size():
				var src: int = idx[j]
				nmesh.set_instance_transform(j, mm.get_instance_transform(src))
				if has_col:
					nmesh.set_instance_color(j, mm.get_instance_color(src))
			var n := MultiMeshInstance3D.new()
			n.name = "%s_C%d_%d" % [mmi.name, key.x, key.y]
			n.multimesh = nmesh
			n.material_override = mmi.material_override
			n.cast_shadow = mmi.cast_shadow
			n.visibility_range_end = rend
			n.visibility_range_end_margin = 10.0
			# a cell of trees must not ghost: it is drawn or it is not, and the fog
			# does the softening, because fading a whole cell reads as transparency
			n.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			n.transform = mmi.transform
			parent.add_child(n)
			made += 1
		mmi.queue_free()
	print("CHUNK multimesh cells=", made)

## A flat, untextured StandardMaterial3D whose colour is all that differs can share a mesh:
## the colour goes into vertex colours and everything else becomes a shader uniform. Only
## materials that differ in something other than colour stay in their own bucket.
func _vcol_bucket(mat: Material) -> String:
	if mat == null or not (mat is StandardMaterial3D):
		return ""
	var m := mat as StandardMaterial3D
	if m.albedo_texture != null or m.normal_texture != null or m.emission_texture != null:
		return ""
	if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return ""
	if m.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL:
		return ""
	return "VC|%.3f|%.3f|%s|%.3f|%d" % [m.metallic, m.roughness, m.emission.to_html(), m.emission_energy_multiplier, int(m.cull_mode)]

## Materials that look the same are the same draw: two flat brown StandardMaterial3D with
## the same numbers are one material as far as the picture is concerned, and keying on the
## instance id alone leaves every prop its own draw call.
func _mat_sig(mat: Material) -> String:
	if mat == null:
		return "none"
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		if m.albedo_texture == null and m.normal_texture == null and m.emission_texture == null:
			return "S|%s|%.3f|%.3f|%s|%d|%d" % [m.albedo_color.to_html(), m.metallic, m.roughness, m.emission.to_html(), int(m.transparency), int(m.shading_mode)]
		# textured materials merge when they use the same textures and the same numbers:
		# every brick wall in the village is then one draw instead of one per wall
		return "T|%d|%d|%d|%.3f|%.3f|%s|%s|%d|%d|%d" % [
			m.albedo_texture.get_rid().get_id() if m.albedo_texture != null else 0,
			m.normal_texture.get_rid().get_id() if m.normal_texture != null else 0,
			m.roughness_texture.get_rid().get_id() if m.roughness_texture != null else 0,
			m.metallic, m.roughness, m.albedo_color.to_html(), m.emission.to_html(),
			int(m.transparency), int(m.shading_mode), int(m.uv1_triplanar)]
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		var sig := "SH|" + (sm.shader.resource_path if sm.shader != null else "none")
		for u in sm.shader.get_shader_uniform_list() if sm.shader != null else []:
			var uname := String(u.name)
			var v = sm.get_shader_parameter(uname)
			sig += "|" + uname + "=" + str(v)
		return sig
	return "I|" + str(mat.get_instance_id())

## Merge every static mesh that shares a material into a single mesh with that material.
## Anything that can move or that a script owns is left exactly as it is.
func _merge_statics() -> void:
	var groups := {}
	var nodes := []
	var skipped := {"skel": 0, "script": 0, "invis": 0, "null": 0}
	var script_tally := {}
	for nd in find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi == null or mi.mesh == null:
			skipped["null"] += 1
			continue
		if not mi.visible:
			skipped["invis"] += 1
			continue
		if mi.skeleton != NodePath():
			skipped["skel"] += 1
			continue
		var skip := false
		var nm := String(mi.name).to_lower()
		if nm.contains("lamp") or nm.contains("bulb"):
			skip = true
		# the crate lid swings open, so it stays its own mesh
		if nm == "lid":
			skip = true
		var p2 := mi.get_parent()
		while p2 != null and p2 != self:
			# a StaticBody3D never moves, so its meshes are as static as the world itself;
			# only bodies that can move and scripted nodes are left alone
			# a scripted parent is not automatically dynamic: the signal beacon only blinks
			# its lamp and bulb, and the other eighty-odd meshes it carries never move
			var sc2 = p2.get_script()
			var sn: String = sc2.resource_path.get_file() if sc2 != null else ""
			# these scripts never move the meshes they own: the fire only nudges its lights,
			# the crate only swings its lid, the beacon only blinks its bulb
			var static_script := sn == "fire_flicker.gd" or sn == "camp_crate.gd"
			if sc2 != null and not static_script and not (p2.name == "SignalBeacon"):
				skip = true
				script_tally[sn] = int(script_tally.get(sn, 0)) + 1
				break
			if p2 is RigidBody3D or p2 is CharacterBody3D or p2 is AnimatableBody3D:
				skip = true
				break
			if p2 is Area3D and not static_script:
				skip = true
				break
			p2 = p2.get_parent()
		if skip:
			skipped["script"] += 1
			continue
		var mesh := mi.mesh
		for si in range(mesh.get_surface_count()):
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(si)
			if mat == null:
				mat = mesh.surface_get_material(si)
			var key := _mat_sig(mat)
			var vc := _vcol_bucket(mat)
			var use_vc := vc != ""
			if use_vc:
				key = vc
			# split the merge by a 60 m cell so a chunk can be culled by distance: one mesh
			# for the whole valley can never be skipped, however far away it is
			var gp := mi.global_position
			key += "|c%d_%d" % [int(floor(gp.x / 60.0)), int(floor(gp.z / 60.0))]
			if not groups.has(key):
				groups[key] = {"mat": mat, "st": SurfaceTool.new(), "n": 0, "vc": use_vc}
			var st: SurfaceTool = groups[key]["st"]
			if use_vc:
				var col := (mat as StandardMaterial3D).albedo_color
				var arr := mesh.surface_get_arrays(si)
				var vcount: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				var cols := PackedColorArray()
				cols.resize(vcount)
				for ci in vcount:
					cols[ci] = col
				arr[Mesh.ARRAY_COLOR] = cols
				var tmp := ArrayMesh.new()
				tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				st.append_from(tmp, 0, mi.global_transform)
			else:
				st.append_from(mesh, si, mi.global_transform)
			groups[key]["n"] = int(groups[key]["n"]) + 1
			if not groups[key].has("nodes"):
				groups[key]["nodes"] = []
			if not (mi in groups[key]["nodes"]):
				groups[key]["nodes"].append(mi)
		nodes.append(mi)
	var merged := 0
	var collapsed := 0
	for key in groups:
		var g: Dictionary = groups[key]
		var st2: SurfaceTool = g["st"]
		if int(g["n"]) == 0:
			continue
		var am: ArrayMesh = st2.commit()
		if am == null:
			continue
		var out := MeshInstance3D.new()
		out.name = "Merged%d" % merged
		out.mesh = am
		if bool(g.get("vc", false)):
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/vcol_albedo.gdshader")
			var src := g["mat"] as StandardMaterial3D
			sm.set_shader_parameter("mat_metallic", src.metallic)
			sm.set_shader_parameter("mat_roughness", src.roughness)
			sm.set_shader_parameter("mat_emission", Vector3(src.emission.r, src.emission.g, src.emission.b))
			sm.set_shader_parameter("mat_emission_energy", src.emission_energy_multiplier)
			out.material_override = sm
		else:
			out.material_override = g["mat"]
		add_child(out)
		out.global_transform = Transform3D.IDENTITY
		merged += 1
	for key in groups:
		var g3: Dictionary = groups[key]
		for mi2 in g3["nodes"]:
			(mi2 as MeshInstance3D).visible = false
			collapsed += 1
	print("MERGE materials=", merged, " hidden=", collapsed, " skipped=", skipped)
	var tally_keys := script_tally.keys()
	tally_keys.sort()
	for k in tally_keys:
		print("SKIPTALLY ", k, " = ", script_tally[k])
	_report_draw_sources()

## Where the draw calls and the triangles actually live, so the fix targets the real cost.
func _report_draw_sources() -> void:
	var mi_count := 0
	var mm_count := 0
	var mm_inst := 0
	var tris := {}
	for nd in find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		mi_count += 1
		var t := 0
		for si in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(si)
			if arr.size() == 0:
				tris["EMPTY_ARRAYS"] = int(tris.get("EMPTY_ARRAYS", 0)) + 1
			if arr.size() > 0 and arr[Mesh.ARRAY_INDEX] != null:
				t += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			elif arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
				t += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var nm := String(mi.mesh.resource_path).get_file() if mi.mesh.resource_path != "" else "gen"
		tris[nm] = int(tris.get(nm, 0)) + t
		if t > 20000:
			print("BIGMESH ", mi.name, " tris=", t, " parent=", mi.get_parent().name, " surfaces=", mi.mesh.get_surface_count())
	for nd in find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := nd as MultiMeshInstance3D
		if mmi == null or not mmi.visible or mmi.multimesh == null:
			continue
		mm_count += 1
		mm_inst += mmi.multimesh.instance_count
		var t2 := 0
		var m2 := mmi.multimesh.mesh
		if m2 != null:
			for si in range(m2.get_surface_count()):
				var arr2 := m2.surface_get_arrays(si)
				if arr2.size() > 0 and arr2[Mesh.ARRAY_INDEX] != null:
					t2 += (arr2[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var per := 0
		if m2 != null:
			for si2 in range(m2.get_surface_count()):
				var a3 := m2.surface_get_arrays(si2)
				if a3.size() > 0 and a3[Mesh.ARRAY_INDEX] != null:
					per += (a3[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print("MMDETAIL node=", mmi.name, " instances=", mmi.multimesh.instance_count, " tris_per=", per, " total=", per * mmi.multimesh.instance_count, " visible=", mmi.visible)
		var nm2 := "mm:" + (String(m2.resource_path).get_file() if m2 != null and m2.resource_path != "" else "gen")
		tris[nm2] = int(tris.get(nm2, 0)) + t2 * mmi.multimesh.instance_count
	var total := 0
	for k in tris:
		total += int(tris[k])
	print("TRI_TOTAL ", total)
	var keys := tris.keys()
	keys.sort_custom(func(a, b): return int(tris[a]) > int(tris[b]))
	var top := ""
	for i in mini(8, keys.size()):
		top += "%s=%d " % [keys[i], int(tris[keys[i]])]
	print("DRAWSRC mesh_instances=", mi_count, " multimesh_nodes=", mm_count, " mm_instances=", mm_inst, " top_tris: ", top)

# ---------------------------------------------------------------- terrain
func height_at(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 3.2 + noise.get_noise_2d(x * 3.1, z * 3.1) * 0.7
	var dist := Vector2(x, z).length()
	var edge := clampf((dist - 52.0) / 36.0, 0.0, 1.0)
	h += edge * edge * 30.0
	var river := clampf(1.0 - absf(x - RIVER_X) / 7.5, 0.0, 1.0)
	var bed := -4.2 * river * river
	# a shelf just under the water line, so the bank slopes in instead of ending in a lip
	var shelf := smoothstep(-1.05, -2.10, bed)
	bed = lerpf(bed, -1.48, shelf * 0.72)
	h += bed
	var vd := Vector2(x - VILLAGE_CENTER.x, z - VILLAGE_CENTER.z).length()
	var flat := smoothstep(0.0, 1.0, clampf(1.0 - vd / 30.0, 0.0, 1.0))
	var camp_pt := Vector2(VILLAGE_CENTER.x - 34.0, VILLAGE_CENTER.z - 32.0)
	var cd := Vector2(x - camp_pt.x, z - camp_pt.y).length()
	var camp_flat := smoothstep(0.0, 1.0, clampf(1.0 - cd / 16.0, 0.0, 1.0))
	var blend := maxf(flat * 0.95, camp_flat * 0.9)
	var base := lerpf(h, 0.0, blend)
	if _no_pads:
		return base
	# the hill the research station sits on, straight down the main road
	var hill_c := Vector2(-6.0, -54.0)
	var hd := Vector2(x - hill_c.x, z - hill_c.y).length()
	if hd < 23.0:
		var ht := smoothstep(0.0, 1.0, clampf(1.0 - (hd - 15.0) / 8.0, 0.0, 1.0))
		base = lerpf(base, 9.0, ht)
	# the far hill across the valley: the beacon of mission two stands on top
	var h2d := Vector2(x - SIGNAL_HILL.x, z - SIGNAL_HILL.y).length()
	if h2d < 20.0:
		var ht2 := smoothstep(0.0, 1.0, clampf(1.0 - (h2d - 12.0) / 8.0, 0.0, 1.0))
		base = lerpf(base, 12.0, ht2)
	# every house sits on a level pad, so its floor is not buried by the ground
	for idx in HOUSE_PADS.size():
		var pad: Dictionary = HOUSE_PADS[idx]
		var pc: Vector2 = pad["p"]
		var ps: Vector2 = pad["s"]
		var dx: float = x - pc.x
		var dz: float = z - pc.y
		var a: float = deg_to_rad(float(pad["r"]))
		var lx: float = dx * cos(a) - dz * sin(a)
		var lz: float = dx * sin(a) + dz * cos(a)
		var out: float = maxf(absf(lx) - (ps.x * 0.5 + 1.4), absf(lz) - (ps.y * 0.5 + 1.4))
		if out > 3.0:
			continue
		if not _pad_targets.has(idx):
			_no_pads = true
			_pad_targets[idx] = height_at(pc.x, pc.y)
			_no_pads = false
		var w := smoothstep(0.0, 1.0, clampf(1.0 - maxf(out, 0.0) / 3.0, 0.0, 1.0))
		base = lerpf(base, float(_pad_targets[idx]), w)
	return base

func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := (WORLD_HALF * 2.0) / float(GRID)
	var heights := []
	for iz in GRID + 1:
		var row := []
		for ix in GRID + 1:
			var x := -WORLD_HALF + ix * step
			var z := -WORLD_HALF + iz * step
			row.append(height_at(x, z))
		heights.append(row)
	for iz in GRID:
		for ix in GRID:
			var x0 := -WORLD_HALF + ix * step
			var z0 := -WORLD_HALF + iz * step
			var p00 := Vector3(x0, heights[iz][ix], z0)
			var p10 := Vector3(x0 + step, heights[iz][ix + 1], z0)
			var p01 := Vector3(x0, heights[iz + 1][ix], z0 + step)
			var p11 := Vector3(x0 + step, heights[iz + 1][ix + 1], z0 + step)
			st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p01)
			st.add_vertex(p00); st.add_vertex(p10); st.add_vertex(p11)
	# weld the vertices before generating normals: without it every triangle keeps its
	# own flat normal, and the shader's slope-based dirt/rock mask painted the hillside
	# in hard-edged polygons that read as pasted slabs
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.material_override = _ground_material()
	body.add_child(mi)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)

func _ground_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/ground.gdshader")
	var grass := _texture("ground2", "diff")
	var grass_n := _texture("ground2", "nor_gl")
	var dirt := _texture("dirt", "diff")
	var rock := _texture("rock", "diff")
	if grass:
		m.set_shader_parameter("grass_tex", grass)
	if grass_n:
		m.set_shader_parameter("grass_nor", grass_n)
	if dirt:
		m.set_shader_parameter("dirt_tex", dirt)
	if rock:
		m.set_shader_parameter("rock_tex", rock)
	m.set_shader_parameter("uv_scale", 0.11)
	m.set_shader_parameter("grass_tint", Vector3(0.62, 0.86, 0.40))
	var clay := _texture("dirt", "diff")
	if clay:
		m.set_shader_parameter("clay_tex", clay)
	m.set_shader_parameter("dirt_tint", Vector3(0.55, 0.46, 0.34))
	return m

func _build_water() -> void:
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(26.0, 190.0)
	water.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/water.gdshader")
	m.set_shader_parameter("river_x", RIVER_X)
	m.set_shader_parameter("half_width", 7.5)
	water.material_override = m
	water.position = Vector3(RIVER_X, -1.35, 0.0)
	water.name = "River"
	add_child(water)


# ---------------------------------------------------------------- riverbank
func _build_riverbank() -> void:
	# a gravel strip on each side so the water sits in the land, not on top of it.
	# it used to be a flat untinted material with no texture: the vertex colours were
	# ignored, so the strip rendered as one bright tan sheet, and because it followed the
	# ground it also climbed the hill at the north end and hung there as a pale slab.
	var sand := _pbr("dirt", 0.9, Color(0.74, 0.66, 0.52))
	sand.vertex_color_use_as_albedo = true
	for side in [-1.0, 1.0]:
		var run: Array = []
		var z := -78.0
		var idx := 0
		while z <= 78.0:
			var pt := Vector3(RIVER_X + side * 5.6, 0, z)
			# the bank exists where there is water, not up the hillside
			if _road_ground(pt.x, pt.z) < 1.6:
				run.append(pt)
			else:
				if run.size() >= 3:
					_path_mesh(run, 3.2, sand, "Bank%s%d" % ["West" if side < 0.0 else "East", idx], 0.08)
					idx += 1
				run = []
			z += 4.0
		if run.size() >= 3:
			_path_mesh(run, 3.2, sand, "Bank%s%d" % ["West" if side < 0.0 else "East", idx], 0.08)

	# pebbles and reeds scattered along the wet edge
	var pebble := SphereMesh.new()
	pebble.radius = 0.5
	pebble.height = 0.55
	pebble.radial_segments = 7
	pebble.rings = 4
	var peb_mm := MultiMesh.new()
	peb_mm.transform_format = MultiMesh.TRANSFORM_3D
	peb_mm.mesh = pebble
	var peb_xf: Array[Transform3D] = []
	var tries := 0
	while peb_xf.size() < 220 and tries < 3000:
		tries += 1
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var dx := rng.randf_range(3.6, 7.2)
		var z := rng.randf_range(-74.0, 74.0)
		var x := RIVER_X + side * dx
		var y := height_at(x, z)
		if y < -2.2:
			continue
		if _on_station_ground(x, z):
			continue
		var s := rng.randf_range(0.12, 0.42)
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s * rng.randf_range(0.9, 1.6), s * rng.randf_range(0.35, 0.6), s * rng.randf_range(0.9, 1.6)))
		peb_xf.append(Transform3D(b, Vector3(x, y + 0.04, z)))
	peb_mm.instance_count = peb_xf.size()
	for i in peb_xf.size():
		peb_mm.set_instance_transform(i, peb_xf[i])
	var peb := MultiMeshInstance3D.new()
	peb.name = "BankPebbles"
	peb.multimesh = peb_mm
	peb.material_override = _mat("rock", Color(0.52, 0.50, 0.46), 0.95)
	add_child(peb)

	# reeds: thin blades leaning out of the shallow water
	var reed := CylinderMesh.new()
	reed.top_radius = 0.01
	reed.bottom_radius = 0.035
	reed.height = 0.95
	reed.radial_segments = 4
	var reed_mm := MultiMesh.new()
	reed_mm.transform_format = MultiMesh.TRANSFORM_3D
	reed_mm.mesh = reed
	reed_mm.use_colors = true
	var reed_xf: Array[Transform3D] = []
	# reeds grow in clumps at the water's edge, not one lonely blade every metre
	for clump in 46:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var cx := RIVER_X + side * rng.randf_range(3.4, 5.6)
		var cz := rng.randf_range(-72.0, 72.0)
		var blades := rng.randi_range(5, 9)
		for i in blades:
			var x := cx + rng.randf_range(-0.55, 0.55)
			var z := cz + rng.randf_range(-0.55, 0.55)
			var y := height_at(x, z)
			if y < -2.6:
				continue
			if _inside_building(x, z, -1.0) or _on_station_ground(x, z):
				continue
			var sc := rng.randf_range(0.6, 1.15)
			var lean := Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.16, 0.16))
			var b := Basis(Vector3.UP, rng.randf_range(0, TAU)) * Basis(Vector3.RIGHT, lean.x) * Basis(Vector3.BACK, lean.z) * Basis().scaled(Vector3(1.3, sc, 1.3))
			reed_xf.append(Transform3D(b, Vector3(x, y + 0.45 * sc, z)))
	reed_mm.instance_count = reed_xf.size()
	for i in reed_xf.size():
		reed_mm.set_instance_color(i, Color(1, 1, 1).lerp(Color(0.78, 0.86, 0.62), rng.randf()))
		reed_mm.set_instance_transform(i, reed_xf[i])
	var reeds := MultiMeshInstance3D.new()
	reeds.name = "BankReeds"
	reeds.multimesh = reed_mm
	var reed_mat := _mat("reed", Color(0.36, 0.44, 0.24), 0.95)
	reed_mat.vertex_color_use_as_albedo = true
	reeds.material_override = reed_mat
	add_child(reeds)

# ---------------------------------------------------------------- helpers
const TEX := {
	"ground": ["ground2", 0.14, Color(0.72, 0.92, 0.62)],
	"dirt": ["dirt", 0.14, Color(0.78, 0.70, 0.60)],
	"soil": ["dirt", 0.9, Color(0.85, 0.78, 0.70)],
	"wall_a": ["plaster", 1.1, Color(0.95, 0.93, 0.88)],
	"wall_b": ["plaster", 1.1, Color(0.88, 0.82, 0.70)],
	"wall_c": ["plaster", 1.1, Color(0.82, 0.75, 0.60)],
	"roof": ["roof", 1.8, Color(0.93, 0.92, 0.90)],
	"wood": ["wood", 1.4, Color(0.95, 0.92, 0.88)],
	"fence": ["wood", 2.0, Color(0.90, 0.86, 0.80)],
	"fencewood": ["wood", 2.0, Color(0.58, 0.47, 0.34)],
	"shutter_a": ["wood", 2.0, Color(0.34, 0.40, 0.42)],
	"shutter_b": ["wood", 2.0, Color(0.40, 0.33, 0.25)],
	"doorwood": ["wood", 1.6, Color(0.34, 0.26, 0.20)],
	"crate": ["wood", 1.2, Color(0.60, 0.48, 0.34)],
	"floor": ["wood", 2.0, Color(0.75, 0.72, 0.68)],
	"sign": ["wood", 1.0, Color(0.95, 0.85, 0.70)],
	"stone": ["rock", 1.2, Color(0.95, 0.95, 0.93)],
	"bark": ["bark", 1.6, Color(1, 1, 1)],
	"leaf": ["grass", 1.9, Color(0.34, 0.50, 0.24)],
	"crop": ["grass", 2.4, Color(0.55, 0.72, 0.34)],
	"rock": ["rock", 0.8, Color(1, 1, 1)],
	"hutstone": ["rock", 2.8, Color(0.58, 0.56, 0.52)],
	"hutroof": ["roof", 1.6, Color(0.72, 0.66, 0.58)],
	"roaddirt": ["dirt", 1.15, Color(0.52, 0.47, 0.39)],
	"roof_old": ["roof", 1.8, Color(0.46, 0.42, 0.36)],
}

func _texture(set_name: String, part: String) -> Texture2D:
	var p := "res://assets/tex/%s/%s.jpg" % [set_name, part]
	return load(p) if ResourceLoader.exists(p) else null

func _pbr(set_name: String, uv: float, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _texture(set_name, "diff")
	m.albedo_color = tint
	var nrm := _texture(set_name, "nor_gl")
	if nrm:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.9
	var rgh := _texture(set_name, "rough")
	if rgh:
		m.roughness_texture = rgh
		m.roughness = 1.0
	m.uv1_scale = Vector3(uv, uv, 1)
	m.uv1_triplanar = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _mat(key: String, c: Color, rough := 0.95) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m: StandardMaterial3D
	if TEX.has(key):
		var t: Array = TEX[key]
		m = _pbr(t[0], t[1], t[2])
	else:
		m = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
	_mats[key] = m
	return m

# a dish: rings of a paraboloid, opening towards +y
func _paraboloid(radius: float, depth: float, segs: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid := []
	for ri in rings + 1:
		var r := radius * float(ri) / float(rings)
		var row := []
		for si in segs + 1:
			var a := TAU * float(si) / float(segs)
			row.append(Vector3(cos(a) * r, depth * pow(r / radius, 2.0), sin(a) * r))
		grid.append(row)
	# normals straight from the surface derivative: generate_normals() on loose
	# triangles gave one flat normal per quad, so the bowl shaded like a disc
	for ri in rings:
		for si in segs:
			var a0: Vector3 = grid[ri][si]
			var a1: Vector3 = grid[ri][si + 1]
			var b0: Vector3 = grid[ri + 1][si]
			var b1: Vector3 = grid[ri + 1][si + 1]
			for v in [a0, b0, a1, a1, b0, b1]:
				var rr := Vector2(v.x, v.z).length()
				var slope := 2.0 * depth * rr / (radius * radius)
				var n := Vector3(-slope * v.x / maxf(rr, 0.0001), 1.0, -slope * v.z / maxf(rr, 0.0001)).normalized()
				st.set_normal(n)
				var t := clampf(rr / radius, 0.0, 1.0)
				var shade := 0.92 - 0.55 * pow(t, 1.4)
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(v)
	return st.commit()

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if collide and parent is CollisionObject3D:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = pos
		parent.add_child(cs)
	return mi

func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if collide and parent is CollisionObject3D:
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = radius
		cy.height = height
		cs.shape = cy
		cs.position = pos
		parent.add_child(cs)
	return mi

# ---------------------------------------------------------------- second camp
## A woodcutters' camp on the western shoulder of the station hill. The north leg is
## the longest walk in the game with nothing on it; this gives it a landmark, a light
## at night and a fire you can use. The ground here is the station plateau (y = 9), so
## no terrain shaping is needed.
const WOODCAMP := Vector3(-2.0, 8.84, -70.0)

func _build_woodcamp() -> void:
	var dirt := _mat("roaddirt", Color(0.34, 0.27, 0.19), 1.0)
	var wood := _mat("wood", Color(0.30, 0.22, 0.15))
	var canvas := _mat("plaster", Color(0.42, 0.38, 0.31), 0.98)
	var cloth := _mat("tentcloth", Color(0.54, 0.47, 0.35), 0.96)
	var cloth_dark := _mat("tentcloth_shade", Color(0.44, 0.38, 0.28), 0.97)
	var camp := WOODCAMP
	_camp_clearing(camp, dirt)
	# a level pad: the plateau still runs off by a few centimetres, and a tent or a
	# crate standing on a slope reads as if it is falling over
	_box(self, Vector3(12.0, 0.18, 10.0), camp + Vector3(0, 0.09, 0), dirt, false)
	var pad_y := 0.18
	# the tent: same shell as the forest camp, two roof slabs, a back gable, a floor
	var tent := StaticBody3D.new()
	tent.name = "WoodTent"
	tent.position = camp + Vector3(-2.4, pad_y, -1.6)
	tent.rotation_degrees.y = 47.0
	add_child(tent)
	for sgn in [-1.0, 1.0]:
		var slab := _box(tent, Vector3(2.32, 0.05, 2.55), Vector3(sgn * 0.76, 0.85, -0.05), cloth, true)
		slab.rotation_degrees.z = -sgn * 48.6
	var back := MeshInstance3D.new()
	var bp := PrismMesh.new()
	bp.size = Vector3(3.0, 1.7, 0.10)
	back.mesh = bp
	back.material_override = cloth_dark
	back.position = Vector3(0, 0.85, -1.32)
	tent.add_child(back)
	_box(tent, Vector3(2.8, 0.06, 2.5), Vector3(0, 0.03, -0.05), _mat("tentfloor", Color(0.24, 0.19, 0.14), 0.98), true)
	_box(tent, Vector3(0.10, 0.10, 2.62), Vector3(0, 1.625, -0.05), _mat("tentridge", Color(0.30, 0.25, 0.19), 0.95), false)
	_box(tent, Vector3(0.76, 0.11, 1.7), Vector3(-0.78, 0.10, 0.15), _mat("bedroll", Color(0.32, 0.24, 0.19), 0.96), false)
	# the fire pit: stones, embers, flames, light, positional sound, and the same use script
	var fire := Node3D.new()
	fire.name = "WoodCampFire"
	fire.position = camp + Vector3(0.6, pad_y, 1.2)
	add_child(fire)
	var stone_mat := _mat("rock", Color(0.35, 0.34, 0.33))
	for i in 8:
		var a := TAU * float(i) / 8.0
		var stone := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.18
		sm.height = 0.30
		stone.mesh = sm
		stone.material_override = stone_mat
		stone.position = Vector3(cos(a) * 0.95, 0.10, sin(a) * 0.95)
		stone.scale = Vector3(1.0, 0.7, 1.0)
		fire.add_child(stone)
	var ember := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.30
	cm.bottom_radius = 0.52
	cm.height = 0.24
	ember.mesh = cm
	ember.material_override = _mat("ember", Color(0.95, 0.42, 0.12), 0.5)
	ember.position = Vector3(0, 0.12, 0)
	fire.add_child(ember)
	var flame_mat := _mat("flame", Color(1.0, 0.62, 0.18), 0.4)
	for i in 4:
		var fl := MeshInstance3D.new()
		var fm := CylinderMesh.new()
		fm.top_radius = 0.0
		fm.bottom_radius = 0.16
		fm.height = 0.55 + 0.12 * float(i % 2)
		fl.mesh = fm
		fl.material_override = flame_mat
		var fa := TAU * float(i) / 4.0
		fl.position = Vector3(cos(fa) * 0.16, 0.38, sin(fa) * 0.16)
		fl.rotation.z = sin(fa) * 0.18
		fl.name = "Flame%d" % i
		fire.add_child(fl)
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.55, 0.22)
	light.light_energy = 3.2
	light.omni_range = 5.2
	light.position = Vector3(0, 0.85, 0)
	fire.add_child(light)
	if ResourceLoader.exists("res://audio/fire_loop.wav"):
		var fs := AudioStreamPlayer3D.new()
		fs.name = "FireSound"
		var st: AudioStream = load("res://audio/fire_loop.wav")
		if st is AudioStreamWAV:
			var w := st as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
		fs.stream = st
		fs.bus = "Ambient"
		fs.volume_db = -5.0
		fs.unit_size = 6.0
		fs.max_distance = 26.0
		fs.position = Vector3(0, 0.5, 0)
		fire.add_child(fs)
		fs.play()
	var use := Area3D.new()
	use.name = "FireUse"
	use.set_script(load("res://scripts/camp_fire_use.gd"))
	use.position = Vector3(0, 0.45, 0)
	var ucs := CollisionShape3D.new()
	var ubs := BoxShape3D.new()
	ubs.size = Vector3(2.4, 1.3, 2.4)
	ucs.shape = ubs
	use.add_child(ucs)
	fire.add_child(use)
	# two log seats, a woodpile, a crate and a stump: it has to read as used, not staged
	for i in 2:
		var seat := _box(fire, Vector3(1.7, 0.34, 0.34), Vector3(-2.1 + i * 4.2, 0.17, 2.2 - i * 4.4), wood, true)
		seat.rotation_degrees.y = 18.0 - i * 36.0
	for i in 4:
		_box(fire, Vector3(0.9, 0.16, 0.16), Vector3(2.4, 0.10 + i * 0.16, 1.4), wood, false)
	var crate := _box(fire, Vector3(0.62, 0.5, 0.62), Vector3(-2.6, 0.25, -2.2), canvas, true)
	crate.rotation_degrees.y = 12.0
	var stump := MeshInstance3D.new()
	var stm := CylinderMesh.new()
	stm.top_radius = 0.34
	stm.bottom_radius = 0.40
	stm.height = 0.46
	stump.mesh = stm
	stump.material_override = wood
	stump.position = Vector3(2.8, 0.23, -1.6)
	fire.add_child(stump)
	print("WOODCAMP built at ", camp)

# ---------------------------------------------------------------- roads
func _road_ground(x: float, z: float) -> float:
	# the terrain is a coarse triangulated mesh; sampling the smooth height function
	# put the road under the rendered ground, which is what made grass bite into it.
	var step := (WORLD_HALF * 2.0) / float(GRID)
	var gx := (x + WORLD_HALF) / step
	var gz := (z + WORLD_HALF) / step
	var ix := clampi(int(floor(gx)), 0, GRID - 1)
	var iz := clampi(int(floor(gz)), 0, GRID - 1)
	var u := clampf(gx - float(ix), 0.0, 1.0)
	var v := clampf(gz - float(iz), 0.0, 1.0)
	var x0 := -WORLD_HALF + float(ix) * step
	var z0 := -WORLD_HALF + float(iz) * step
	var h00 := height_at(x0, z0)
	var h10 := height_at(x0 + step, z0)
	var h01 := height_at(x0, z0 + step)
	var h11 := height_at(x0 + step, z0 + step)
	if u <= v:
		return h00 + (h11 - h00) * u + (h01 - h00) * (v - u)
	return h00 + (h10 - h00) * u + (h11 - h10) * v

func _path_mesh(points: Array, width: float, mat: Material, node_name: String, lift := 0.07) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# densify the line: a strip built from four control points cuts through a hill and
	# floats over a dip, which is what read as a pasted polygon
	var line: Array[Vector3] = []
	for i in points.size() - 1:
		var a0: Vector3 = points[i]
		var b0: Vector3 = points[i + 1]
		var seg := a0.distance_to(b0)
		var steps := maxi(2, int(ceil(seg / 0.6)))
		for k in steps:
			line.append(a0.lerp(b0, float(k) / float(steps)))
	line.append(points[points.size() - 1])

	# the track has no edge at all: a solid core, then a wide dirt band that fades out
	# into the grass. Rings are (fraction of width, colour).
	# four rings instead of three: the edge of a textured road shows as a straight cut,
	# so the last two bands fade the texture out over a wider margin
	var rings := [
		[0.30, Color(1.0, 1.0, 1.0, 1.0)],
		[0.52, Color(0.97, 0.95, 0.91, 0.64)],
		[0.76, Color(0.92, 0.94, 0.82, 0.30)],
		[1.00, Color(0.86, 0.92, 0.72, 0.0)],
	]
	var sides: Array = []
	for r in rings.size():
		sides.append([[], []])

	var travelled := 0.0
	var dist_at: Array[float] = []
	for i in line.size():
		var p: Vector3 = line[i]
		if i > 0:
			travelled += p.distance_to(line[i - 1])
		dist_at.append(travelled)
		var dir: Vector3
		if i == 0:
			dir = (line[1] - p).normalized()
		elif i == line.size() - 1:
			dir = (p - line[i - 1]).normalized()
		else:
			dir = (line[i + 1] - line[i - 1]).normalized()
		var side := Vector3(-dir.z, 0.0, dir.x)
		var w := width * (0.94 + 0.06 * sin(travelled * 0.35))
		for r in rings.size():
			var frac: float = rings[r][0]
			var a := p + side * (w * frac)
			var b := p - side * (w * frac)
			sides[r][0].append(Vector3(a.x, _road_ground(a.x, a.z) + lift, a.z))
			sides[r][1].append(Vector3(b.x, _road_ground(b.x, b.z) + lift, b.z))

	var mid_col: Color = rings[0][1]
	var total_len: float = dist_at[dist_at.size() - 1]
	var taper := 2.6
	for i in line.size() - 1:
		# the end caps used to be a hard beige edge sitting on the grass: fade the
		# last couple of metres into it, same as the sides do
		var fa := clampf(minf(dist_at[i], total_len - dist_at[i]) / taper, 0.0, 1.0)
		var fb := clampf(minf(dist_at[i + 1], total_len - dist_at[i + 1]) / taper, 0.0, 1.0)
		for r in rings.size() - 1:
			var ca: Color = rings[r][1]
			var cb: Color = rings[r + 1][1]
			ca.a *= fa
			cb.a *= fb
			var lA: Vector3 = sides[r][0][i]
			var lA2: Vector3 = sides[r][0][i + 1]
			var lB: Vector3 = sides[r + 1][0][i]
			var lB2: Vector3 = sides[r + 1][0][i + 1]
			var rA: Vector3 = sides[r][1][i]
			var rA2: Vector3 = sides[r][1][i + 1]
			var rB: Vector3 = sides[r + 1][1][i]
			var rB2: Vector3 = sides[r + 1][1][i + 1]
			# winding matches the up-facing pattern: outer-left, inner-left, inner-left-next
			_road_tri(st, lB, lA, lA2, cb, ca, ca)
			_road_tri(st, lB, lA2, lB2, cb, ca, cb)
			_road_tri(st, rA, rB, rB2, ca, cb, cb)
			_road_tri(st, rA, rB2, rA2, ca, cb, ca)
		# centre band, solid
		var cL: Vector3 = sides[0][0][i]
		var cL2: Vector3 = sides[0][0][i + 1]
		var cR: Vector3 = sides[0][1][i]
		var cR2: Vector3 = sides[0][1][i + 1]
		var cmA: Color = mid_col
		var cmB: Color = mid_col
		cmA.a *= fa
		cmB.a *= fb
		_road_tri(st, cL, cR, cR2, cmA, cmA, cmB)
		_road_tri(st, cL, cR2, cL2, cmA, cmB, cmB)
		# a skirt under the outermost ring, tucked into the ground
		var skirt := Color(0.86, 0.90, 0.76, 0.0)
		for sd in [0, 1]:
			var outer: int = rings.size() - 1
			var o1: Vector3 = sides[outer][sd][i]
			var o2: Vector3 = sides[outer][sd][i + 1]
			var k1 := Vector3(o1.x, o1.y - 2.2, o1.z)
			var k2 := Vector3(o2.x, o2.y - 2.2, o2.z)
			_road_tri(st, o1, k1, k2, skirt, skirt, skirt)
			_road_tri(st, o1, k2, o2, skirt, skirt, skirt)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

func _road_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca)
	st.set_uv(Vector2(a.x, a.z) * 0.25)
	st.add_vertex(a)
	st.set_color(cb)
	st.set_uv(Vector2(b.x, b.z) * 0.25)
	st.add_vertex(b)
	st.set_color(cc)
	st.set_uv(Vector2(c.x, c.z) * 0.25)
	st.add_vertex(c)

func _build_roads() -> void:
	var road := StaticBody3D.new()
	road.name = "Roads"
	road.collision_layer = 1
	add_child(road)
	var dirt := _mat("roaddirt", Color(0.34, 0.27, 0.19), 1.0)
	dirt.cull_mode = BaseMaterial3D.CULL_DISABLED
	dirt.vertex_color_use_as_albedo = true
	dirt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 4.6 m of flat, untextured tan was the largest single surface in the village and it
	# read as a sandpit. The road now carries the dirt texture, and it is a lane, not a square.
	_path_mesh([Vector3(VILLAGE_CENTER.x, 0, 44.0), Vector3(VILLAGE_CENTER.x, 0, 20.0),
		Vector3(VILLAGE_CENTER.x, 0, 0.0), Vector3(VILLAGE_CENTER.x, 0, -26.0)], 3.4, dirt, "MainRoad")
	_path_mesh([Vector3(VILLAGE_CENTER.x - 4.0, 0, VILLAGE_CENTER.z), Vector3(VILLAGE_CENTER.x + 8.0, 0, VILLAGE_CENTER.z),
		Vector3(VILLAGE_CENTER.x + 18.0, 0, VILLAGE_CENTER.z + 2.0)], 2.8, dirt, "CrossRoad")


# ------------------------------------------------------- northern road
func _build_north_road() -> void:
	var dirt := _mat("roaddirt", Color(0.34, 0.27, 0.19), 1.0)
	dirt.cull_mode = BaseMaterial3D.CULL_DISABLED
	dirt.vertex_color_use_as_albedo = true
	dirt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var stone := _mat("hutstone", Color(0.44, 0.42, 0.38), 0.95)
	var roof_mat := _mat("hutroof", Color(0.42, 0.36, 0.30), 0.9)
	var wood := _mat("wood", Color(0.35, 0.26, 0.17), 0.9)
	var metal := _mat("northmetal", Color(0.42, 0.44, 0.47), 0.55)
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	_path_mesh([Vector3(-6.0, 0, -60.0), Vector3(-11.0, 0, -64.0),
		Vector3(-17.0, 0, -67.0), Vector3(-21.8, 0, -69.0)], 3.4, dirt, "NorthRoadMesh")

	var relay := Node3D.new()
	relay.name = "NorthRelay"
	add_child(relay)
	var gy := _road_ground(NORTH_RELAY.x, NORTH_RELAY.z)
	# the terrain mesh sits 1.3 m above the smooth height function here; lifting the
	# hut to the real surface keeps the floor at the player's feet and the walls tall
	relay.position = Vector3(NORTH_RELAY.x, gy + 1.32, NORTH_RELAY.z)

	# a small stone relay hut with a doorway facing back down the road
	var w := 4.4
	var d := 3.6
	var fy := 1.70
	var h := fy + 2.7
	# the hut stands on a slope: a deep footing keeps its floor on the ground
	_box(relay, Vector3(w, fy + 3.6, d), Vector3(0, (fy - 3.6) * 0.5, 0), stone, true)
	_box(relay, Vector3(w, h - fy, 0.24), Vector3(0, (h + fy) * 0.5, -d * 0.5), stone, true)
	_box(relay, Vector3(0.24, h - fy, d), Vector3(-w * 0.5, (h + fy) * 0.5, 0), stone, true)
	_box(relay, Vector3(0.24, h - fy, d), Vector3(w * 0.5, (h + fy) * 0.5, 0), stone, true)
	# front wall in two pieces, leaving a door gap in the middle
	_box(relay, Vector3(w * 0.5 - 0.55, h - fy, 0.24), Vector3(-(w * 0.25 + 0.28), (h + fy) * 0.5, d * 0.5), stone, true)
	_box(relay, Vector3(w * 0.5 - 0.55, h - fy, 0.24), Vector3(w * 0.25 + 0.28, (h + fy) * 0.5, d * 0.5), stone, true)
	var slope := 0.345
	var panel := Vector3(sqrt(pow(w * 0.5 + 0.35, 2.0) + 0.81), 0.16, d + 0.8)
	var left := _box(relay, panel, Vector3(-w * 0.25, h + 0.45, 0), roof_mat, true)
	left.rotation.z = slope
	var right := _box(relay, panel, Vector3(w * 0.25, h + 0.45, 0), roof_mat, true)
	right.rotation.z = -slope
	_box(relay, Vector3(0.34, 0.20, d + 0.9), Vector3(0, h + 0.92, 0), roof_mat, true)

	# the mast and its dish: the thing the radio signal comes from
	_box(relay, Vector3(0.22, 9.0, 0.22), Vector3(w * 0.5 + 1.3, 4.5, -0.6), metal, true)
	# the dish is the landmark of the chapter, so it is a real bowl: a paraboloid,
	# tipped up towards the north, held by a bracket in front of the mast, with a
	# feed arm out to the focus
	var mast_top := Vector3(w * 0.5 + 1.3, 7.4, -0.6)
	var dish_pivot := Node3D.new()
	dish_pivot.name = "RelayDish"
	dish_pivot.position = mast_top + Vector3(0, 0, -1.15)
	dish_pivot.rotation_degrees = Vector3(-78, 0, 0)
	relay.add_child(dish_pivot)
	var dish := MeshInstance3D.new()
	dish.mesh = _paraboloid(1.5, 0.55, 22, 8)
	var dish_mat := _mat("dishface", Color(0.66, 0.68, 0.71), 0.45)
	dish_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dish_mat.vertex_color_use_as_albedo = true
	dish.material_override = dish_mat
	dish_pivot.add_child(dish)
	# without this the bowl faces away from the sun and reads as a flat dark disc
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.96, 0.88)
	glow.light_energy = 1.1
	glow.omni_range = 5.0
	glow.shadow_enabled = false
	glow.position = Vector3(0, 0.9, 0)
	dish_pivot.add_child(glow)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.44
	tm.outer_radius = 1.56
	tm.rings = 24
	tm.ring_segments = 6
	rim.mesh = tm
	rim.material_override = metal
	rim.position = Vector3(0, 0.55, 0)
	dish_pivot.add_child(rim)
	var arm := CylinderMesh.new()
	arm.top_radius = 0.035
	arm.bottom_radius = 0.035
	arm.height = 1.3
	arm.radial_segments = 6
	var arm_mi := MeshInstance3D.new()
	arm_mi.mesh = arm
	arm_mi.material_override = metal
	arm_mi.position = Vector3(0, 0.65, 0)
	dish_pivot.add_child(arm_mi)
	var hub := _box(dish_pivot, Vector3(0.18, 0.18, 0.18), Vector3(0, 1.32, 0), metal, false)
	hub.name = "Hub"
	for k in 3:
		var a := TAU * float(k) / 3.0
		var strut := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.018
		cm.bottom_radius = 0.018
		cm.radial_segments = 5
		var base := Vector3(cos(a) * 1.47, 0.53, sin(a) * 1.47)
		var tip := Vector3(0, 1.30, 0)
		cm.height = (tip - base).length()
		strut.mesh = cm
		strut.material_override = metal
		strut.position = (base + tip) * 0.5
		var sdir := (tip - base).normalized()
		strut.basis = Basis(Quaternion(Vector3.UP, sdir))
		dish_pivot.add_child(strut)
	_box(relay, Vector3(0.14, 0.14, 1.35), mast_top + Vector3(0, 0, -0.55), metal, false)
	_box(relay, Vector3(0.34, 0.10, 0.10), mast_top + Vector3(0, 0, -0.62), metal, false)

	# the ground under the hut runs from 1.5 m above the node origin at the back-left
	# to 3.4 m below it at the front-right, so the floor is a raised stone platform
	# that sits above the highest ground and carries the whole interior
	var floor_mat := _mat("hutstone", Color(0.44, 0.42, 0.38), 0.95)
	_box(relay, Vector3(w + 0.7, fy + 0.3, d + 0.7), Vector3(0, (fy - 0.2) * 0.5, 0), floor_mat, true)
	# inside: a bench with the old transmitter, wired up to the mast
	_box(relay, Vector3(1.9, 0.10, 0.62), Vector3(0, fy + 0.86, -1.15), wood, true)
	for bx in [-0.8, 0.8]:
		_box(relay, Vector3(0.09, 0.82, 0.09), Vector3(bx, fy + 0.43, -1.15), wood, false)
	var tx_mat := _mat("transmitter", Color(0.30, 0.31, 0.29), 0.75)
	_box(relay, Vector3(0.72, 0.34, 0.36), Vector3(0, fy + 1.08, -1.15), tx_mat, true)
	var dial_mat := _mat("dial", Color(0.78, 0.76, 0.68), 0.5)
	_cylinder(relay, 0.055, 0.03, Vector3(-0.18, fy + 1.10, -0.96), dial_mat, false)
	_cylinder(relay, 0.055, 0.03, Vector3(0.02, fy + 1.10, -0.96), dial_mat, false)
	var tx_led := _box(relay, Vector3(0.10, 0.10, 0.10), Vector3(0.22, fy + 1.10, -0.97), _mat("led", Color(0.95, 0.35, 0.25), 0.4), false)
	tx_led.name = "TxLed"
	# the cable leaves the set, crosses to the east wall, climbs it and goes out
	_box(relay, Vector3(1.9, 0.05, 0.05), Vector3(1.25, fy + 1.10, -1.15), tx_mat, false)
	_box(relay, Vector3(0.05, 1.5, 0.05), Vector3(2.05, fy + 1.85, -1.15), tx_mat, false)
	_box(relay, Vector3(0.05, 0.05, 1.2), Vector3(2.05, fy + 2.55, -0.55), tx_mat, false)
	_box(relay, Vector3(0.05, 0.9, 0.05), Vector3(2.05, fy + 3.0, 0.05), tx_mat, false)
	var txl := OmniLight3D.new()
	txl.light_color = Color(1.0, 0.88, 0.66)
	txl.light_energy = 1.7
	txl.omni_range = 6.0
	txl.shadow_enabled = false
	txl.position = Vector3(0, fy + 2.0, -0.4)
	relay.add_child(txl)
	var tx := Area3D.new()
	tx.name = "RelayTransmitter"
	tx.set_script(load("res://scripts/relay_transmitter.gd"))
	tx.position = Vector3(0, fy + 1.0, -0.9)
	var txs := CollisionShape3D.new()
	var tbs := BoxShape3D.new()
	tbs.size = Vector3(1.6, 1.6, 1.4)
	txs.shape = tbs
	tx.add_child(txs)
	relay.add_child(tx)

	# a bench and a crate outside, so the place reads as lived in
	_box(relay, Vector3(1.5, 0.12, 0.5), Vector3(-w * 0.5 - 1.1, 0.5, 1.0), wood, true)
	_box(relay, Vector3(0.12, 0.5, 0.5), Vector3(-w * 0.5 - 1.8, 0.25, 1.0), wood, false)
	_box(relay, Vector3(0.12, 0.5, 0.5), Vector3(-w * 0.5 - 0.4, 0.25, 1.0), wood, false)
	_box(relay, Vector3(0.8, 0.8, 0.8), Vector3(-w * 0.5 - 1.6, 0.4, -1.4), wood, true)

# ------------------------------------------------------- eastern road
func _build_east_road() -> void:
	var dirt := _mat("roaddirt", Color(0.34, 0.27, 0.19), 1.0)
	var stone := _mat("eaststone", Color(0.56, 0.53, 0.47), 0.95)
	var wood := _mat("wood", Color(0.35, 0.26, 0.17), 0.9)
	# the eastern road crosses the river, so it comes in two pieces with a bridge
	# between them: as one strip it dived into the riverbed and read as sand
	_path_mesh([Vector3(6.0, 0, -56.0), Vector3(7.6, 0, -60.0), Vector3(7.6, 0, -63.4)], 2.9, dirt, "EastRoadMesh")
	_path_mesh([Vector3(24.4, 0, -63.4), Vector3(26.0, 0, -67.0), Vector3(28.0, 0, -70.0)], 2.9, dirt, "EastRoadMeshEast")

	# the bridge itself: a plank deck a little above the water, with posts and rails
	var deck_y := -1.35 + 1.15
	var bridge := StaticBody3D.new()
	bridge.name = "EastBridge"
	bridge.collision_layer = 1
	bridge.position = Vector3(16.0, deck_y, -63.4)
	add_child(bridge)
	_box(bridge, Vector3(17.6, 0.22, 2.6), Vector3.ZERO, wood, true)
	for rx in [-1.18, 1.18]:
		_box(bridge, Vector3(17.6, 0.10, 0.10), Vector3(0, 1.0, rx), wood, false)
		_box(bridge, Vector3(17.6, 0.10, 0.10), Vector3(0, 0.55, rx), wood, false)
	for px2 in [-8.2, -4.1, 0.0, 4.1, 8.2]:
		for pz2 in [-1.18, 1.18]:
			_box(bridge, Vector3(0.12, 1.1, 0.12), Vector3(px2, 0.55, pz2), wood, false)

	# the sign that points the way, right where the road leaves the station yard
	var sx := 7.4
	var sz := -55.6
	var sy := _road_ground(sx, sz)
	var sign_post := StaticBody3D.new()
	sign_post.name = "EastSign"
	sign_post.collision_layer = 1
	sign_post.position = Vector3(sx, sy, sz)
	# the board faces the player walking in from the station, not the road itself
	sign_post.rotation.y = deg_to_rad(121.0)
	add_child(sign_post)
	_box(sign_post, Vector3(0.10, 1.5, 0.10), Vector3(0, 0.75, 0), wood, true)
	_box(sign_post, Vector3(0.78, 0.34, 0.06), Vector3(0.30, 1.30, 0), wood, true)
	var board := Area3D.new()
	board.name = "EastSignBoard"
	board.set_script(load("res://scripts/east_sign.gd"))
	board.collision_layer = 1
	board.collision_mask = 2
	board.position = Vector3(0.30, 1.10, 0)
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(1.1, 1.6, 1.0)
	bcs.shape = bbs
	board.add_child(bcs)
	sign_post.add_child(board)

	# the gate at the far end: two pillars, a lintel, and the trigger that ends stage 18
	var gx := 28.0
	var gz := -70.0
	var gy := _road_ground(gx, gz)
	var gate := StaticBody3D.new()
	gate.name = "EastGate"
	gate.collision_layer = 1
	gate.position = Vector3(gx, gy, gz)
	gate.rotation.y = deg_to_rad(-28.0)
	add_child(gate)
	_box(gate, Vector3(1.0, 4.4, 1.0), Vector3(-2.6, 2.2, 0), stone, true)
	_box(gate, Vector3(1.0, 4.4, 1.0), Vector3(2.6, 2.2, 0), stone, true)
	_box(gate, Vector3(6.2, 0.8, 1.1), Vector3(0, 4.4, 0), stone, true)
	_box(gate, Vector3(7.2, 0.3, 1.4), Vector3(0, 4.85, 0), stone, true)
	# the radio spot at the gate: Adam broadcasts from here at stage 19
	# the old horn speaker on the gate pillar: the voice reaches Adam here without
	# the station radio leaving its desk
	_box(gate, Vector3(0.42, 0.42, 0.42), Vector3(-2.6, 3.6, 0.6), stone, false)
	var horn := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.30
	hm.bottom_radius = 0.12
	hm.height = 0.42
	hm.radial_segments = 10
	horn.mesh = hm
	horn.material_override = stone
	horn.position = Vector3(-2.6, 3.6, 0.95)
	horn.rotation_degrees = Vector3(90, 0, 0)
	gate.add_child(horn)
	var bspot := Area3D.new()
	bspot.name = "EastBroadcastSpot"
	bspot.set_script(load("res://scripts/east_radio.gd"))
	bspot.position = Vector3(0, 1.2, 0.4)
	var bscs := CollisionShape3D.new()
	var bsbs := BoxShape3D.new()
	bsbs.size = Vector3(5.0, 3.0, 4.0)
	bscs.shape = bsbs
	bspot.add_child(bscs)
	gate.add_child(bspot)

	var trig := Area3D.new()
	trig.name = "EastGateTrigger"
	trig.set_script(load("res://scripts/east_gate.gd"))
	trig.collision_layer = 0
	trig.collision_mask = 3
	trig.position = Vector3(0, 1.4, 0)
	var tcs := CollisionShape3D.new()
	var tbs := BoxShape3D.new()
	tbs.size = Vector3(5.4, 4.0, 4.0)
	tcs.shape = tbs
	trig.add_child(tcs)
	gate.add_child(trig)

	# the eastern unit that answers Adam's broadcast: it walks up to the gate
	var unit := Node3D.new()
	unit.name = "EastUnit"
	unit.set_script(load("res://scripts/east_unit.gd"))
	unit.set("world", self)
	add_child(unit)

# ---------------------------------------------------------------- well
func _build_well() -> void:
	var wx := VILLAGE_CENTER.x + 2.0
	var wz := VILLAGE_CENTER.z + 6.0
	var gy := height_at(wx, wz)
	var stone := _mat("stone", Color(0.45, 0.44, 0.42))
	var well := StaticBody3D.new()
	well.name = "Well"
	add_child(well)
	# shaft: stone drum, a rim on top, dark water inside so it reads as a hole
	_cylinder(well, 1.1, 0.95, Vector3(wx, gy + 0.475, wz), stone, true)
	_cylinder(well, 1.18, 0.14, Vector3(wx, gy + 1.02, wz), stone, false)
	var water := _cylinder(well, 0.82, 0.06, Vector3(wx, gy + 0.72, wz), _mat("wellwater", Color(0.05, 0.11, 0.13), 0.25), false)
	water.name = "WellWater"
	# two posts and a crossbar for the rope
	for sx in [-0.95, 0.95]:
		_box(well, Vector3(0.14, 1.95, 0.14), Vector3(wx + sx, gy + 0.975, wz), _mat("wood", Color(0.30, 0.22, 0.15)), true)
	_box(well, Vector3(2.24, 0.13, 0.13), Vector3(wx, gy + 1.9, wz), _mat("wood", Color(0.30, 0.22, 0.15)), true)

	# rope hangs from the crossbar; scaling it on y lengthens it downward
	var rope := Node3D.new()
	rope.name = "Rope"
	rope.position = Vector3(wx, gy + 1.84, wz)
	add_child(rope)
	_cylinder(rope, 0.022, 0.92, Vector3(0, -0.46, 0), _mat("rope", Color(0.55, 0.46, 0.32), 0.95), false)

	# the bucket itself - this is the thing the player sees move
	var bucket := Node3D.new()
	bucket.name = "Bucket"
	bucket.position = Vector3(wx, gy + 0.72, wz)
	add_child(bucket)
	_cylinder(bucket, 0.21, 0.34, Vector3.ZERO, _mat("wood", Color(0.36, 0.27, 0.18)), false)
	_cylinder(bucket, 0.225, 0.05, Vector3(0, 0.14, 0), _mat("iron", Color(0.28, 0.28, 0.30), 0.5), false)
	var held := _cylinder(bucket, 0.18, 0.05, Vector3(0, 0.09, 0), _mat("wellwater", Color(0.10, 0.20, 0.22), 0.25), false)
	held.name = "HeldWater"
	held.visible = false

	var use := Area3D.new()
	use.name = "WellUse"
	use.set_script(load("res://scripts/well.gd"))
	use.position = Vector3(wx, gy + 1.0, wz)
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 2.4
	cs.shape = sp
	use.add_child(cs)
	add_child(use)
	use.set("bucket", bucket)
	use.set("rope", rope)
	use.set("water_disc", held)

# ---------------------------------------------------------------- village
func _build_village() -> void:
	var walls := [_mat("wall_a", Color(0.72, 0.68, 0.60)), _mat("wall_b", Color(0.66, 0.60, 0.52)), _mat("wall_c", Color(0.58, 0.55, 0.48))]
	var roof_mat := _mat("roof", Color(0.35, 0.24, 0.20))
	var wood := _mat("wood", Color(0.30, 0.22, 0.15))

	_house(Vector3(-16.0, 0, 4.0), 18.0, Vector3(7.0, 3.0, 6.0), walls[0], roof_mat, wood, true, "Old House")
	_house(Vector3(2.0, 0, -14.0), -22.0, Vector3(6.0, 2.8, 5.5), walls[1], roof_mat, wood, false, "House2")
	_house(Vector3(-20.0, 0, -16.0), 8.0, Vector3(6.5, 2.9, 5.5), walls[2], roof_mat, wood, false, "House3")
	_house(Vector3(6.0, 0, 6.0), 200.0, Vector3(8.5, 3.2, 7.0), walls[0], roof_mat, wood, true, "Store")
	_house(Vector3(-24.0, 0, 20.0), 40.0, Vector3(5.5, 2.6, 5.0), walls[1], roof_mat, wood, false, "Barn")
	# selective physics: a small set of loose props the player can actually push. They
	# sleep as soon as they settle, and the culler in game.gd freezes anything far away,
	# so the resting cost is zero.
	_phys_crates()

	_dress_village(walls[2], wood)

	_build_well()
	# lamp posts
	for p in [Vector3(-4, 0, 12), Vector3(-8, 0, -2), Vector3(2, 0, -6)]:
		var post := StaticBody3D.new()
		add_child(post)
		_cylinder(post, 0.09, 3.2, p + Vector3(0, 1.6, 0), wood, true)
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.22; sm.height = 0.44
		lamp.mesh = sm
		lamp.material_override = _mat("lampglow", Color(1.0, 0.86, 0.55), 0.4)
		lamp.position = p + Vector3(0, 3.3, 0)
		add_child(lamp)
		# the post used to be a glowing ball with no light under it; at night the pool
		# it throws is what makes the path walkable
		var gl := OmniLight3D.new()
		gl.name = "LampLight"
		gl.light_color = Color(1.0, 0.82, 0.52)
		gl.light_energy = 11.0
		gl.omni_range = 15.0
		gl.omni_attenuation = 0.8
		gl.shadow_enabled = false
		gl.position = p + Vector3(0, 3.1, 0)
		add_child(gl)

func _build_station() -> void:
	var concrete := _mat("concrete", Color(0.62, 0.61, 0.58), 0.95)
	var metal := _mat("metal", Color(0.30, 0.31, 0.32), 0.6)
	var dark := _mat("stationglass", Color(0.06, 0.08, 0.10), 0.35)
	var floor_mat := _mat("stationfloor", Color(0.44, 0.44, 0.42), 0.9)
	var cx := -6.0
	var cz := -54.0
	var cy := height_at(cx, cz)
	var station := StaticBody3D.new()
	station.name = "Station"
	station.position = Vector3(cx, cy, cz)
	add_child(station)
	_box(station, Vector3(23.4, 0.16, 19.4), Vector3(0, 0.06, 0), _mat("apron", Color(0.55, 0.54, 0.51)), false)
	var w := 11.0
	var d := 8.0
	var h := 4.2
	var t := 0.35
	var door_w := 1.9
	# walls, with a real doorway in the front wall
	_box(station, Vector3(w, h, t), Vector3(0, h * 0.5, -d * 0.5), concrete, true)
	_box(station, Vector3(t, h, d), Vector3(-w * 0.5, h * 0.5, 0), concrete, true)
	_box(station, Vector3(t, h, d), Vector3(w * 0.5, h * 0.5, 0), concrete, true)
	var side_w := (w - door_w) * 0.5
	_box(station, Vector3(side_w, h, t), Vector3(-(door_w * 0.5 + side_w * 0.5), h * 0.5, d * 0.5), concrete, true)
	_box(station, Vector3(side_w, h, t), Vector3(door_w * 0.5 + side_w * 0.5, h * 0.5, d * 0.5), concrete, true)
	_box(station, Vector3(door_w, h - 2.45, t), Vector3(0, 2.45 + (h - 2.45) * 0.5, d * 0.5), concrete, true)
	_box(station, Vector3(w + 0.5, 0.3, d + 0.5), Vector3(0, h + 0.15, 0), concrete, true)
	# the steel door, on a hinge
	var door_pivot := Node3D.new()
	door_pivot.name = "StationDoorPivot"
	door_pivot.position = Vector3(-door_w * 0.5, 0, d * 0.5)
	station.add_child(door_pivot)
	_box(door_pivot, Vector3(door_w, 2.4, 0.10), Vector3(door_w * 0.5, 1.2, 0), metal, false)
	var door := Area3D.new()
	door.name = "StationDoor"
	door.set_script(load("res://scripts/door.gd"))
	door.position = Vector3(0, 1.1, 0)
	var dcs := CollisionShape3D.new()
	var dbs := BoxShape3D.new()
	dbs.size = Vector3(2.2, 2.4, 1.6)
	dcs.shape = dbs
	door.add_child(dcs)
	door_pivot.add_child(door)
	door.set("pivot", door_pivot)
	for wx in [-3.4, 3.4]:
		_box(station, Vector3(1.1, 1.0, 0.08), Vector3(wx, 2.9, d * 0.5 + 0.06), dark, false)
		_box(station, Vector3(1.3, 0.12, 0.12), Vector3(wx, 3.46, d * 0.5 + 0.06), concrete, false)
		_box(station, Vector3(1.3, 0.12, 0.12), Vector3(wx, 2.34, d * 0.5 + 0.06), concrete, false)
	for wz in [-2.2, 2.2]:
		_box(station, Vector3(0.08, 1.0, 1.1), Vector3(-w * 0.5 - 0.06, 2.9, wz), dark, false)
	# roof clutter
	_box(station, Vector3(0.14, 3.2, 0.14), Vector3(-3.2, h + 1.7, -1.6), metal, false)
	var dish := MeshInstance3D.new()
	var dsm := SphereMesh.new()
	dsm.radius = 0.9
	dsm.height = 0.7
	dsm.is_hemisphere = true
	dish.mesh = dsm
	dish.material_override = _mat("dish", Color(0.72, 0.72, 0.70), 0.7)
	dish.position = Vector3(-3.2, h + 2.9, -1.6)
	dish.rotation_degrees.x = -35.0
	station.add_child(dish)
	var tank := MeshInstance3D.new()
	var tkm := CylinderMesh.new()
	tkm.top_radius = 0.9
	tkm.bottom_radius = 0.9
	tkm.height = 1.6
	tank.mesh = tkm
	tank.material_override = metal
	tank.position = Vector3(3.6, h + 1.0, -2.2)
	station.add_child(tank)
	# a light on a pole outside, still running
	var pole := Vector3(6.6, 0, 5.2)
	_box(station, Vector3(0.16, 4.6, 0.16), pole + Vector3(0, 2.3, 0), metal, true)
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.86, 0.55)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.80, 0.42)
	bulb_mat.emission_energy_multiplier = 2.2
	var lamp := MeshInstance3D.new()
	var lsm := SphereMesh.new()
	lsm.radius = 0.2
	lsm.height = 0.4
	lamp.mesh = lsm
	lamp.material_override = bulb_mat
	lamp.position = pole + Vector3(0, 4.7, 0)
	station.add_child(lamp)
	var glow := OmniLight3D.new()
	glow.position = pole + Vector3(0, 4.6, 0)
	glow.light_color = Color(1.0, 0.84, 0.55)
	glow.light_energy = 2.2
	glow.omni_range = 12.0
	glow.shadow_enabled = false
	station.add_child(glow)
	# fence: chain link panels, with one panel down at the back
	var fx := 12.0
	var fz := 10.0
	var post := 0.0
	while post <= fx * 2.0:
		_box(station, Vector3(0.10, 2.2, 0.10), Vector3(-fx + post, 1.1, fz), metal, false)
		_box(station, Vector3(0.10, 2.2, 0.10), Vector3(-fx + post, 1.1, -fz), metal, false)
		post += 3.0
	post = 0.0
	while post <= fz * 2.0:
		for side in [-1.0, 1.0]:
			_box(station, Vector3(0.10, 2.2, 0.10), Vector3(side * fx, 1.1, -fz + post), metal, false)
		post += 3.0
	for ry in [0.75, 1.6]:
		_box(station, Vector3(fx * 2.0, 0.05, 0.05), Vector3(0, ry, fz), metal, false)
		_box(station, Vector3(0.05, 0.05, fz * 2.0), Vector3(-fx, ry, 0), metal, false)
		_box(station, Vector3(0.05, 0.05, fz * 2.0), Vector3(fx, ry, 0), metal, false)
		# the back fence is broken in the middle: a panel is lying in the grass
		_box(station, Vector3(fx - 1.9, 0.05, 0.05), Vector3(-(fx + 1.9) * 0.5, ry, -fz), metal, false)
		_box(station, Vector3(fx - 1.9, 0.05, 0.05), Vector3((fx + 1.9) * 0.5, ry, -fz), metal, false)
	_box(station, Vector3(3.4, 0.05, 2.2), Vector3(2.4, 0.10, -fz - 1.4), metal, false)
	_box(station, Vector3(3.4, 2.0, 0.09), Vector3(0, 1.0, fz), metal, true)
	var gate := Area3D.new()
	gate.name = "StationGate"
	gate.set_script(load("res://scripts/station_gate.gd"))
	gate.position = Vector3(0, 1.1, fz + 0.7)
	var gcs := CollisionShape3D.new()
	var gbs := BoxShape3D.new()
	gbs.size = Vector3(4.0, 2.4, 2.4)
	gcs.shape = gbs
	gate.add_child(gcs)
	station.add_child(gate)
	# ------------------------------------------------------------- inside
	_box(station, Vector3(w - 0.4, 0.10, d - 0.4), Vector3(0, 0.10, 0), floor_mat, false)
	var desk_wood := _mat("desk", Color(0.36, 0.30, 0.24), 0.9)
	var paper_mat := _mat("paper3", Color(0.88, 0.85, 0.74), 0.92)
	var ink := _mat("ink", Color(0.22, 0.20, 0.18), 0.9)
	var desk_z := -d * 0.5 + 0.9
	for dx in [-3.0, 0.0, 3.0]:
		_box(station, Vector3(2.2, 0.08, 0.9), Vector3(dx, 0.78, desk_z), desk_wood, true)
		for lx in [-0.95, 0.95]:
			_box(station, Vector3(0.08, 0.74, 0.08), Vector3(dx + lx, 0.37, desk_z), desk_wood, false)
		var chair_z := desk_z + 0.85
		_box(station, Vector3(0.52, 0.07, 0.52), Vector3(dx, 0.45, chair_z), desk_wood, false)
		_box(station, Vector3(0.52, 0.62, 0.07), Vector3(dx, 0.76, chair_z + 0.24), desk_wood, false)
		for cx2 in [-0.21, 0.21]:
			for cz2 in [-0.21, 0.21]:
				_box(station, Vector3(0.06, 0.45, 0.06), Vector3(dx + cx2, 0.22, chair_z + cz2), desk_wood, false)
		for pi in 2:
			var pp := Vector3(dx - 0.45 + pi * 0.55, 0.83, desk_z + 0.05 * pi)
			var sheet := _box(station, Vector3(0.30, 0.012, 0.22), pp, paper_mat, false)
			sheet.rotation.y = deg_to_rad(-12.0 + pi * 20.0)
			var line := _box(station, Vector3(0.20, 0.014, 0.03), pp + Vector3(0, 0.006, -0.04), ink, false)
			line.rotation.y = sheet.rotation.y
	# where the radio from the camp goes: on the middle desk
	var desk_radio := _radio_prop(station, Vector3(0, 0.82, desk_z + 0.06), 0.0)
	desk_radio.name = "DeskRadio"
	desk_radio.visible = false
	var rspot := Area3D.new()
	rspot.name = "StationRadioSpot"
	rspot.set_script(load("res://scripts/station_radio_spot.gd"))
	rspot.position = Vector3(0, 1.1, desk_z + 0.95)
	var rscs := CollisionShape3D.new()
	var rsbs := BoxShape3D.new()
	rsbs.size = Vector3(1.7, 1.7, 1.7)
	rscs.shape = rsbs
	rspot.add_child(rscs)
	station.add_child(rspot)
	# once the radio is on the desk it can answer: an area right at it
	var ear := Area3D.new()
	ear.name = "DeskRadioEar"
	ear.set_script(load("res://scripts/desk_radio.gd"))
	ear.position = Vector3(0, 1.1, desk_z + 0.95)
	var ecs := CollisionShape3D.new()
	var ebs := BoxShape3D.new()
	ebs.size = Vector3(1.7, 1.7, 1.7)
	ecs.shape = ebs
	ear.add_child(ecs)
	station.add_child(ear)
	_box(station, Vector3(3.4, 1.6, 0.06), Vector3(0, 2.7, -d * 0.5 + 0.22), _mat("mapboard", Color(0.74, 0.70, 0.58), 0.95), false)
	for mi in 3:
		_box(station, Vector3(3.0, 0.03, 0.02), Vector3(0, 2.25 + mi * 0.42, -d * 0.5 + 0.26), _mat("mapline", Color(0.40, 0.32, 0.24), 0.9), false)
	_box(station, Vector3(0.9, 0.03, 0.02), Vector3(-0.7, 2.85, -d * 0.5 + 0.27), ink, false)
	_box(station, Vector3(0.5, 0.03, 0.02), Vector3(0.9, 2.45, -d * 0.5 + 0.27), ink, false)
	# the frequency wall: numbers written over each other, next to the map
	var board_mat := _mat("freqboard", Color(0.50, 0.51, 0.48), 0.9)
	_box(station, Vector3(2.4, 1.4, 0.05), Vector3(-3.2, 2.35, -d * 0.5 + 0.19), board_mat, false)
	var chalk := _mat("chalk", Color(0.90, 0.90, 0.85), 0.95)
	for i in 7:
		var ly := 1.82 + float(i) * 0.16
		var lw := 1.9 - float(i % 3) * 0.28
		_box(station, Vector3(lw, 0.022, 0.02), Vector3(-3.2 + float(i % 2) * 0.07, ly, -d * 0.5 + 0.23), chalk, false)
	_box(station, Vector3(0.9, 0.035, 0.02), Vector3(-3.0, 1.72, -d * 0.5 + 0.24), _mat("marker", Color(0.30, 0.32, 0.42), 0.9), false)
	var fboard := Area3D.new()
	fboard.name = "StationBoard"
	fboard.set_script(load("res://scripts/station_board.gd"))
	fboard.position = Vector3(-3.2, 1.7, -d * 0.5 + 1.1)
	var fcs := CollisionShape3D.new()
	var fbs := BoxShape3D.new()
	fbs.size = Vector3(2.6, 2.4, 2.0)
	fcs.shape = fbs
	fboard.add_child(fcs)
	station.add_child(fboard)
	var ceil_lamp := OmniLight3D.new()
	ceil_lamp.position = Vector3(0, 3.5, 0)
	ceil_lamp.light_color = Color(1.0, 0.94, 0.82)
	ceil_lamp.light_energy = 2.0
	ceil_lamp.omni_range = 11.0
	ceil_lamp.shadow_enabled = false
	station.add_child(ceil_lamp)
	var tube := MeshInstance3D.new()
	var tbm := BoxMesh.new()
	tbm.size = Vector3(2.4, 0.08, 0.16)
	tube.mesh = tbm
	var tube_mat := StandardMaterial3D.new()
	tube_mat.albedo_color = Color(1.0, 0.97, 0.88)
	tube_mat.emission_enabled = true
	tube_mat.emission = Color(1.0, 0.95, 0.82)
	tube_mat.emission_energy_multiplier = 1.8
	tube.material_override = tube_mat
	tube.position = Vector3(0, 3.65, 0)
	station.add_child(tube)
	var doc := Area3D.new()
	doc.name = "StationDoc"
	doc.set_script(load("res://scripts/station_doc.gd"))
	doc.position = Vector3(0, 0.95, desk_z)
	var ncs := CollisionShape3D.new()
	var nbs := BoxShape3D.new()
	nbs.size = Vector3(2.4, 1.4, 1.8)
	ncs.shape = nbs
	doc.add_child(ncs)
	station.add_child(doc)

func _dress_village(wall: Material, wood: Material) -> void:
	var props := StaticBody3D.new()
	props.name = "VillageProps"
	add_child(props)
	# the road-edge fence and its posts get their own weathered timber instead of the
	# near-white shared "wood" material
	var fencewood := _mat("fencewood", Color(0.58, 0.47, 0.34), 0.95)
	var stone := _mat("stone", Color(0.45, 0.44, 0.42))
	var hay := _mat("hay", Color(0.62, 0.52, 0.30), 0.95)
	var cloth := _mat("fabric", Color(0.55, 0.50, 0.44), 0.95)
	# every prop sits on the ground under it, not on a flat plane at zero
	var g := func(x: float, z: float) -> float: return height_at(x, z)
	# barrels and crates by the store
	for p in [Vector3(9.4, 0, 3.0), Vector3(10.2, 0, 3.6), Vector3(9.0, 0, 2.2)]:
		_cylinder(props, 0.30, 0.82, Vector3(p.x, g.call(p.x, p.z) + 0.41, p.z), wood)
	_box(props, Vector3(0.7, 0.55, 0.7), Vector3(10.6, g.call(10.6, 1.4) + 0.28, 1.4), wood)
	_box(props, Vector3(0.6, 0.5, 0.6), Vector3(10.2, g.call(10.2, 1.0) + 0.25, 1.0), wood)
	_box(props, Vector3(0.55, 0.45, 0.55), Vector3(10.5, g.call(10.5, 1.45) + 0.78, 1.45), wood)
	# hay bales by the barn
	for p in [Vector3(-27.0, 0, 18.0), Vector3(-26.0, 0, 17.2), Vector3(-27.2, 0, 16.6)]:
		_box(props, Vector3(1.1, 0.8, 0.8), Vector3(p.x, g.call(p.x, p.z) + 0.4, p.z), hay)
	# a low fence along the road edge into the village
	var z := 24.0
	while z > 8.0:
		_cylinder(props, 0.075, 1.0, Vector3(-9.6, g.call(-9.6, z) + 0.5, z), fencewood)
		z -= 1.6
	# the rails follow the ground in short pieces so they never float or sink
	var rz := 24.0
	while rz > 8.4:
		var y0: float = g.call(-9.6, rz) + 0.78
		_box(props, Vector3(0.09, 0.11, 1.6), Vector3(-9.6, y0, rz - 0.8), fencewood, false)
		_box(props, Vector3(0.09, 0.11, 1.6), Vector3(-9.6, y0 - 0.34, rz - 0.8), fencewood, false)
		_box(props, Vector3(0.09, 0.11, 1.6), Vector3(-9.6, y0 - 0.62, rz - 0.8), fencewood, false)
		rz -= 1.6
	# laundry line between two houses
	_cylinder(props, 0.05, 2.4, Vector3(-9.0, g.call(-9.0, -10.0) + 1.2, -10.0), wood)
	_cylinder(props, 0.05, 2.4, Vector3(-5.0, g.call(-5.0, -10.0) + 1.2, -10.0), wood)
	var ly: float = (g.call(-9.0, -10.0) + g.call(-5.0, -10.0)) * 0.5 + 2.2
	_box(props, Vector3(4.0, 0.03, 0.03), Vector3(-7.0, ly, -10.0), wood, false)
	for i in 3:
		_box(props, Vector3(0.7, 0.8, 0.02), Vector3(-8.2 + i * 1.2, ly - 0.42, -10.0), cloth, false)
	# a hand cart beside the road
	var cy: float = g.call(-12.0, 13.0)
	var cartwood := _mat("cartwood", Color(0.36, 0.27, 0.18), 0.94)
	_box(props, Vector3(1.6, 0.10, 1.0), Vector3(-12.0, cy + 0.52, 13.0), cartwood)
	# the wheels were 8 m away from the cart bed, so the bed floated in the grass and two
	# loose wheels lay somewhere else. Wheels under the bed, on one axle, plus two rails.
	var axle := _cylinder(props, 0.045, 1.24, Vector3(-12.0, cy + 0.42, 13.0), cartwood)
	axle.rotation_degrees = Vector3(90, 0, 0)
	for wz in [-0.56, 0.56]:
		var wheel := _cylinder(props, 0.42, 0.09, Vector3(-12.0, cy + 0.42, 13.0 + wz), cartwood)
		wheel.rotation_degrees = Vector3(90, 0, 0)
	for rx in [-0.62, 0.62]:
		_box(props, Vector3(0.09, 0.42, 0.09), Vector3(-12.0 + rx, cy + 0.28, 13.0), wood, false)
	_box(props, Vector3(1.5, 0.09, 0.10), Vector3(-10.9, cy + 0.66, 13.0), cartwood, false)
	# a bed and four wheels alone read as two discs and a plank. Side boards make it a cart.
	var board := _mat("cartboard", Color(0.42, 0.32, 0.21), 0.94)
	for bz in [-0.47, 0.47]:
		_box(props, Vector3(1.58, 0.36, 0.07), Vector3(-12.0, cy + 0.74, 13.0 + bz), board, false)
	for bx in [-0.77, 0.77]:
		_box(props, Vector3(0.07, 0.36, 0.96), Vector3(-12.0 + bx, cy + 0.74, 13.0), board, false)
	for wz in [-0.56, 0.56]:
		var hub := _cylinder(props, 0.10, 0.16, Vector3(-12.0, cy + 0.42, 13.0 + wz), board)
		hub.rotation_degrees = Vector3(90, 0, 0)
	# stones scattered off the path
	for p in [Vector3(-6.0, 0, 3.0), Vector3(4.5, 0, 10.0), Vector3(-14.0, 0, -6.0)]:
		_box(props, Vector3(0.5, 0.3, 0.4), Vector3(p.x, g.call(p.x, p.z) + 0.15, p.z), stone, false)


func _phys_crates() -> void:
	var crate_mat := _mat("crate", Color(0.42, 0.32, 0.21), 0.92)
	var spots := [
		Vector3(-13.6, 0, 11.4), Vector3(-13.0, 0, 12.3), Vector3(-13.3, 0, 11.85),
		Vector3(-13.3, 0.60, 11.85), Vector3(-14.3, 0, 12.9), Vector3(-14.35, 0.58, 12.85),
	]
	var i := 0
	for sp in spots:
		if is_inside_building(sp.x, sp.z, 0.5):
			continue
		var body := RigidBody3D.new()
		body.name = "PhysCrate%d" % i
		i += 1
		body.mass = 9.0
		body.can_sleep = true
		body.sleeping = true
		# heavy damping: a crate in a village should thud and stop, not skate
		body.linear_damp = 1.6
		body.angular_damp = 2.4
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.55, 0.55, 0.55)
		cs.shape = bs
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.55, 0.55)
		mi.mesh = bm
		mi.material_override = crate_mat
		body.add_child(mi)
		body.add_to_group("phys_prop")
		var gy: float = height_at(sp.x, sp.z)
		body.position = Vector3(sp.x, gy + 0.29 + sp.y, sp.z)
		body.rotation.y = rng.randf_range(0.0, TAU)
		add_child(body)

func _on_station_ground(x: float, z: float, r := 13.5) -> bool:
	return Vector2(x + 6.0, z + 54.0).length() < r

## True when a scatter point falls inside any building footprint: the village
## houses, the station, the north relay hut, or the antenna shed. Scatter used to
## be excluded one building at a time, so every new building grew grass inside it.
func is_inside_building(x: float, z: float, margin := 0.4) -> bool:
	if _inside_building(x, z, margin):
		return true
	if absf(x + 6.0) < 5.5 + margin and absf(z + 54.0) < 4.0 + margin:
		return true
	if absf(x - NORTH_RELAY.x) < 3.8 + margin and absf(z - NORTH_RELAY.z) < 3.8 + margin:
		return true
	if Vector2(x - 39.2, z + 47.4).length() < 4.2 + margin:
		return true
	return false

func _inside_building(x: float, z: float, margin := 0.4) -> bool:
	for pad in HOUSE_PADS:
		var pc: Vector2 = pad["p"]
		var ps: Vector2 = pad["s"]
		var dx: float = x - pc.x
		var dz: float = z - pc.y
		var a: float = deg_to_rad(float(pad["r"]))
		var lx: float = dx * cos(a) - dz * sin(a)
		var lz: float = dx * sin(a) + dz * cos(a)
		if absf(lx) < ps.x * 0.5 - margin and absf(lz) < ps.y * 0.5 - margin:
			return true
	return false

func _house(pos: Vector3, rot_deg: float, size: Vector3, wall: Material, roof: Material, wood: Material, open_door: bool, node_name: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	# sit the house on its pad, not at y = 0: the pad is flattened to the terrain height
	# at the house centre, and the two used to disagree by up to half a metre
	body.position = Vector3(pos.x, height_at(pos.x, pos.z), pos.z)
	body.rotation_degrees.y = rot_deg
	add_child(body)
	var w := size.x
	var d := size.z
	var h := size.y
	# the wall material for this building: the same plaster texture, but drawn by a shader
	# that darkens it with height above this building's own base (see shaders/wall_falloff)
	var wall_mat: Material = wall
	if wall is StandardMaterial3D:
		var src: StandardMaterial3D = wall
		var ws: ShaderMaterial = ShaderMaterial.new()
		ws.shader = load("res://shaders/wall_falloff.gdshader")
		ws.set_shader_parameter("albedo_tex", src.albedo_texture)
		ws.set_shader_parameter("tint", src.albedo_color)
		ws.set_shader_parameter("uv_scale", src.uv1_scale.x if src.uv1_scale.x > 0.01 else 1.0)
		ws.set_shader_parameter("base_y", body.position.y)
		ws.set_shader_parameter("wall_h", h)
		wall_mat = ws
	wall = wall_mat
	_house_rects.append({"c": Vector2(pos.x, pos.z), "rot": rot_deg, "hx": w * 0.5, "hz": d * 0.5})
	# contact shadow: without it the walls float on the grass, especially in flat light
	var ao := MeshInstance3D.new()
	var ao_mesh := CylinderMesh.new()
	ao_mesh.top_radius = maxf(w, d) * 0.72
	ao_mesh.bottom_radius = maxf(w, d) * 0.78
	ao_mesh.height = 0.02
	ao.mesh = ao_mesh
	var ao_mat := StandardMaterial3D.new()
	ao_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.30)
	ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ao_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ao.material_override = ao_mat
	ao.position = Vector3(0, 0.015, 0)
	body.add_child(ao)
	var t := 0.22
	var door_w := 1.25
	# every house was the same box with the same eight windows in the same places, which is
	# why a street of them read as stamped. The variant comes from the position, so it is
	# the same every run and does not shuffle when the world is rebuilt.
	var hv := int(absf(pos.x) * 3.0 + absf(pos.z) * 7.0 + rot_deg * 0.5)
	var win_ys: float = h * (0.58 + 0.035 * float(hv % 3))
	var shutters_on: bool = (hv % 4) != 0
	var roof_pitch: float = 1.25 + 0.35 * float(hv % 3)
	var front_xs: Array = [-w * 0.28, w * 0.28]
	if w >= 8.4 and (hv % 2) == 0:
		front_xs = [-w * 0.34, 0.0, w * 0.34]
	# raised timber floor over a stone foundation, so the ground never pokes through
	_box(body, Vector3(w, 0.40, d), Vector3(0, 0.30, 0), _mat("floor", Color(0.55, 0.48, 0.40)))
	# 0.44 m shows above the ground, the rest is a skirt buried 1.5 m down so a dip in the
	# terrain at a corner can never open a gap under the wall
	_box(body, Vector3(w + 0.3, 2.0, d + 0.3), Vector3(0, -0.56, 0), _mat("stone", Color(0.45, 0.44, 0.42)))
	# dark timber ceiling under the roof
	# the ceiling has to reach the roof, or the eave overhang shows the inside of the roof
	# prism from below: a flat, unlit tan sheet hanging past the wall
	_box(body, Vector3(w + 0.42, 0.10, d + 0.42), Vector3(0, h - 0.03, 0), _mat("wood", Color(0.28, 0.22, 0.17)), false)
	# back + sides
	_box(body, Vector3(w, h, t), Vector3(0, h * 0.5, -d * 0.5), wall)
	_box(body, Vector3(t, h, d), Vector3(-w * 0.5, h * 0.5, 0), wall)
	_box(body, Vector3(t, h, d), Vector3(w * 0.5, h * 0.5, 0), wall)
	# front wall with a doorway
	var side := (w - door_w) * 0.5
	_box(body, Vector3(side, h, t), Vector3(-(door_w * 0.5 + side * 0.5), h * 0.5, d * 0.5), wall)
	_box(body, Vector3(side, h, t), Vector3(door_w * 0.5 + side * 0.5, h * 0.5, d * 0.5), wall)
	_box(body, Vector3(door_w, h - 2.15, t), Vector3(0, 2.15 + (h - 2.15) * 0.5, d * 0.5), wall)
	var splash := _mat("wallsplash", Color(0.62, 0.60, 0.54), 0.95)
	_box(body, Vector3(w - 0.02, 0.34, 0.02), Vector3(0, 0.62, d * 0.5 + 0.012), splash, false)
	_box(body, Vector3(w - 0.02, 0.34, 0.02), Vector3(0, 0.62, -d * 0.5 - 0.012), splash, false)
	_box(body, Vector3(0.02, 0.34, d - 0.02), Vector3(-w * 0.5 - 0.012, 0.62, 0), splash, false)
	_box(body, Vector3(0.02, 0.34, d - 0.02), Vector3(w * 0.5 + 0.012, 0.62, 0), splash, false)
	# dark timber corner posts and an eave beam: a bare plaster plane reads as a white box
	# at 80 m, but four dark verticals plus a shadowed band under the roof give it edges
	var post := _mat("cornerpost", Color(0.30, 0.24, 0.17), 0.95)
	for cx in [-w * 0.5, w * 0.5]:
		for cz in [-d * 0.5, d * 0.5]:
			_box(body, Vector3(0.16, h, 0.16), Vector3(cx, h * 0.5, cz), post, false)
	_box(body, Vector3(w + 0.22, 0.14, d + 0.22), Vector3(0, h - 0.05, 0), _mat("eavebeam", Color(0.26, 0.21, 0.15), 0.95), false)
	# roof
	var roof_mi := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(w + 0.6, roof_pitch, d + 0.6)
	roof_mi.mesh = prism
	# a third of the roofs are weathered grey tile instead of fresh terracotta
	roof_mi.material_override = _mat("roof_old", Color(0.46, 0.42, 0.36), 0.95) if absi(hv) % 3 == 1 else roof
	roof_mi.position = Vector3(0, h + roof_pitch * 0.5, 0)
	body.add_child(roof_mi)
	# a roof has a thickness. The prism had none, so its rim was a paper edge and read as a
	# flat sheet at 40 m. A fascia band under the rim and a ridge cap give it a visible edge.
	var fascia := _mat("rooffascia", Color(0.52, 0.33, 0.22), 0.92)
	for fx in [-1.0, 1.0]:
		_box(body, Vector3(0.11, 0.17, d + 0.62), Vector3(fx * (w + 0.55) * 0.5, h - 0.06, 0), fascia, false)
	for fz in [-1.0, 1.0]:
		_box(body, Vector3(w + 0.62, 0.17, 0.11), Vector3(0, h - 0.06, fz * (d + 0.55) * 0.5), fascia, false)
	_box(body, Vector3(0.24, 0.11, d + 0.64), Vector3(0, h + roof_pitch - 0.03, 0), _mat("roofridge", Color(0.46, 0.29, 0.20), 0.9), false)
	# a chimney on every third house: cheap, and it breaks the roofline at any distance
	if absi(hv) % 3 == 0:
		var chx: float = w * 0.26
		_box(body, Vector3(0.62, 1.35, 0.62), Vector3(chx, h + roof_pitch * 0.62, -d * 0.18), _mat("stone", Color(0.45, 0.44, 0.42)), false)
		_box(body, Vector3(0.74, 0.10, 0.74), Vector3(chx, h + roof_pitch * 0.62 + 0.72, -d * 0.18), _mat("stone", Color(0.45, 0.44, 0.42)), false)
	# door
	var door_root := Node3D.new()
	door_root.name = "DoorPivot"
	door_root.position = Vector3(-door_w * 0.5, 0, d * 0.5)
	body.add_child(door_root)
	var doorwood := _mat("doorwood", Color(0.34, 0.26, 0.20), 0.95)
	var door_mesh := _box(door_root, Vector3(door_w, 2.1, 0.09), Vector3(door_w * 0.5, 1.05, 0), doorwood, false)
	door_mesh.name = "DoorPanel"
	# the leaf was a bare slab: planks, two braces and a handle give it scale at 3 m
	for pi in 3:
		var px: float = door_w * (float(pi) + 0.5) / 3.0
		_box(door_root, Vector3(0.025, 2.0, 0.02), Vector3(px - door_w / 6.0, 1.05, 0.05), _mat("doorgroove", Color(0.16, 0.12, 0.09), 0.95), false)
	for by2 in [0.52, 1.58]:
		_box(door_root, Vector3(door_w - 0.14, 0.13, 0.03), Vector3(door_w * 0.5, by2, 0.055), _mat("doorbrace", Color(0.26, 0.20, 0.15), 0.95), false)
	_box(door_root, Vector3(0.05, 0.05, 0.11), Vector3(door_w - 0.20, 1.02, 0.10), _mat("doorgrip", Color(0.24, 0.22, 0.20), 0.45), false)
	# a doorway needs a frame and a threshold, or the opening reads as a painted hole
	var frame := _mat("doorframe", Color(0.30, 0.24, 0.18), 0.95)
	for jx in [-1.0, 1.0]:
		_box(body, Vector3(0.13, 2.24, 0.17), Vector3(jx * (door_w * 0.5 + 0.065), 1.12, d * 0.5 + 0.06), frame, false)
	_box(body, Vector3(door_w + 0.32, 0.17, 0.19), Vector3(0, 2.24, d * 0.5 + 0.06), frame, false)
	_box(body, Vector3(door_w + 0.30, 0.09, 0.34), Vector3(0, 0.045, d * 0.5 + 0.12), _mat("stone", Color(0.45, 0.44, 0.42)), false)
	if open_door:
		var door := Area3D.new()
		door.name = "Door"
		door.set_script(load("res://scripts/door.gd"))
		door.position = Vector3(0, 1.0, 0)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.6, 2.2, 1.4)
		cs.shape = bs
		door.add_child(cs)
		door_root.add_child(door)
		door.set("pivot", door_root)
	# windows: recessed dark glass with a timber frame and sill
	# interior mapping: a window is a hole into a virtual room, not a dark panel
	var glass := ShaderMaterial.new()
	glass.shader = load("res://assets/shaders/interior_window.gdshader")
	glass_mat = glass
	var shutter := _mat("shutter_a" if hv % 2 == 0 else "shutter_b", Color(0.38, 0.30, 0.21), 0.95)
	for sx in front_xs:
		# the pane sits on the wall face: the wall itself is solid, there is no hole cut for it
		_box(body, Vector3(1.08, 1.08, 0.03), Vector3(sx, win_ys, d * 0.5 + 0.115), glass, false)
		var mull := _mat("mullion", Color(0.72, 0.68, 0.60), 0.9)
		_box(body, Vector3(0.045, 1.08, 0.05), Vector3(sx, win_ys, d * 0.5 + 0.135), mull, false)
		_box(body, Vector3(1.08, 0.045, 0.05), Vector3(sx, win_ys + 0.14, d * 0.5 + 0.135), mull, false)
		# the frames sat almost flush with the plaster, so a window had no shadow line and
		# read as a black rectangle painted on the wall. Proud frames plus a deep sill.
		_box(body, Vector3(1.25, 0.12, 0.26), Vector3(sx, win_ys + 0.58, d * 0.5 + 0.075), wood, false)
		_box(body, Vector3(1.30, 0.11, 0.30), Vector3(sx, win_ys - 0.60, d * 0.5 + 0.09), wood, false)
		_box(body, Vector3(0.12, 1.25, 0.24), Vector3(sx - 0.62, win_ys, d * 0.5 + 0.065), wood, false)
		_box(body, Vector3(0.12, 1.25, 0.24), Vector3(sx + 0.62, win_ys, d * 0.5 + 0.065), wood, false)
		_box(body, Vector3(0.12, 1.25, 0.16), Vector3(sx + 0.62, win_ys, d * 0.5 + 0.04), wood, false)
		_box(body, Vector3(1.35, 0.1, 0.28), Vector3(sx, win_ys - 0.68, d * 0.5 + 0.06), _mat("stone", Color(0.45, 0.44, 0.42)), false)
		# shutters swung open against the wall
		for sxo in ([-0.86, 0.86] if shutters_on else []):
			_box(body, Vector3(0.42, 1.16, 0.06), Vector3(sx + sxo, win_ys, d * 0.5 + 0.14), shutter, false)
		# boards nailed across the lower half: the village has been empty a long time
		for by in ([0.22, 0.46] if shutters_on else []):
			_box(body, Vector3(1.06, 0.14, 0.05), Vector3(sx, win_ys - by, d * 0.5 + 0.15), shutter, false)
	# back wall windows: every house was a blank panel from behind, and the store's
	# back is the first big wall a player walks past
	for bx in front_xs:
		_box(body, Vector3(1.08, 1.08, 0.03), Vector3(bx, win_ys, -d * 0.5 - 0.115), glass, false)
		_box(body, Vector3(1.25, 0.12, 0.16), Vector3(bx, win_ys + 0.58, -d * 0.5 - 0.04), wood, false)
		_box(body, Vector3(1.25, 0.12, 0.16), Vector3(bx, win_ys - 0.58, -d * 0.5 - 0.04), wood, false)
		_box(body, Vector3(0.12, 1.25, 0.16), Vector3(bx - 0.62, win_ys, -d * 0.5 - 0.04), wood, false)
		_box(body, Vector3(0.12, 1.25, 0.16), Vector3(bx + 0.62, win_ys, -d * 0.5 - 0.04), wood, false)
		_box(body, Vector3(1.35, 0.1, 0.28), Vector3(bx, win_ys - 0.68, -d * 0.5 - 0.06), _mat("stone", Color(0.45, 0.44, 0.42)), false)
		for sxo in ([-0.86, 0.86] if shutters_on else []):
			_box(body, Vector3(0.42, 1.16, 0.06), Vector3(bx + sxo, win_ys, -d * 0.5 - 0.14), shutter, false)
	# side windows: without these the long walls were blank panels
	for sside in [-1.0, 1.0]:
		var sz_list: Array = [-d * 0.24, d * 0.24] if shutters_on else [0.0]
		for szv in sz_list:
			var fx: float = sside * (w * 0.5 + 0.115)
			_box(body, Vector3(0.03, 1.08, 1.08), Vector3(fx, win_ys, szv), glass, false)
			_box(body, Vector3(0.16, 0.12, 1.25), Vector3(sside * (w * 0.5 + 0.04), win_ys + 0.58, szv), wood, false)
			_box(body, Vector3(0.16, 0.12, 1.25), Vector3(sside * (w * 0.5 + 0.04), win_ys - 0.58, szv), wood, false)
			_box(body, Vector3(0.16, 1.25, 0.12), Vector3(sside * (w * 0.5 + 0.04), win_ys, szv - 0.62), wood, false)
			_box(body, Vector3(0.16, 1.25, 0.12), Vector3(sside * (w * 0.5 + 0.04), win_ys, szv + 0.62), wood, false)
			_box(body, Vector3(0.28, 0.1, 1.35), Vector3(sside * (w * 0.5 + 0.06), win_ys - 0.68, szv), _mat("stone", Color(0.45, 0.44, 0.42)), false)
			for szo in ([-0.86, 0.86] if shutters_on else []):
				_box(body, Vector3(0.06, 1.16, 0.42), Vector3(sside * (w * 0.5 + 0.14), win_ys, szv + szo), shutter, false)
	if node_name == "Store":
		var sign_post := _box(body, Vector3(2.6, 0.7, 0.12), Vector3(0, h + 1.35, d * 0.5 + 0.2), _mat("sign", Color(0.55, 0.40, 0.20)), false)
		sign_post.name = "Sign"
		_dress_store(body, w, d, h, wood)
	if node_name == "Old House":
		_dress_interior(body, w, d, h, wood)
		# table + the readable note
		var table := StaticBody3D.new()
		table.name = "Table"
		table.position = pos + Vector3(0, 0, -1.0).rotated(Vector3.UP, deg_to_rad(rot_deg))
		add_child(table)
		_box(table, Vector3(1.5, 0.09, 0.9), Vector3(0, 0.78, 0), wood, true)
		for sx in [-0.62, 0.62]:
			for sz in [-0.34, 0.34]:
				_box(table, Vector3(0.09, 0.78, 0.09), Vector3(sx, 0.39, sz), wood, false)
		var note := Area3D.new()
		note.name = "Note"
		note.set_script(load("res://scripts/note.gd"))
		note.position = table.position + Vector3(0, 0.84, 0)
		var ncs := CollisionShape3D.new()
		var nbs := BoxShape3D.new()
		nbs.size = Vector3(1.2, 0.6, 1.2)
		ncs.shape = nbs
		note.add_child(ncs)
		add_child(note)
		var paper := MeshInstance3D.new()
		var pbm := BoxMesh.new()
		pbm.size = Vector3(0.3, 0.02, 0.22)
		paper.mesh = pbm
		paper.material_override = _mat("paper", Color(0.93, 0.90, 0.80), 0.9)
		paper.position = note.position + Vector3(0, 0.03, 0)
		paper.rotation_degrees.y = 12.0
		add_child(paper)

func _dress_store(body: StaticBody3D, w: float, d: float, h: float, wood: Material) -> void:
	var plank := _mat("plank", Color(0.42, 0.31, 0.20))
	var tin := _mat("tin", Color(0.56, 0.53, 0.47), 0.6)
	var label := _mat("label", Color(0.60, 0.28, 0.22), 0.9)
	var sack := _mat("sack", Color(0.55, 0.48, 0.34), 0.95)
	# the ground under the shop is not flat, so the floor sits just above its highest point
	var maxh := -1000.0
	for ix in 13:
		for iz in 13:
			var lp := Vector3(-w * 0.5 - 0.3 + ix * (w + 0.6) / 12.0, 0.0, -d * 0.5 - 0.3 + iz * (d + 0.6) / 12.0)
			var gp := body.to_global(lp)
			maxh = maxf(maxh, height_at(gp.x, gp.z))
	var floor_y := maxf(0.56, maxh - body.global_position.y + 0.22)
	# a build-time reading kept for the test chain only: a normal run must stay silent
	if OS.get_environment("LV_TEST") != "":
		print("STORE floor_y=", floor_y, " maxh=", maxh, " body_y=", body.global_position.y)
	_box(body, Vector3(w + 0.30, 0.10, d + 0.30), Vector3(0, floor_y, 0), _mat("shopfloor", Color(0.50, 0.40, 0.28)), false)
	for fz in 5:
		_box(body, Vector3(w - 0.6, 0.012, 0.03), Vector3(0, floor_y + 0.055, -d * 0.5 + 0.9 + fz * 1.1), _mat("shopline", Color(0.34, 0.26, 0.17)), false)
	# a ramp at the doorway so the step up into the shop is walkable
	var dg := body.to_global(Vector3(0, 0, d * 0.5 + 0.9))
	var door_ground := height_at(dg.x, dg.z)
	var rise: float = (floor_y + 0.05) - (door_ground - body.global_position.y)
	if rise > 0.06:
		var ramp := _box(body, Vector3(1.6, 0.08, 1.0), Vector3(0, floor_y - rise * 0.5 + 0.02, d * 0.5 + 0.45), plank, false)
		ramp.rotation_degrees.x = rad_to_deg(atan2(rise, 1.0))
	# counter along the back wall
	_box(body, Vector3(w * 0.64, 0.85, 0.55), Vector3(0, floor_y + 0.42, -d * 0.5 + 0.48), plank, true)
	_box(body, Vector3(w * 0.68, 0.08, 0.66), Vector3(0, floor_y + 0.89, -d * 0.5 + 0.48), wood, false)
	# shelves on the left wall with cans and a couple of sacks on the floor
	var sx := -w * 0.5 + 0.32
	for i in 3:
		var sy := floor_y + 0.95 + i * 0.52
		_box(body, Vector3(0.54, 0.05, d * 0.60), Vector3(sx, sy, -0.35), plank, false)
		for j in 4:
			var zz := -d * 0.20 + j * 0.42
			var can := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.075
			cm.bottom_radius = 0.075
			cm.height = 0.20
			can.mesh = cm
			can.material_override = tin if (i + j) % 2 == 0 else label
			can.position = Vector3(sx, sy + 0.13, zz)
			body.add_child(can)
	for k in 2:
		_box(body, Vector3(0.45, 0.55, 0.42), Vector3(sx + 0.1, floor_y + 0.28, 0.85 + k * 0.55), sack, false)
	# crates stacked beside the door
	_box(body, Vector3(0.62, 0.52, 0.62), Vector3(w * 0.5 - 0.85, floor_y + 0.26, d * 0.5 - 1.0), plank, true)
	_box(body, Vector3(0.52, 0.44, 0.52), Vector3(w * 0.5 - 0.95, floor_y + 0.74, d * 0.5 - 0.95), plank, false)
	# a lamp hanging over the counter, so the room is not a black box
	var lamp_z := -d * 0.5 + 1.5
	var lamp_y := h - 0.85
	_box(body, Vector3(0.03, h - lamp_y, 0.03), Vector3(0, (h + lamp_y) * 0.5, lamp_z), plank, false)
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.88, 0.62)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.80, 0.45)
	bulb_mat.emission_energy_multiplier = 1.6
	var bulb := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.11
	bm.height = 0.22
	bulb.mesh = bm
	bulb.material_override = bulb_mat
	bulb.position = Vector3(0, lamp_y, lamp_z)
	body.add_child(bulb)
	var shade := MeshInstance3D.new()
	var shm := CylinderMesh.new()
	shm.top_radius = 0.05
	shm.bottom_radius = 0.24
	shm.height = 0.18
	shade.mesh = shm
	shade.material_override = _mat("shade", Color(0.30, 0.24, 0.18), 0.9)
	shade.position = Vector3(0, lamp_y + 0.18, lamp_z)
	body.add_child(shade)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, lamp_y, lamp_z)
	glow.light_color = Color(1.0, 0.82, 0.55)
	glow.light_energy = 1.5
	glow.omni_range = 7.5
	glow.shadow_enabled = false
	body.add_child(glow)
	# a bench and a barrel along the right wall, so it is not a bare panel
	var rx := w * 0.5 - 0.55
	_box(body, Vector3(0.55, 0.07, 2.2), Vector3(rx, floor_y + 0.45, 0.2), plank, true)
	for bz in [-0.85, 0.2, 1.25]:
		_box(body, Vector3(0.10, 0.45, 0.10), Vector3(rx, floor_y + 0.22, bz), plank, false)
	_box(body, Vector3(0.42, 0.42, 0.42), Vector3(rx, floor_y + 0.66, 0.2), sack, false)
	var shop_barrel := MeshInstance3D.new()
	var bcm := CylinderMesh.new()
	bcm.top_radius = 0.26
	bcm.bottom_radius = 0.24
	bcm.height = 0.78
	shop_barrel.mesh = bcm
	shop_barrel.material_override = plank
	shop_barrel.position = Vector3(rx - 0.1, floor_y + 0.39, d * 0.5 - 1.6)
	body.add_child(shop_barrel)
	# two tins on the counter next to the flashlight
	for ti in 2:
		var tcan := MeshInstance3D.new()
		var tcm := CylinderMesh.new()
		tcm.top_radius = 0.085
		tcm.bottom_radius = 0.085
		tcm.height = 0.24
		tcan.mesh = tcm
		tcan.material_override = label if ti == 0 else tin
		tcan.position = Vector3(w * 0.16 - 0.55 - ti * 0.30, floor_y + 1.04, -d * 0.5 + 0.44 + ti * 0.06)
		body.add_child(tcan)
	# the flashlight itself, on the counter
	var torch := Area3D.new()
	torch.name = "Flashlight"
	torch.set_script(load("res://scripts/flashlight.gd"))
	torch.position = Vector3(w * 0.16, floor_y + 1.00, -d * 0.5 + 0.48)
	var tcs := CollisionShape3D.new()
	var tbs := BoxShape3D.new()
	tbs.size = Vector3(1.1, 1.2, 1.0)
	tcs.shape = tbs
	tcs.position = Vector3(0, 0.3, 0)
	torch.add_child(tcs)
	body.add_child(torch)
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = 0.26
	barrel.mesh = cyl
	barrel.material_override = _mat("torchbody", Color(0.22, 0.23, 0.25), 0.5)
	barrel.rotation_degrees.z = 90.0
	torch.add_child(barrel)
	var lens := MeshInstance3D.new()
	var lcyl := CylinderMesh.new()
	lcyl.top_radius = 0.055
	lcyl.bottom_radius = 0.05
	lcyl.height = 0.05
	lens.mesh = lcyl
	var lens_mat := StandardMaterial3D.new()
	lens_mat.albedo_color = Color(0.95, 0.93, 0.80)
	lens_mat.emission_enabled = true
	lens_mat.emission = Color(1.0, 0.95, 0.75)
	lens_mat.emission_energy_multiplier = 0.6
	lens.material_override = lens_mat
	lens.rotation_degrees.z = 90.0
	lens.position = Vector3(0.15, 0, 0)
	torch.add_child(lens)

func _dress_interior(body: StaticBody3D, w: float, d: float, h: float, wood: Material) -> void:
	var fabric := _mat("fabric", Color(0.45, 0.30, 0.26), 0.95)
	var stone := _mat("stone", Color(0.45, 0.44, 0.42))
	# bed against the back wall
	var bed := Node3D.new()
	bed.position = Vector3(-w * 0.5 + 1.0, 0, -d * 0.5 + 1.1)
	body.add_child(bed)
	# bed frame on legs, a mattress, a blanket and a pillow - it used to be one slab
	for lx in [-0.82, 0.82]:
		for lz in [-0.4, 0.4]:
			_box(bed, Vector3(0.09, 0.34, 0.09), Vector3(lx, 0.17, lz), wood, false)
	_box(bed, Vector3(1.9, 0.10, 1.0), Vector3(0, 0.39, 0), wood, false)
	_box(bed, Vector3(1.78, 0.20, 0.92), Vector3(0, 0.54, 0), _mat("linen", Color(0.80, 0.77, 0.68), 0.95), false)
	_box(bed, Vector3(1.15, 0.10, 0.96), Vector3(0.30, 0.66, 0), fabric, false)
	_box(bed, Vector3(0.5, 0.16, 0.86), Vector3(-0.62, 0.68, 0), _mat("paper", Color(0.85, 0.82, 0.72), 0.9), false)
	_box(bed, Vector3(0.10, 1.05, 1.05), Vector3(-0.92, 0.62, 0), wood, false)
	# shelf on the right wall with a few objects
	var shelf_x := w * 0.5 - 0.26
	_box(body, Vector3(0.10, 1.5, 0.10), Vector3(shelf_x, 1.1, -0.85), wood, false)
	_box(body, Vector3(0.10, 1.5, 0.10), Vector3(shelf_x, 1.1, 0.45), wood, false)
	for i in 3:
		var sy := 0.62 + i * 0.44
		_box(body, Vector3(0.34, 0.05, 1.36), Vector3(shelf_x, sy, -0.2), wood, false)
	_box(body, Vector3(0.20, 0.26, 0.18), Vector3(shelf_x, 0.78, -0.62), stone, false)
	_box(body, Vector3(0.16, 0.20, 0.22), Vector3(shelf_x, 1.22, 0.10), _mat("paper", Color(0.86, 0.82, 0.70), 0.9), false)
	_box(body, Vector3(0.14, 0.30, 0.14), Vector3(shelf_x, 1.66, -0.30), _mat("lampglow", Color(0.85, 0.70, 0.45), 0.5), false)
	# chair
	_box(body, Vector3(0.5, 0.1, 0.5), Vector3(-1.2, 0.45, 1.2), wood, false)
	_box(body, Vector3(0.5, 0.5, 0.1), Vector3(-1.2, 0.7, 1.42), wood, false)
	# rug
	_box(body, Vector3(2.4, 0.03, 1.8), Vector3(0.2, 0.12, 0.6), fabric, false)
	# wall detail: a hanging cloth and a pair of pegs with a coat
	_box(body, Vector3(0.95, 1.05, 0.04), Vector3(1.05, 1.45, -d * 0.5 + 0.06), _mat("fabric", Color(0.48, 0.34, 0.30), 0.95), false)
	_box(body, Vector3(1.05, 0.07, 0.07), Vector3(1.05, 2.0, -d * 0.5 + 0.08), wood, false)
	_box(body, Vector3(0.10, 0.12, 0.10), Vector3(-0.75, 1.55, -d * 0.5 + 0.07), wood, false)
	_box(body, Vector3(0.42, 0.85, 0.10), Vector3(-0.75, 1.06, -d * 0.5 + 0.13), _mat("fabric", Color(0.36, 0.33, 0.28), 0.95), false)
	# lantern with a real light
	var lantern := Node3D.new()
	lantern.position = Vector3(w * 0.2, 1.45, -d * 0.2)
	body.add_child(lantern)
	_box(lantern, Vector3(0.16, 0.24, 0.16), Vector3(0, 0, 0), _mat("lampglow", Color(1.0, 0.86, 0.55), 0.4), false)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.80, 0.55)
	lamp.light_energy = 1.7
	lamp.omni_range = 6.0
	lantern.add_child(lamp)
	var doorlight := OmniLight3D.new()
	doorlight.light_color = Color(1.0, 0.86, 0.66)
	doorlight.light_energy = 0.9
	doorlight.omni_range = 5.0
	doorlight.position = Vector3(0, 1.9, d * 0.5 - 1.2)
	body.add_child(doorlight)
	# a barrel and a crate by the door
	_cylinder(body, 0.32, 0.8, Vector3(w * 0.5 - 0.7, 0.4, d * 0.5 - 0.8), wood, false)
	_box(body, Vector3(0.6, 0.6, 0.6), Vector3(-w * 0.5 + 0.8, 0.3, d * 0.5 - 0.9), wood, false)

# ---------------------------------------------------------------- signal beacon (mission two)
func _build_signal() -> void:
	var steel := _mat("steel", Color(0.33, 0.34, 0.35), 0.5)
	var housing := _mat("signalhousing", Color(0.42, 0.40, 0.36), 0.7)
	var base_mat := _mat("signalbase", Color(0.58, 0.57, 0.54), 0.95)
	var beacon := Node3D.new()
	beacon.name = "SignalBeacon"
	beacon.set_script(load("res://scripts/signal_beacon.gd"))
	var y := height_at(SIGNAL_HILL.x, SIGNAL_HILL.y)
	beacon.position = Vector3(SIGNAL_HILL.x, y, SIGNAL_HILL.y)

	# concrete footing and a guyed steel mast
	_box(beacon, Vector3(2.0, 0.35, 2.0), Vector3(0, 0.15, 0), base_mat, true)
	var mast_h := 11.0
	_box(beacon, Vector3(0.26, mast_h, 0.26), Vector3(0, mast_h * 0.5, 0), steel, true)
	for i in 3:
		var by := 2.4 + 3.2 * float(i)
		for d in [-1.0, 1.0]:
			var br := _box(beacon, Vector3(1.5, 0.05, 0.05), Vector3(0, by, 0), steel, false)
			br.rotation.y = deg_to_rad(45.0 * float(d))
			br.rotation.z = deg_to_rad(18.0 * float(d))
	# a ladder up the mast, so it reads as something people climb
	for i in 7:
		_box(beacon, Vector3(0.5, 0.05, 0.05), Vector3(0, 1.4 + 1.3 * float(i), 0.22), steel, false)
	# the antenna boom: dropped at an angle since the station was abandoned
	var boom_pivot := Node3D.new()
	boom_pivot.name = "AntennaPivot"
	boom_pivot.position = Vector3(0, 8.9, 0)
	beacon.add_child(boom_pivot)
	_box(boom_pivot, Vector3(5.0, 0.11, 0.11), Vector3(2.5, 0, 0), steel, false)
	for i in 5:
		var el_len := 0.85 + float(i) * 0.18
		_box(boom_pivot, Vector3(0.06, 0.06, el_len), Vector3(0.7 + float(i) * 0.95, 0, 0), steel, false)
	# the bracket that holds the boom to the mast, so it reads as one thing
	_box(boom_pivot, Vector3(0.34, 0.34, 0.34), Vector3(0.05, 0, 0), steel, false)
	_box(boom_pivot, Vector3(0.22, 0.30, 0.22), Vector3(0.55, -0.22, 0), _mat("balun", Color(0.28, 0.28, 0.26), 0.6), false)
	# a feed line hanging off it, so it reads as the thing that carries the signal
	_box(boom_pivot, Vector3(0.04, 0.9, 0.04), Vector3(0.9, -0.45, 0), _mat("cable", Color(0.16, 0.16, 0.17), 0.8), false)
	# the boom runs across the hill, not into it: reads as a horizontal arm from the path
	boom_pivot.rotation.y = deg_to_rad(35.0)
	boom_pivot.rotation.z = deg_to_rad(-66.0)
	# the winch at the foot of the mast that brings it back up
	_box(beacon, Vector3(0.52, 0.62, 0.42), Vector3(0.95, 0.62, 0.95), housing, true)
	_box(beacon, Vector3(0.06, 0.34, 0.06), Vector3(1.24, 0.95, 0.95), steel, false)
	_box(beacon, Vector3(0.26, 0.06, 0.06), Vector3(1.36, 1.10, 0.95), steel, false)
	_box(beacon, Vector3(0.05, 0.05, 1.1), Vector3(0.95, 0.95, 0.42), _mat("cable", Color(0.16, 0.16, 0.17), 0.8), false)
	var crank := Area3D.new()
	crank.name = "AntennaCrank"
	crank.set_script(load("res://scripts/antenna_crank.gd"))
	crank.position = Vector3(0.95, 1.0, 0.95)
	var ccs := CollisionShape3D.new()
	var cbs := BoxShape3D.new()
	cbs.size = Vector3(1.7, 1.7, 1.7)
	ccs.shape = cbs
	crank.add_child(ccs)
	beacon.add_child(crank)

	# lamp housing at the top, with a bulb and a real light
	var top := mast_h + 0.55
	_box(beacon, Vector3(0.85, 0.55, 0.85), Vector3(0, top, 0), housing, false)
	_box(beacon, Vector3(1.15, 0.10, 1.15), Vector3(0, top + 0.34, 0), steel, false)
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(0.85, 0.16, 0.10)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(0.95, 0.18, 0.10)
	bulb_mat.emission_energy_multiplier = 1.1
	var bulb := MeshInstance3D.new()
	bulb.name = "Bulb"
	var sph := SphereMesh.new()
	sph.radius = 0.42
	sph.height = 0.84
	sph.radial_segments = 12
	sph.rings = 6
	bulb.mesh = sph
	bulb.material_override = bulb_mat
	bulb.position = Vector3(0, top + 0.78, 0)
	bulb.visible = false
	beacon.add_child(bulb)
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, top + 0.78, 0)
	lamp.light_color = Color(1.0, 0.36, 0.24)
	lamp.light_energy = 0.0
	lamp.omni_range = 34.0
	lamp.visible = false
	beacon.add_child(lamp)
	# the hum itself, heard from far off across the valley
	var hum := AudioStreamPlayer3D.new()
	hum.name = "Hum"
	if ResourceLoader.exists("res://audio/signal_hum.wav"):
		var stream: AudioStream = load("res://audio/signal_hum.wav")
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = stream.data.size() / 2
		hum.stream = stream
	hum.volume_db = 3.0
	hum.unit_size = 26.0
	hum.max_distance = 160.0
	hum.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	beacon.add_child(hum)
	# the shed at the foot of the mast: a real little room you can walk into
	var shed := _mat("shedwall", Color(0.46, 0.45, 0.42), 0.95)
	var shed_floor := _mat("shedfloor", Color(0.38, 0.37, 0.34), 0.95)
	var shed_roof := _mat("shedroof", Color(0.30, 0.31, 0.32), 0.7)
	var wood2 := _mat("wood", Color(0.30, 0.22, 0.15))
	var cx := -4.8
	var cz := 1.6
	var sw := 6.4
	var sd := 5.0
	var sh := 2.9
	var t := 0.25
	var door_w := 1.4
	_box(beacon, Vector3(sw + 0.4, 0.16, sd + 0.4), Vector3(cx, 0.08, cz), shed_floor, true)
	_box(beacon, Vector3(sw + 0.6, 0.18, sd + 0.6), Vector3(cx, sh + 0.09, cz), shed_roof, true)
	_box(beacon, Vector3(sw, sh, t), Vector3(cx, sh * 0.5, cz - sd * 0.5), shed, true)
	_box(beacon, Vector3(t, sh, sd), Vector3(cx - sw * 0.5, sh * 0.5, cz), shed, true)
	_box(beacon, Vector3(t, sh, sd), Vector3(cx + sw * 0.5, sh * 0.5, cz), shed, true)
	var side_w := (sw - door_w) * 0.5
	_box(beacon, Vector3(side_w, sh, t), Vector3(cx - (door_w * 0.5 + side_w * 0.5), sh * 0.5, cz + sd * 0.5), shed, true)
	_box(beacon, Vector3(side_w, sh, t), Vector3(cx + (door_w * 0.5 + side_w * 0.5), sh * 0.5, cz + sd * 0.5), shed, true)
	_box(beacon, Vector3(door_w, sh - 2.1, t), Vector3(cx, 2.1 + (sh - 2.1) * 0.5, cz + sd * 0.5), shed, true)
	var pivot := Node3D.new()
	pivot.name = "ShedDoorPivot"
	pivot.position = Vector3(cx - door_w * 0.5, 0.16, cz + sd * 0.5)
	beacon.add_child(pivot)
	# the door is boards, not a black slab: planks, two battens, a brace, a handle and hinges
	var plank_a := _mat("plank_a", Color(0.33, 0.28, 0.22), 0.95)
	var plank_b := _mat("plank_b", Color(0.28, 0.24, 0.19), 0.95)
	var plank_c := _mat("plank_c", Color(0.36, 0.31, 0.24), 0.95)
	var pw := door_w / 4.0
	for i in 4:
		var pm: StandardMaterial3D = [plank_a, plank_b, plank_c, plank_b][i]
		_box(pivot, Vector3(pw - 0.012, 2.05, 0.09), Vector3(pw * (float(i) + 0.5), 1.02, 0.0), pm, false)
	_box(pivot, Vector3(door_w - 0.06, 0.11, 0.11), Vector3(door_w * 0.5, 0.45, 0.05), plank_a, false)
	_box(pivot, Vector3(door_w - 0.06, 0.11, 0.11), Vector3(door_w * 0.5, 1.62, 0.05), plank_a, false)
	var brace := _box(pivot, Vector3(door_w - 0.08, 0.10, 0.10), Vector3(door_w * 0.5, 1.02, 0.055), plank_c, false)
	brace.rotation.z = 0.42
	# handle and two hinges
	_box(pivot, Vector3(0.10, 0.05, 0.16), Vector3(door_w - 0.16, 1.02, 0.13), steel, false)
	_box(pivot, Vector3(0.05, 0.22, 0.06), Vector3(0.03, 1.62, 0.06), steel, false)
	_box(pivot, Vector3(0.05, 0.22, 0.06), Vector3(0.03, 0.42, 0.06), steel, false)
	_box(beacon, Vector3(0.10, 0.10, 0.05), Vector3(cx + door_w * 0.5 - 0.18, 0.98, cz + sd * 0.5 + 0.07), steel, false)
	var sdoor := Area3D.new()
	sdoor.name = "ShedDoor"
	sdoor.set_script(load("res://scripts/door.gd"))
	sdoor.position = Vector3(0, 1.0, 0)
	var scs := CollisionShape3D.new()
	var sbs := BoxShape3D.new()
	sbs.size = Vector3(1.5, 2.2, 1.4)
	scs.shape = sbs
	sdoor.add_child(scs)
	pivot.add_child(sdoor)
	sdoor.set("pivot", pivot)
	# inside: the transmitter that makes the noise at night
	_box(beacon, Vector3(1.3, 0.95, 0.85), Vector3(cx - 0.9, 0.64, cz - 0.9), _mat("generator", Color(0.26, 0.28, 0.26), 0.6), true)
	_box(beacon, Vector3(0.34, 0.22, 0.02), Vector3(cx - 0.9, 0.78, cz - 0.46), _mat("dial", Color(0.85, 0.72, 0.35), 0.5), false)
	_box(beacon, Vector3(0.10, 0.10, 0.03), Vector3(cx - 0.9, 1.02, cz - 0.46), _mat("dialred", Color(0.9, 0.20, 0.15), 0.4), false)
	var hum2 := AudioStreamPlayer3D.new()
	hum2.name = "ShedHum"
	if ResourceLoader.exists("res://audio/signal_hum.wav"):
		var st2: AudioStream = load("res://audio/signal_hum.wav")
		if st2 is AudioStreamWAV:
			st2.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st2.loop_begin = 0
			st2.loop_end = st2.data.size() / 2
		hum2.stream = st2
	hum2.position = Vector3(cx - 0.9, 0.8, cz - 0.9)
	hum2.volume_db = 1.0
	hum2.unit_size = 6.0
	hum2.max_distance = 26.0
	hum2.pitch_scale = 1.35
	beacon.add_child(hum2)
	# a bench with the paper on it
	_box(beacon, Vector3(1.6, 0.08, 0.7), Vector3(cx + 1.3, 0.62, cz - 1.1), wood2, true)
	_box(beacon, Vector3(0.09, 0.55, 0.09), Vector3(cx + 0.6, 0.32, cz - 1.1), wood2, false)
	_box(beacon, Vector3(0.09, 0.55, 0.09), Vector3(cx + 2.0, 0.32, cz - 1.1), wood2, false)
	var paper_mat := _mat("paper", Color(0.80, 0.78, 0.72), 0.95)
	var sheet := _box(beacon, Vector3(0.30, 0.006, 0.42), Vector3(cx + 1.35, 0.665, cz - 1.05), paper_mat, false)
	sheet.rotation.y = 0.16
	var sheet2 := _box(beacon, Vector3(0.28, 0.005, 0.40), Vector3(cx + 1.42, 0.672, cz - 1.12), paper_mat, false)
	sheet2.rotation.y = -0.22
	_cylinder(beacon, 0.055, 0.10, Vector3(cx + 1.72, 0.71, cz - 0.88), _mat("tin", Color(0.55, 0.53, 0.48), 0.5), false)
	var snote := Area3D.new()
	snote.name = "ShedNote"
	snote.set_script(load("res://scripts/shed_note.gd"))
	snote.position = Vector3(cx + 1.35, 0.75, cz - 1.05)
	var ncs := CollisionShape3D.new()
	var nbs := BoxShape3D.new()
	nbs.size = Vector3(1.2, 1.2, 1.2)
	ncs.shape = nbs
	snote.add_child(ncs)
	beacon.add_child(snote)
	# one bulb on the ceiling so the room is readable
	_box(beacon, Vector3(0.16, 0.10, 0.16), Vector3(cx, sh - 0.25, cz), _mat("bulb", Color(1.0, 0.90, 0.65), 0.4), false)
	var inlight := OmniLight3D.new()
	inlight.position = Vector3(cx, sh - 0.3, cz)
	inlight.light_color = Color(1.0, 0.86, 0.62)
	inlight.light_energy = 2.2
	inlight.omni_range = 8.0
	beacon.add_child(inlight)
	# the room has walls now, so they get things on them: a shelf of tins, a pegboard
	# with tools, a gauge, a crate and a stool - it read as an empty box before
	var shelf_mat := _mat("shelfm", Color(0.34, 0.26, 0.18), 0.9)
	var tin_mat := _mat("tin2", Color(0.52, 0.51, 0.46), 0.5)
	var steel_mat := _mat("steel2", Color(0.55, 0.56, 0.58), 0.4)
	var steel3 := _mat("steel3", Color(0.42, 0.40, 0.36), 0.5)
	var wallx := cx - sw * 0.5 + 0.16
	_box(beacon, Vector3(0.30, 0.05, 1.9), Vector3(wallx, 1.55, cz + 0.3), shelf_mat, false)
	_box(beacon, Vector3(0.30, 0.05, 1.9), Vector3(wallx, 1.05, cz + 0.3), shelf_mat, false)
	for k in 3:
		_cylinder(beacon, 0.06, 0.16, Vector3(wallx, 1.65, cz - 0.35 + float(k) * 0.5), tin_mat, false)
		_cylinder(beacon, 0.05, 0.14, Vector3(wallx + 0.02, 1.15, cz - 0.2 + float(k) * 0.55), tin_mat, false)
	var pegz := cz - sd * 0.5 + 0.16
	_box(beacon, Vector3(1.9, 1.0, 0.05), Vector3(cx + 0.5, 1.62, pegz), shelf_mat, false)
	_box(beacon, Vector3(0.05, 0.52, 0.05), Vector3(cx - 0.1, 1.58, pegz + 0.05), steel_mat, false)
	_box(beacon, Vector3(0.26, 0.11, 0.04), Vector3(cx - 0.1, 1.88, pegz + 0.05), steel_mat, false)
	_box(beacon, Vector3(0.06, 0.46, 0.05), Vector3(cx + 0.55, 1.56, pegz + 0.05), steel3, false)
	_box(beacon, Vector3(0.34, 0.07, 0.05), Vector3(cx + 1.10, 1.70, pegz + 0.05), steel3, false)
	_box(beacon, Vector3(0.20, 0.20, 0.06), Vector3(cx + 1.45, 1.10, pegz + 0.05), tin_mat, false)
	_box(beacon, Vector3(0.06, 0.02, 0.02), Vector3(cx + 1.45, 1.10, pegz + 0.10), _mat("needle", Color(0.85, 0.25, 0.20), 0.4), false)
	# a crate in the corner and a stool by the bench
	_box(beacon, Vector3(0.62, 0.60, 0.62), Vector3(cx + sw * 0.5 - 0.55, 0.46, cz + sd * 0.5 - 0.6), shelf_mat, true)
	_box(beacon, Vector3(0.40, 0.06, 0.40), Vector3(cx + 2.2, 0.55, cz - 0.1), shelf_mat, true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(beacon, Vector3(0.05, 0.5, 0.05), Vector3(cx + 2.2 + sx * 0.15, 0.28, cz - 0.1 + sz * 0.15), shelf_mat, false)
	# a coiled cable hanging by the door
	for c in 4:
		_box(beacon, Vector3(0.30, 0.03, 0.03), Vector3(cx + sw * 0.5 - 0.2, 1.9 - float(c) * 0.07, cz + sd * 0.5 - 0.5), steel3, false)
	add_child(beacon)

func _build_farms() -> void:
	var soil := _mat("soil", Color(0.34, 0.25, 0.17), 1.0)
	var crop := _mat("crop", Color(0.42, 0.55, 0.24), 0.9)
	var fence := _mat("fence", Color(0.36, 0.28, 0.18), 0.95)
	for plot in [Vector3(-30.0, 0, 8.0), Vector3(-28.0, 0, -2.0), Vector3(10.0, 0, -16.0)]:
		var p := StaticBody3D.new()
		p.name = "Farm"
		add_child(p)
		var base := height_at(plot.x, plot.z)
		# the soil and the crops follow the ground instead of floating on a flat slab
		for gx in 3:
			for gz in 2:
				var lx := -3.0 + gx * 3.0
				var lz := -1.5 + gz * 3.0
				var h := height_at(plot.x + lx, plot.z + lz)
				_box(p, Vector3(3.0, 0.14, 3.0), Vector3(lx, h - base + 0.05, lz), soil, false)
		for i in 7:
			var lx2 := -3.6 + i * 1.2
			var h2 := height_at(plot.x + lx2, plot.z)
			_box(p, Vector3(0.5, 0.35, 5.0), Vector3(lx2, h2 - base + 0.28, 0), crop, false)
		for i in 8:
			var lx3 := -4.6 + i * 1.3
			var h3 := height_at(plot.x + lx3, plot.z + 3.1)
			_box(p, Vector3(0.1, 0.9, 0.1), Vector3(lx3, h3 - base + 0.45, 3.1), fence, false)
		p.position = Vector3(plot.x, base, plot.z)

func _merged_cluster(offsets: Array, squash := 0.85, segs := 12, rings := 7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for o in offsets:
		var sm := SphereMesh.new()
		sm.radius = o[0]
		sm.height = o[0] * 2.0
		sm.radial_segments = segs
		sm.rings = rings
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sm.get_mesh_arrays())
		var xf := Transform3D(Basis().scaled(Vector3(1.0, squash, 1.0)), o[1])
		for si in mesh.get_surface_count():
			st.append_from(mesh, si, xf)
	return st.commit()

func _merged_cones(sections: Array, segs := 10) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sec in sections:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = sec[0]
		cm.height = sec[1]
		cm.radial_segments = segs
		cm.rings = 1
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cm.get_mesh_arrays())
		var xf := Transform3D(Basis(), sec[2])
		for si in mesh.get_surface_count():
			st.append_from(mesh, si, xf)
	return st.commit()

func _seat_crown(mesh: ArrayMesh, bottom := 3.25) -> ArrayMesh:
	# the crown has to swallow the top of the trunk: with the old local offsets the
	# lowest foliage blob sat at 2.1 while the trunk top reached 3.13, so a pale
	# trunk end stuck out of the foliage on every conifer on the hill.
	var aabb := mesh.get_aabb()
	var shift := bottom - aabb.position.y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for si in mesh.get_surface_count():
		st.append_from(mesh, si, Transform3D(Basis(), Vector3(0, shift, 0)))
	return st.commit()

const LOD_DIST := 55.0

func _canopy_variants(low := false) -> Array:
	var variants := []
	var cs := 6 if low else 12
	var cr := 4 if low else 7
	var ks := 5 if low else 10
	# broadleaf crowns: fewer, larger blobs, squashed so they read as foliage, not balls
	# crowns are clusters of many small blobs, not one big ball: a few large spheres read
	# as a beach ball on a stick at any distance
	variants.append(_seat_crown(_merged_cluster([
		[1.55, Vector3(0, 3.7, 0)], [1.15, Vector3(1.30, 3.1, 0.40)], [1.10, Vector3(-1.20, 3.2, -0.45)],
		[0.95, Vector3(0.20, 4.6, 1.05)], [0.80, Vector3(-0.55, 4.3, 0.95)], [0.72, Vector3(0.95, 4.4, -0.75)],
		[0.62, Vector3(-1.35, 4.0, 0.60)], [0.55, Vector3(1.55, 3.9, -0.30)]], 0.74, cs, cr)))
	variants.append(_seat_crown(_merged_cluster([
		[1.30, Vector3(0, 3.5, 0)], [1.05, Vector3(0.70, 4.3, 0.30)], [0.95, Vector3(-0.60, 4.1, -0.40)],
		[0.85, Vector3(0.10, 5.2, 0.20)], [0.70, Vector3(0.95, 3.6, -0.55)], [0.62, Vector3(-1.05, 3.5, 0.35)],
		[0.55, Vector3(0.35, 5.7, -0.25)]], 0.80, cs, cr)))
	variants.append(_seat_crown(_merged_cluster([
		[1.45, Vector3(0, 3.2, 0)], [1.20, Vector3(1.55, 2.9, 0.20)], [1.10, Vector3(-1.45, 3.0, -0.30)],
		[0.80, Vector3(0.30, 4.1, 1.05)], [0.70, Vector3(-0.80, 3.9, 0.85)], [0.60, Vector3(1.20, 3.9, -0.85)],
		[0.55, Vector3(-0.35, 4.5, -0.90)]], 0.72, cs, cr)))
	# conifers: three stacked cones read as a party hat. A fir is 6-7 overlapping skirts
	# that step in as they climb, each one a little off-centre, so the silhouette has a
	# ragged edge instead of two straight lines.
	variants.append(_seat_crown(_merged_cones([
		[1.78, 1.95, Vector3(0.02, 2.80, -0.01)], [1.62, 1.85, Vector3(-0.04, 3.66, 0.03)],
		[1.44, 1.75, Vector3(0.05, 4.50, 0.02)], [1.22, 1.62, Vector3(-0.03, 5.34, -0.05)],
		[0.96, 1.46, Vector3(0.04, 6.14, 0.04)], [0.70, 1.30, Vector3(-0.02, 6.94, 0.01)],
		[0.42, 1.16, Vector3(0.01, 7.72, -0.02)]], ks)))
	variants.append(_seat_crown(_merged_cones([
		[1.92, 1.72, Vector3(-0.03, 2.72, 0.02)], [1.70, 1.70, Vector3(0.04, 3.52, -0.03)],
		[1.44, 1.66, Vector3(-0.02, 4.30, 0.04)], [1.14, 1.58, Vector3(0.03, 5.08, -0.02)],
		[0.82, 1.44, Vector3(-0.04, 5.84, 0.03)], [0.46, 1.30, Vector3(0.02, 6.58, 0.01)]], ks)))
	variants.append(_seat_crown(_merged_cones([
		[2.15, 2.10, Vector3(0.03, 2.60, -0.03)], [1.82, 1.95, Vector3(-0.05, 3.55, 0.04)],
		[1.44, 1.80, Vector3(0.04, 4.46, 0.02)], [1.02, 1.62, Vector3(-0.02, 5.32, -0.04)],
		[0.56, 1.42, Vector3(0.02, 6.12, 0.03)]], ks)))
	return variants

var tree_spots: Array[Vector3] = []

func _build_forest() -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.21
	trunk_mesh.bottom_radius = 0.40
	trunk_mesh.height = 4.2
	trunk_mesh.radial_segments = 8

	var trunks := MultiMeshInstance3D.new()
	var mm_t := MultiMesh.new()
	mm_t.transform_format = MultiMesh.TRANSFORM_3D
	mm_t.mesh = trunk_mesh
	var transforms: Array[Transform3D] = []
	var _trunk_xf: Array[Transform3D] = []
	var tries := 0
	while transforms.size() < 240 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-WORLD_HALF + 6.0, WORLD_HALF - 6.0)
		var z := rng.randf_range(-WORLD_HALF + 6.0, WORLD_HALF - 6.0)
		if Vector2(x - VILLAGE_CENTER.x, z - VILLAGE_CENTER.z).length() < 26.0:
			continue
		if absf(x - RIVER_X) < 8.0:
			continue
		# nothing grows on the station hill or across the road up to it
		if Vector2(x + 6.0, z + 54.0).length() < 24.0:
			continue
		# no tree inside a building either
		if is_inside_building(x, z, 2.0):
			continue
		# nothing grows in the eastern gateway or right behind it: a trunk came up
		# through the middle of the arch and split the gate scene in half
		if Vector2(x - 28.0, z + 70.0).length() < 9.0:
			continue
		# nothing stands in the middle of the north road
		if Vector2(x - NORTH_RELAY.x, z - NORTH_RELAY.z).length() < 12.0:
			continue
		# nothing grows inside or on top of the relay hut
		if Vector2(x - NORTH_RELAY.x, z - NORTH_RELAY.z).length() < 7.0:
			continue
		# and the top of the far hill stays clear, so the beacon is seen from below
		if Vector2(x - SIGNAL_HILL.x, z - SIGNAL_HILL.y).length() < 15.0:
			continue
		if absf(x + 6.0) < 6.0 and z < -28.0 and z > -46.0:
			continue
		if x < VILLAGE_CENTER.x + 4.0 and z < VILLAGE_CENTER.z - 2.0 and x > VILLAGE_CENTER.x - 40.0 and z > VILLAGE_CENTER.z - 40.0 and absf(x - (VILLAGE_CENTER.x - 18.0)) < 7.0:
			continue
		# the rendered terrain is a coarse triangle mesh: height_at() is the smooth
		# function and sits up to a metre above/below it on the hillside, which left
		# the trunks hanging in the air with their shadows on the ground below.
		var y := _road_ground(x, z) - 0.45
		if y < -0.5:
			continue
		var s := rng.randf_range(0.85, 1.65)
		var sy := s * rng.randf_range(0.92, 1.25)
		# trunks stand straight up; only the crown scale varies
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)) \
			* Basis().scaled(Vector3(s * rng.randf_range(0.88, 1.12), sy, s * rng.randf_range(0.88, 1.12)))
		transforms.append(Transform3D(b, Vector3(x, y, z)))
		tree_spots.append(Vector3(x, y, z))
		if OS.has_environment("LV_TREEPROBE"):
			var dh := Vector2(x - NORTH_RELAY.x, z - NORTH_RELAY.z).length()
			if dh < 24.0:
				var ddoor := Vector2(x + 20.2, z + 67.2).length()
				print("TREEPROBE x=%.2f z=%.2f to_hut=%.2f to_door=%.2f scale=%.2f" % [x, z, dh, ddoor, s])
			var dcam := Vector2(x + 16.0, z + 62.0).length()
			if dcam < 14.0:
				print("TREECAM x=%.2f z=%.2f to_cam=%.2f scale=%.2f" % [x, z, dcam, s])
		# trunks get their own, much milder scale: reusing the crown scale turned the
		# biggest trees into 1.5 m wide bark pillars with no visible canopy
		var trunk_b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(0.85 + s * 0.12, sy * 0.92, 0.85 + s * 0.12))
		_trunk_xf.append(Transform3D(trunk_b, Vector3(x, y + 2.1 * sy * 0.92, z)))
	mm_t.instance_count = transforms.size()
	for i in transforms.size():
		mm_t.set_instance_transform(i, _trunk_xf[i])
	trunks.multimesh = mm_t
	trunks.material_override = _mat("bark", Color(0.26, 0.19, 0.13))
	trunks.name = "TreeTrunks"
	add_child(trunks)

	# the same crown at two tessellations: the blobs stay where they are and keep their
	# colour, only the sphere segments drop. Trees beyond LOD_DIST use the coarse one, so
	# the silhouette and the species are unchanged and nothing pops at a fixed distance
	var canopies := _canopy_variants()
	var canopies_lo := _canopy_variants(true)
	var leaf_mat := _mat("leaf", Color(0.20, 0.34, 0.18), 0.95)
	for pass_i in 2:
		var set_mesh: Array = canopies if pass_i == 0 else canopies_lo
		for v in set_mesh.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = set_mesh[v]
			mm.use_colors = true
			var mine: Array[Transform3D] = []
			for i in transforms.size():
				if i % canopies.size() != v:
					continue
				var far := Vector2(transforms[i].origin.x - VILLAGE_CENTER.x, transforms[i].origin.z - VILLAGE_CENTER.z).length() >= LOD_DIST
				if far == (pass_i == 1):
					mine.append(transforms[i])
			if mine.is_empty():
				continue
			mm.instance_count = mine.size()
			for i in mine.size():
				mm.set_instance_color(i, Color(1, 1, 1).lerp(Color(0.74, 0.88, 0.70), rng.randf()))
				mm.set_instance_transform(i, mine[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "TreeCanopy%d%s" % [v, "" if pass_i == 0 else "Lo"]
			mmi.multimesh = mm
			mmi.material_override = leaf_mat
			add_child(mmi)

func _build_bushes() -> void:
	var bush_mesh := _merged_cluster([
		[0.75, Vector3(0, 0.5, 0)], [0.6, Vector3(0.6, 0.4, 0.2)], [0.55, Vector3(-0.55, 0.45, -0.25)]], 0.9)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bush_mesh
	mm.use_colors = true
	var spots: Array[Transform3D] = []
	var tries := 0
	while spots.size() < 120 and tries < 1500:
		tries += 1
		var x := rng.randf_range(VILLAGE_CENTER.x - 34.0, VILLAGE_CENTER.x + 34.0)
		var z := rng.randf_range(VILLAGE_CENTER.z - 34.0, VILLAGE_CENTER.z + 34.0)
		if absf(x - RIVER_X) < 6.0:
			continue
		# keep the road and the house doorways clear so you can always walk in
		if absf(x - VILLAGE_CENTER.x) < 5.0:
			continue
		if Vector2(x + 16.0, z - 7.0).length() < 4.5:
			continue
		var s := rng.randf_range(0.45, 1.0)
		if is_inside_building(x, z, 1.0) or _on_station_ground(x, z):
			continue
		# the camp clearing stays open, and the rest sit in the ground, not on it
		if Vector2(x - CAMP_PT.x, z - CAMP_PT.y).length() < 7.5:
			continue
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s * 0.85, s))
		spots.append(Transform3D(b, Vector3(x, height_at(x, z) - 0.18, z)))
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_color(i, Color(1, 1, 1).lerp(Color(0.70, 0.85, 0.62), rng.randf()))
		mm.set_instance_transform(i, spots[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Bushes"
	mmi.multimesh = mm
	mmi.material_override = _mat("leaf", Color(0.20, 0.34, 0.18), 0.95)
	add_child(mmi)

func _build_forest_leg() -> void:
	# the fade was in the vertex colours all along, but the plain dirt material
	# ignored vertex alpha and had no transparency: the edge could never blend
	var dirt: StandardMaterial3D = (_mat("dirt", Color(0.78, 0.70, 0.60)) as StandardMaterial3D).duplicate()
	dirt.albedo_color = Color(0.56, 0.45, 0.32)
	dirt.vertex_color_use_as_albedo = true
	dirt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dirt.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wood := _mat("wood", Color(0.30, 0.22, 0.15))
	var canvas := _mat("plaster", Color(0.42, 0.38, 0.31), 0.98)
	var camp := Vector3(VILLAGE_CENTER.x - 34.0, 0.0, VILLAGE_CENTER.z - 32.0)
	# the path out of the village and into the trees
	var points := [Vector3(VILLAGE_CENTER.x, 0.0, VILLAGE_CENTER.z - 4.0),
		Vector3(VILLAGE_CENTER.x - 8.0, 0.0, VILLAGE_CENTER.z - 13.0),
		Vector3(VILLAGE_CENTER.x - 18.0, 0.0, VILLAGE_CENTER.z - 20.0),
		Vector3(camp.x + 9.0, 0.0, camp.z + 11.0),
		Vector3(camp.x + 4.6, 0.0, camp.z + 6.6)]
	_path_mesh(points, 3.0, dirt, "ForestPath")
	_camp_clearing(camp, dirt)
	# camp: tent, fire ring, log seats, crates
	# the tent is a canvas shell built from two slanted roof slabs, a back gable and two front
	# flaps: the gap between the flaps is a doorway you walk through, not a painted opening
	var tent := StaticBody3D.new()
	tent.name = "Tent"
	tent.position = camp + Vector3(2.5, 0, -2.0)
	tent.rotation_degrees.y = 28.0
	add_child(tent)
	var cloth := _mat("tentcloth", Color(0.54, 0.47, 0.35), 0.96)
	var cloth_dark := _mat("tentcloth_shade", Color(0.44, 0.38, 0.28), 0.97)
	var floor_mat := _mat("tentfloor", Color(0.24, 0.19, 0.14), 0.97)
	for sgn in [-1.0, 1.0]:
		var slab := _box(tent, Vector3(2.32, 0.05, 2.55), Vector3(sgn * 0.76, 0.85, -0.05), cloth, true)
		slab.rotation_degrees.z = -sgn * 48.6
		slab.name = "TentRoof"
	# back gable: a triangular wall, so the tent is closed at the far end
	var back := MeshInstance3D.new()
	var bp := PrismMesh.new()
	bp.size = Vector3(3.0, 1.7, 0.10)
	back.mesh = bp
	back.material_override = cloth_dark
	back.position = Vector3(0, 0.85, -1.32)
	back.name = "TentBack"
	_box(tent, Vector3(0.10, 0.10, 2.62), Vector3(0, 1.625, -0.05), _mat("tentridge", Color(0.30, 0.25, 0.19), 0.95), false)
	tent.add_child(back)
	# floor and the two front flaps that leave a doorway between them
	_box(tent, Vector3(2.8, 0.06, 2.5), Vector3(0, 0.03, -0.05), floor_mat, true)
	# the door is held open by two thin canvas ties, not by two boards standing beside the tent
	for sgn2 in [-1.0, 1.0]:
		var tie := _box(tent, Vector3(0.07, 0.40, 0.05), Vector3(sgn2 * 0.80, 0.30, 0.92), cloth_dark, false)
		tie.rotation_degrees.y = sgn2 * 12.0
		tie.name = "TentTie"
	# what is inside: a low bedroll, a small crate, and a lamp under the ridge
	_box(tent, Vector3(0.76, 0.11, 1.7), Vector3(-0.78, 0.10, 0.15), _mat("bedroll", Color(0.32, 0.24, 0.19), 0.96), false)
	_box(tent, Vector3(0.42, 0.30, 0.34), Vector3(0.80, 0.18, -0.85), wood, false)
	var tl := OmniLight3D.new()
	tl.name = "TentLamp"
	tl.light_color = Color(1.0, 0.78, 0.45)
	tl.light_energy = 1.7
	tl.omni_range = 3.4
	tl.position = Vector3(0, 1.25, 0.05)
	tent.add_child(tl)
	# guy ropes out to pegs
	var rope_mat := _mat("rope", Color(0.55, 0.46, 0.32), 0.95)
	# guy ropes: anchored at the ridge and staked out on the ground. The old pair was a
	# 1.5 m stick hung at x=+-0.825 and tilted in z, so it never touched the tent and read
	# as a pole standing in the grass beside it.
	for sx in [-1.0, 1.0]:
		var top := Vector3(0.0, 1.66, 0.30)
		var foot := Vector3(sx * 1.50, 0.04, 1.05)
		var rope_len := top.distance_to(foot)
		var g := _box(tent, Vector3(0.03, 0.03, rope_len), (top + foot) * 0.5, rope_mat, false)
		g.basis = Basis.looking_at((foot - top).normalized(), Vector3.UP)
		_box(tent, Vector3(0.06, 0.22, 0.06), foot + Vector3(0, 0.06, 0), wood, false)
	# ridge pole and a rolled blanket at the entrance
	_box(tent, Vector3(1.6, 0.22, 0.5), Vector3(0, 0.11, 1.35), canvas, false)
	# fire ring
	var fire := Node3D.new()
	fire.position = camp
	fire.set_script(load("res://scripts/fire_flicker.gd"))
	add_child(fire)
	for i in 9:
		var a := TAU * float(i) / 9.0
		var stone := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.32
		sm.height = 0.42
		stone.mesh = sm
		stone.material_override = _mat("rock", Color(0.42, 0.41, 0.39))
		stone.position = Vector3(cos(a) * 1.05, 0.16, sin(a) * 1.05)
		fire.add_child(stone)
	# the fire is not one triangle: several flames, two colours, different heights,
	# leaning a little so the shape keeps moving as you walk round it
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(0.95, 0.38, 0.08)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.45, 0.10)
	flame_mat.emission_energy_multiplier = 1.15
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.78, 0.26)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.80, 0.34)
	core_mat.emission_energy_multiplier = 1.6
	var flames := [
		[0.36, 1.33, Vector3(0.0, 0.0, 0.0), 0.0, false],
		[0.27, 0.98, Vector3(0.48, 0.0, 0.28), 0.5, false],
		[0.25, 0.81, Vector3(-0.45, 0.0, -0.25), -0.6, false],
		[0.21, 0.64, Vector3(0.14, 0.0, -0.48), 1.1, false],
		[0.18, 0.62, Vector3(-0.20, 0.0, 0.42), -1.2, false],
		[0.20, 0.73, Vector3(0.03, 0.0, 0.03), 0.2, true],
		[0.14, 0.48, Vector3(-0.28, 0.0, 0.14), -0.4, true],
	]
	var flame_i := 0
	for f in flames:
		var fl := MeshInstance3D.new()
		fl.name = "Flame%d" % flame_i
		flame_i += 1
		var fm := CylinderMesh.new()
		fm.top_radius = 0.01
		fm.bottom_radius = float(f[0])
		fm.height = float(f[1])
		fm.radial_segments = 6
		fl.mesh = fm
		fl.material_override = core_mat if bool(f[4]) else flame_mat
		fl.position = Vector3(f[2].x, float(f[1]) * 0.5 + 0.16, f[2].z)
		fl.rotation.z = float(f[3]) * 0.18
		fl.rotation.x = float(f[3]) * 0.10
		fire.add_child(fl)
	var ember := MeshInstance3D.new()
	ember.name = "Ember"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.30
	cm.bottom_radius = 0.52
	cm.height = 0.24
	ember.mesh = cm
	ember.material_override = _mat("ember", Color(0.95, 0.42, 0.12), 0.5)
	ember.position = Vector3(0, 0.12, 0)
	fire.add_child(ember)
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.55, 0.22)
	light.light_energy = 3.8
	light.omni_range = 4.8
	light.omni_attenuation = 1.5
	light.shadow_enabled = true
	light.position = Vector3(0, 0.85, 0)
	fire.add_child(light)
	# a second, lower light so the ground right round the ring picks up the glow
	var glow2 := OmniLight3D.new()
	glow2.name = "FireGlow"
	glow2.light_color = Color(1.0, 0.45, 0.16)
	glow2.light_energy = 1.5
	glow2.omni_range = 2.8
	glow2.position = Vector3(0, 0.25, 0)
	fire.add_child(glow2)
	# the fire you hear: positional, dies off past the clearing
	if ResourceLoader.exists("res://audio/fire_loop.wav"):
		var fire_snd := AudioStreamPlayer3D.new()
		fire_snd.name = "FireSound"
		var fs: AudioStream = load("res://audio/fire_loop.wav")
		if fs is AudioStreamWAV:
			var fw := fs as AudioStreamWAV
			fw.loop_mode = AudioStreamWAV.LOOP_FORWARD
			fw.loop_begin = 0
			fw.loop_end = int(fw.get_length() * fw.mix_rate)
		fire_snd.stream = fs
		fire_snd.bus = "Ambient"
		fire_snd.volume_db = -5.0
		fire_snd.unit_size = 6.0
		fire_snd.max_distance = 26.0
		fire_snd.position = Vector3(0, 0.5, 0)
		fire.add_child(fire_snd)
		fire_snd.play()
	for i in 2:
		_box(fire, Vector3(0.35, 0.35, 1.4), Vector3(-1.4 + i * 2.8, 0.18, 0.4), wood, false)
	# camp props: woodpile, pot on the fire, a pack
	for i in 5:
		_box(fire, Vector3(0.9, 0.16, 0.16), Vector3(0.2, 0.1 + i * 0.16, 1.5), wood, false)
	var pot := MeshInstance3D.new()
	var pm2 := CylinderMesh.new()
	pm2.top_radius = 0.22
	pm2.bottom_radius = 0.18
	pm2.height = 0.26
	pot.mesh = pm2
	pot.material_override = _mat("stone", Color(0.35, 0.34, 0.33))
	pot.position = Vector3(0, 0.36, 0)
	fire.add_child(pot)
	_box(fire, Vector3(0.42, 0.34, 0.22), Vector3(-1.9, 0.17, -0.6), canvas, false)
	var fuse := Area3D.new()
	fuse.name = "FireUse"
	fuse.set_script(load("res://scripts/camp_fire_use.gd"))
	fuse.position = Vector3(0, 0.45, 0)
	var fcs := CollisionShape3D.new()
	var fbs := BoxShape3D.new()
	fbs.size = Vector3(2.6, 1.3, 2.6)
	fcs.shape = fbs
	fuse.add_child(fcs)
	fire.add_child(fuse)

	_densify_forest(camp, points)

	# the notebook on a crate
	var crate := Area3D.new()
	crate.name = "CampCrate"
	crate.set_script(load("res://scripts/camp_crate.gd"))
	crate.position = camp + Vector3(-1.8, 0, 1.6)
	add_child(crate)
	_box(crate, Vector3(0.9, 0.7, 0.7), Vector3(0, 0.35, 0), wood, false)
	var ccs := CollisionShape3D.new()
	var cbs := BoxShape3D.new()
	cbs.size = Vector3(1.3, 1.2, 1.3)
	ccs.shape = cbs
	ccs.position = Vector3(0, 0.5, 0)
	crate.add_child(ccs)
	var hinge := Node3D.new()
	hinge.name = "Lid"
	hinge.position = Vector3(0, 0.70, -0.35)
	crate.add_child(hinge)
	_box(hinge, Vector3(0.94, 0.07, 0.74), Vector3(0, 0.035, 0.35), wood, false)
	var book := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.28, 0.06, 0.2)
	book.mesh = bm
	book.material_override = _mat("paper", Color(0.86, 0.80, 0.62), 0.9)
	book.position = crate.position + Vector3(0, 0.73, 0)
	book.rotation_degrees.y = 18.0
	add_child(book)
	var note := Area3D.new()
	note.name = "CampNote"
	note.set_script(load("res://scripts/camp_note.gd"))
	note.position = crate.position + Vector3(0, 0.9, 0)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.4, 1.0, 1.4)
	cs.shape = bs
	note.add_child(cs)
	add_child(note)

	# the old radio: on a plank table beside the tent
	var rtable := StaticBody3D.new()
	rtable.name = "RadioTable"
	rtable.position = camp + Vector3(4.6, 0.0, 1.2)
	rtable.position.y = height_at(rtable.position.x, rtable.position.z)
	add_child(rtable)
	_box(rtable, Vector3(0.95, 0.06, 0.62), Vector3(0, 0.72, 0), wood, true)
	for lx in [-1.0, 1.0]:
		for lz in [-1.0, 1.0]:
			_box(rtable, Vector3(0.07, 0.72, 0.07), Vector3(lx * 0.38, 0.36, lz * 0.22), wood, false)
	var stool := MeshInstance3D.new()
	var stm := BoxMesh.new()
	stm.size = Vector3(0.36, 0.05, 0.36)
	stool.mesh = stm
	stool.material_override = wood
	stool.position = Vector3(-0.78, 0.45, 0.15)
	rtable.add_child(stool)
	var radio := Area3D.new()
	radio.name = "CampRadio"
	radio.set_script(load("res://scripts/camp_radio.gd"))
	radio.position = Vector3(0, 0.75, 0)
	rtable.add_child(radio)
	var rcs := CollisionShape3D.new()
	var rbs := BoxShape3D.new()
	rbs.size = Vector3(1.1, 1.1, 1.1)
	rcs.shape = rbs
	radio.add_child(rcs)
	_radio_prop(radio, Vector3.ZERO, 0.32)

	# a leaning sign on the old road, between the village and the camp
	var sx := camp.x + 10.5
	var sz := camp.z + 13.5
	var sy := height_at(sx, sz)
	var sign_post := StaticBody3D.new()
	sign_post.name = "RoadSign"
	sign_post.position = Vector3(sx, sy, sz)
	sign_post.rotation_degrees.y = -34.0
	add_child(sign_post)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.14, 1.85, 0.14)
	post.mesh = pm
	post.material_override = wood
	post.position = Vector3(0, 0.92, 0)
	post.rotation_degrees.z = 5.0
	sign_post.add_child(post)
	var board := MeshInstance3D.new()
	var bm2 := BoxMesh.new()
	bm2.size = Vector3(1.15, 0.36, 0.07)
	board.mesh = bm2
	board.material_override = _mat("board", Color(0.44, 0.34, 0.22), 0.95)
	board.position = Vector3(0.06, 1.62, 0.03)
	board.rotation_degrees.z = 5.0
	sign_post.add_child(board)
	# carved lines so it reads as writing from a distance
	var carve := _mat("carve", Color(0.24, 0.18, 0.11), 0.95)
	for i in 3:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.86 - i * 0.16, 0.035, 0.02)
		line.mesh = lm
		line.material_override = carve
		line.position = Vector3(0.06, 1.71 - i * 0.09, 0.075)
		line.rotation_degrees.z = 5.0
		sign_post.add_child(line)
	var sign_note := Area3D.new()
	sign_note.name = "RoadSignRead"
	sign_note.set_script(load("res://scripts/road_sign.gd"))
	sign_note.position = Vector3(sx, sy, sz)
	var scs := CollisionShape3D.new()
	var sbs := BoxShape3D.new()
	sbs.size = Vector3(1.9, 2.0, 1.9)
	scs.shape = sbs
	scs.position = Vector3(0, 1.0, 0)
	sign_note.add_child(scs)
	add_child(sign_note)

func _densify_forest(camp: Vector3, path: Array) -> void:
	# the far forest leg is a mass on the horizon: same species and colour, coarse mesh
	var canopies := _canopy_variants(true)
	var leaf := _mat("leaf", Color(0.20, 0.34, 0.18), 0.95)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.15
	trunk_mesh.bottom_radius = 0.29
	trunk_mesh.height = 4.2
	trunk_mesh.radial_segments = 8
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.mesh = trunk_mesh
	var by_variant := []
	for _v in canopies.size():
		by_variant.append([])
	var trunk_xf: Array[Transform3D] = []
	var spots: Array[Vector3] = []
	var tries := 0
	while spots.size() < 130 and tries < 4000:
		tries += 1
		var ang := rng.randf_range(0, TAU)
		var rad := sqrt(rng.randf()) * 34.0
		var x := camp.x + cos(ang) * rad
		var z := camp.z + sin(ang) * rad
		if Vector2(x - camp.x, z - camp.z).length() < 7.0:
			continue
		var on_path := false
		for pt in path:
			if Vector2(x - pt.x, z - pt.z).length() < 3.2:
				on_path = true
				break
		if on_path:
			continue
		# the camp's dense belt used to run right up to the north relay hut: a trunk
		# stood 0.65 m from the capture camera and 6.09 m from the hut door, and it
		# covered the hut in the chapter-eleven frame
		if is_inside_building(x, z, 2.0):
			continue
		if Vector2(x + 20.2, z + 67.2).length() < 7.0:
			continue
		if Vector2(x - NORTH_RELAY.x, z - NORTH_RELAY.z).length() < 9.0:
			continue
		var seg_a := Vector2(-6.0, -54.0)
		var seg_b := Vector2(-20.2, -67.2)
		var ab := seg_b - seg_a
		var tt := clampf((Vector2(x, z) - seg_a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if (Vector2(x, z) - (seg_a + ab * tt)).length() < 4.0:
			continue
		var y := _road_ground(x, z) - 0.45
		if y < -0.5:
			continue
		var s := rng.randf_range(0.8, 1.55)
		var sy := s * rng.randf_range(0.9, 1.25)
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)) \
			* Basis().scaled(Vector3(s * rng.randf_range(0.88, 1.12), sy, s * rng.randf_range(0.88, 1.12)))
		spots.append(Vector3(x, y, z))
		if OS.has_environment("LV_TREEPROBE"):
			var dc2 := Vector2(x + 16.0, z + 62.0).length()
			if dc2 < 20.0:
				print("DENSECAM x=%.2f z=%.2f to_cam=%.2f to_door=%.2f scale=%.2f" % [x, z, dc2, Vector2(x + 20.2, z + 67.2).length(), s])
		var trunk_b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(0.85 + s * 0.12, sy * 0.92, 0.85 + s * 0.12))
		trunk_xf.append(Transform3D(trunk_b, Vector3(x, y + 2.1 * sy * 0.92, z)))
		by_variant[rng.randi_range(0, canopies.size() - 1)].append(Transform3D(b, Vector3(x, y, z)))
	trunks.instance_count = trunk_xf.size()
	for i in trunk_xf.size():
		trunks.set_instance_transform(i, trunk_xf[i])
	var tmi := MultiMeshInstance3D.new()
	tmi.name = "ForestTrunks"
	tmi.multimesh = trunks
	tmi.material_override = _mat("bark", Color(0.26, 0.19, 0.13))
	add_child(tmi)
	for v in canopies.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = canopies[v]
		mm.use_colors = true
		mm.instance_count = by_variant[v].size()
		for i in by_variant[v].size():
			mm.set_instance_color(i, Color(1, 1, 1).lerp(Color(0.76, 0.90, 0.72), rng.randf()))
			mm.set_instance_transform(i, by_variant[v][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "ForestCanopy%d" % v
		mmi.multimesh = mm
		leaf.vertex_color_use_as_albedo = true
		mmi.material_override = leaf
		add_child(mmi)
	# low undergrowth between the trees
	var bush := SphereMesh.new()
	bush.radius = 0.6
	bush.height = 0.7
	bush.radial_segments = 8
	bush.rings = 5
	var ub := MultiMesh.new()
	ub.transform_format = MultiMesh.TRANSFORM_3D
	ub.mesh = bush
	var ub_xf: Array[Transform3D] = []
	tries = 0
	while ub_xf.size() < 180 and tries < 3000:
		tries += 1
		var ang2 := rng.randf_range(0, TAU)
		var rad2 := sqrt(rng.randf()) * 36.0
		var x2 := camp.x + cos(ang2) * rad2
		var z2 := camp.z + sin(ang2) * rad2
		if Vector2(x2 - camp.x, z2 - camp.z).length() < 8.0:
			continue
		var near_path := false
		for pt in path:
			if Vector2(x2 - pt.x, z2 - pt.z).length() < 3.4:
				near_path = true
				break
		if near_path:
			continue
		var y2 := _road_ground(x2, z2) - 0.25
		if y2 < 0.2:
			continue
		var s2 := rng.randf_range(0.32, 0.62)
		if _on_station_ground(x2, z2):
			continue
		if Vector2(x2 - CAMP_PT.x, z2 - CAMP_PT.y).length() < 7.5:
			continue
		ub_xf.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s2, s2 * 0.8, s2)), Vector3(x2, y2 - 0.06, z2)))
	ub.instance_count = ub_xf.size()
	for i in ub_xf.size():
		ub.set_instance_transform(i, ub_xf[i])
	var ubi := MultiMeshInstance3D.new()
	ubi.name = "ForestUndergrowth"
	ubi.multimesh = ub
	ubi.material_override = _mat("leaf2", Color(0.24, 0.38, 0.20), 0.95)
	add_child(ubi)

func _build_grass() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.82, 0.36)
	quad.center_offset = Vector3(0, 0.25, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/tex/grasscard/clump.png")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# BILLBOARD_ENABLED tilts the card with the camera, so grass lay down when the
	# camera looked down. FIXED_Y keeps the blades upright and only yaws them.
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.roughness = 0.9
	mat.albedo_color = Color(0.66, 0.73, 0.55)
	mat.vertex_color_use_as_albedo = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.use_colors = true
	var spots: Array[Transform3D] = []
	var tries := 0
	while spots.size() < 2600 and tries < 12000:
		tries += 1
		var x := rng.randf_range(VILLAGE_CENTER.x - 30.0, VILLAGE_CENTER.x + 34.0)
		var z := rng.randf_range(VILLAGE_CENTER.z - 28.0, VILLAGE_CENTER.z + 42.0)
		var s2 := rng.randf_range(0.45, 1.25)
		if is_inside_building(x, z, 0.6) or _on_station_ground(x, z):
			continue
		# keep the clumps off the NPCs: billboarded blades drew straight over Elias's
		# legs because the clump sat between him and the camera
		if Vector2(x - 1.5, z - 12.5).length() < 2.6 or Vector2(x - 9.0, z - 12.5).length() < 2.6:
			continue
		var lean := Basis(Vector3(rng.randf_range(-0.14, 0.14), 0, rng.randf_range(-0.14, 0.14)).normalized(), rng.randf_range(0.0, 0.12))
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)) * lean * Basis.from_scale(Vector3(s2 * rng.randf_range(0.8, 1.25), s2 * rng.randf_range(0.8, 1.3), s2))
		spots.append(Transform3D(b, Vector3(x, height_at(x, z), z)))
	# the ground around the relay hut, which the village box never reached
	var north_tries := 0
	var north_added := 0
	while north_added < 260 and north_tries < 2000:
		north_tries += 1
		var nx := rng.randf_range(NORTH_RELAY.x - 20.0, NORTH_RELAY.x + 20.0)
		var nz := rng.randf_range(NORTH_RELAY.z - 6.0, NORTH_RELAY.z + 16.0)
		if is_inside_building(nx, nz, 0.6):
			continue
		if Vector2(nx - NORTH_RELAY.x, nz - NORTH_RELAY.z).length() < 4.4:
			continue
		var ns := rng.randf_range(0.55, 1.0)
		var nlean := Basis(Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)).normalized(), rng.randf_range(0.0, 0.1))
		var nb := Basis(Vector3.UP, rng.randf_range(0, TAU)) * nlean * Basis.from_scale(Vector3(ns * rng.randf_range(0.85, 1.2), ns * rng.randf_range(0.85, 1.25), ns))
		spots.append(Transform3D(nb, Vector3(nx, _road_ground(nx, nz), nz)))
		north_added += 1
	mm.instance_count = spots.size()
	for i in spots.size():
		var pick := rng.randf()
		var tint := Color(0.72, 0.80, 0.58)
		if pick < 0.34:
			tint = Color(0.50, 0.60, 0.38)   # deep green, in the shade of the bank
		elif pick < 0.68:
			tint = Color(0.68, 0.72, 0.48)   # olive
		elif pick < 0.88:
			tint = Color(0.84, 0.78, 0.52)   # dry stalks
		else:
			tint = Color(0.58, 0.64, 0.42)
		mm.set_instance_color(i, tint)
		mm.set_instance_transform(i, spots[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GrassClumps"
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)

func _build_rocks() -> void:
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.2
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rock_mesh
	var xf: Array[Transform3D] = []
	for i in 90:
		var x := rng.randf_range(-WORLD_HALF + 4.0, WORLD_HALF - 4.0)
		var z := rng.randf_range(-WORLD_HALF + 4.0, WORLD_HALF - 4.0)
		if Vector2(x - VILLAGE_CENTER.x, z - VILLAGE_CENTER.z).length() < 24.0:
			continue
		if _on_station_ground(x, z) or is_inside_building(x, z, 1.0):
			continue
		var s := rng.randf_range(0.35, 1.1)
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s * 0.7, s))
		xf.append(Transform3D(b, Vector3(x, _road_ground(x, z) - 0.15, z)))
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var rocks := MultiMeshInstance3D.new()
	rocks.name = "Rocks"
	rocks.multimesh = mm
	rocks.material_override = _mat("rock", Color(0.42, 0.41, 0.39), 1.0)
	add_child(rocks)

func _radio_prop(parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	# a small wooden case with a metal face, a dial, knobs, a speaker grille and an antenna
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var case_mat := _mat("radiocase", Color(0.28, 0.22, 0.16), 0.9)
	var face_mat := _mat("radioface", Color(0.20, 0.20, 0.21), 0.6)
	var dial_mat := _mat("radiodial", Color(0.86, 0.74, 0.38), 0.5)
	var grille_mat := _mat("grille", Color(0.42, 0.36, 0.28), 0.85)
	var metal2 := _mat("radiometal", Color(0.58, 0.58, 0.55), 0.45)
	_box(root, Vector3(0.46, 0.26, 0.24), Vector3(0, 0.13, 0), case_mat, false)
	_box(root, Vector3(0.42, 0.20, 0.02), Vector3(0, 0.13, 0.125), face_mat, false)
	_box(root, Vector3(0.15, 0.055, 0.012), Vector3(-0.10, 0.19, 0.138), dial_mat, false)
	_box(root, Vector3(0.012, 0.035, 0.014), Vector3(-0.13, 0.19, 0.145), _mat("needle2", Color(0.85, 0.22, 0.18), 0.4), false)
	for k in 3:
		_box(root, Vector3(0.035, 0.035, 0.02), Vector3(0.12, 0.205 - float(k) * 0.06, 0.138), metal2, false)
	for k in 4:
		_box(root, Vector3(0.15, 0.012, 0.01), Vector3(-0.05, 0.085 - float(k) * 0.03, 0.138), grille_mat, false)
	_box(root, Vector3(0.24, 0.03, 0.03), Vector3(0, 0.28, 0), metal2, false)
	_box(root, Vector3(0.012, 0.32, 0.012), Vector3(-0.15, 0.44, 0), metal2, false)
	return root

func _camp_clearing(center: Vector3, mat: Material) -> void:
	# a trodden patch round the fire, about 8-9 m across, with a wobbly edge and a
	# real alpha fade into the grass instead of a cut-out polygon
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 56
	var radii: Array[float] = []
	var phases := [0.0, 1.7, 3.1, 4.6, 5.5]
	for i in segs + 1:
		var a := TAU * float(i) / float(segs)
		var wob := 0.0
		for k in phases.size():
			wob += sin(a * float(2 + k) + float(phases[k])) * (0.85 / (1.0 + float(k)))
		radii.append(4.7 + wob * 0.7)
	var rings := [[0.0, 1.0], [0.55, 1.0], [0.82, 0.5], [1.0, 0.0]]
	var pts: Array = []
	for r in rings.size():
		var row: Array[Vector3] = []
		for i in segs + 1:
			var a := TAU * float(i) / float(segs)
			var rr: float = radii[i] * float(rings[r][0])
			var x := center.x + cos(a) * rr
			var z := center.z + sin(a) * rr
			row.append(Vector3(x, _road_ground(x, z) + 0.045, z))
		pts.append(row)
	var base := Color(1, 1, 1)
	for r in rings.size() - 1:
		var cA := base
		var cB := base
		cA.a = float(rings[r][1])
		cB.a = float(rings[r + 1][1])
		for i in segs:
			var a1: Vector3 = pts[r][i]
			var a2: Vector3 = pts[r][i + 1]
			var b1: Vector3 = pts[r + 1][i]
			var b2: Vector3 = pts[r + 1][i + 1]
			_road_tri(st, a1, b1, b2, cA, cB, cB)
			_road_tri(st, a1, b2, a2, cA, cB, cA)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "CampClearing"
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

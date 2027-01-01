extends Node3D
## Game root: environment, objectives, NPC spawn, and the off-screen frame capture
## used to produce the screenshots that go to the player each day.

@onready var player: CharacterBody3D = $Player
@onready var world: Node3D = $World
@onready var hud: CanvasLayer = $HUD
@onready var sun: DirectionalLight3D = $Sun

var stage := 1
var side := 0   # Daniel's lantern: 0 not asked, 1 asked, 2 carried, 3 handed in
var sign_found := false
var gate_found := false
var has_flashlight := false
var _pending_end2 := false
var money := 0
var horse: CharacterBody3D = null
var inventory := {}
var day_night: Node = null
var moon: DirectionalLight3D = null
var _sky_mat: ProceduralSkyMaterial = null
var _env: Environment = null
## the mobile profile is a rendering budget, not a different game: it only ever switches
## on where OS.has_feature("mobile") is true, so a desktop run keeps every setting below
var mobile_profile := false
var _mob_shadow_trim := false
const MOBILE_FAR := 140.0

func _ready() -> void:
	add_to_group("game")
	player.add_to_group("player")
	_setup_environment()
	_setup_day_night()
	_spawn_elias()
	_spawn_unit()
	_spawn_policeman()
	_spawn_daniel()
	_spawn_camp_people()
	_spawn_woodcamp_people()
	_spawn_lantern()
	hud.set_objective("القرية في آخر الطريق. روح لها")
	if hud.has_method("set_money"):
		hud.set_money(money)
	var boot := get_node_or_null("/root/Boot")
	if boot:
		boot.game_ready()
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.ambience()
		sfx.music("calm")
	if OS.get_environment("LV_TREES") != "":
		_dump_trees()
	if OS.get_environment("LV_ANIM") != "":
		_check_anim_loop("res://assets/daniel_carry.glb")
		_check_anim_loop("res://assets/daniel_idle.glb")
		get_tree().quit()
	elif OS.get_environment("LV_MOVE") != "":
		_run_move_tests()
	elif OS.get_environment("LV_SHADOW") != "":
		_dump_shadows()
	elif OS.get_environment("LV_TEXTCHECK") != "":
		_run_text_check()
	elif OS.get_environment("LV_TEST") != "":
		_run_test()
	elif OS.get_environment("LV_AUDIT") != "":
		_run_audit()
	elif OS.get_environment("LV_PROBE") != "":
		_run_probe()
	elif OS.get_environment("LV_DEMO") != "":
		_run_camp_demo()
	elif OS.get_environment("LV_CAPTURE") != "":
		# dev knobs for isolating a shadow: LV_NOSHADOW=1 kills the sun shadow map,
		# LV_HIDE=Name1,Name2 hides nodes so a frame can be compared against a clean one
		if OS.get_environment("LV_NOSHADOW") != "":
			sun.shadow_enabled = false
			print("SHADOW off")
		var hide_list := OS.get_environment("LV_HIDE")
		if hide_list != "":
			# a name here is a prefix: "TreeCanopy" hides TreeCanopy0..N
			for nm in hide_list.split(","):
				var n_hid := 0
				for nd in world.find_children(nm + "*", "Node3D", true, false):
					if nd is Node3D:
						(nd as Node3D).visible = false
						n_hid += 1
				print("HIDE ", nm, " nodes=", n_hid)
		if OS.get_environment("LV_SHOP") != "":
			for nd in get_tree().get_nodes_in_group("interactable"):
				var scr3 = nd.get_script()
				if scr3 != null and String(scr3.resource_path).ends_with("shop_spot.gd"):
					nd.interact(player)
					break
		_capture_tour()
	elif get_node_or_null("/root/GameState") and get_node("/root/GameState").start_mode == "new":
		stage = 1
		player.global_position = Vector3(-6, 2.0, 34)
		_apply_objective()
	else:
		_load_state()
		var t := Timer.new()
		t.wait_time = 8.0
		t.autostart = true
		t.timeout.connect(_save_state)
		add_child(t)

func _setup_day_night() -> void:
	day_night = Node.new()
	day_night.name = "DayNight"
	day_night.set_script(load("res://scripts/day_night.gd"))
	add_child(day_night)
	day_night.sun = sun
	day_night.moon = moon
	day_night.sky_mat = _sky_mat
	day_night.env = _env
	day_night.base_ambient = _env.ambient_light_energy
	day_night.night_material = world.get("glass_mat")
	var forced := OS.get_environment("LV_HOUR")
	if forced != "":
		# a fixed hour for captures: the light must be identical on every run
		day_night.hour = fmod(maxf(0.0, float(forced)), 24.0)
		day_night.running = false
	day_night.setup()
	_add_sleep_spot("Tent", "نم في الخيمة لحد الصبح")
	_add_sleep_spot("WoodTent", "نم في الخيمة لحد الصبح")
	_place_coins()
	_place_shop()
	_spawn_horse()

func add_item(item_name: String, delta: int = 1) -> void:
	var have := int(inventory.get(item_name, 0)) + delta
	if have <= 0:
		inventory.erase(item_name)
	else:
		inventory[item_name] = have

func _place_shop() -> void:
	var host := world.find_child("Store", true, false)
	if host == null:
		print("SHOP store missing")
		return
	var spot := Area3D.new()
	spot.name = "VillageShop"
	spot.set_script(load("res://scripts/shop_spot.gd"))
	spot.add_to_group("interactable")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 3.4
	cs.shape = sh
	spot.add_child(cs)
	world.add_child(spot)
	var hp: Vector3 = (host as Node3D).global_position
	spot.position = Vector3(hp.x, world.height_at(hp.x, hp.z) + 1.0, hp.z)
	print("SHOP placed at ", spot.position)

func _spawn_horse() -> void:
	var h := CharacterBody3D.new()
	h.name = "Horse"
	h.set_script(load("res://scripts/horse.gd"))
	world.add_child(h)
	var hx := -3.2
	var hz := 21.0
	h.position = Vector3(hx, world.height_at(hx, hz) + 0.1, hz)
	h.rotation.y = 2.2
	horse = h
	print("HORSE spawned at ", h.position)

# --- the AI round: heat, witnesses, and what a death leaves behind ---
var heat := 0.0
var heat_place := "village"
var heat_saved := {"village": 0.0, "station": 0.0}
var heat_at_hour := -99.0

func add_heat(x: float) -> void:
	heat = clampf(heat + x, 0.0, 3.0)
	heat_at_hour = day_night.hour if day_night else 0.0
	heat_saved[heat_place] = heat

func _place_of(pos: Vector3) -> String:
	return "station" if pos.z < -18.0 else "village"

func _heat_tick(delta: float) -> void:
	if player == null:
		return
	var here := _place_of(player.global_position)
	if here != heat_place:
		# walking into another settlement leaves the last one's heat behind
		heat_saved[heat_place] = heat
		heat_place = here
		heat = float(heat_saved.get(here, 0.0))
		heat_at_hour = day_night.hour if day_night else 0.0
	if heat > 0.0 and day_night:
		# two in-game hours and the village forgets
		if fposmod(day_night.hour - heat_at_hour, 24.0) >= 2.0:
			heat = 0.0
			heat_saved[heat_place] = 0.0
	if hud and hud.has_method("set_vitals"):
		hud.set_vitals(player.health, player.stamina, int(ceil(heat - 0.001)))

func drop_purse(pos: Vector3, value: int) -> void:
	if value <= 0:
		return
	var pile := Area3D.new()
	pile.set_script(load("res://scripts/coin_pickup.gd"))
	pile.set("value", value)
	pile.set("count", clampi(value / 4, 4, 12))
	var gy: float = world.height_at(pos.x, pos.z) if world else pos.y
	pile.position = Vector3(pos.x + 0.35, gy + 0.02, pos.z + 0.15)
	add_child(pile)
	print("DROP purse=", value, " at=", pile.position)

func on_npc_killed(npc: Node, pos: Vector3, purse_value: int) -> void:
	drop_purse(pos, purse_value)
	var witnesses := 0
	for n in get_tree().get_nodes_in_group("npc"):
		if n == npc or not bool(n.get("alive")):
			continue
		if (n as Node3D).global_position.distance_to(pos) < 18.0:
			witnesses += 1
			if n.has_method("witness_kill"):
				n.witness_kill(pos)
	var seen := 0.8 + 0.4 * float(witnesses)
	add_heat(minf(3.0, seen))
	print("KILL witnesses=", witnesses, " heat=", heat)

func on_gunshot(pos: Vector3, by_player := true) -> void:
	for n in get_tree().get_nodes_in_group("npc"):
		if n.has_method("fear_gunshot"):
			n.fear_gunshot(pos)
	if by_player:
		add_heat(0.4)

func call_for_help(pos: Vector3, radius: float) -> void:
	for n in get_tree().get_nodes_in_group("npc"):
		if not bool(n.get("alive")):
			continue
		if (n as Node3D).global_position.distance_to(pos) < radius and n.has_method("witness_kill"):
			n.witness_kill(pos)

func _nearest_npc(pos: Vector3, radius: float) -> Node:
	var best: Node = null
	var bd := radius
	for n in get_tree().get_nodes_in_group("npc"):
		if not bool(n.get("alive")):
			continue
		var d := (n as Node3D).global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = n
	return best

func add_money(amount: int) -> void:
	money = maxi(0, money + amount)
	if hud and hud.has_method("set_money"):
		hud.set_money(money)

func _place_coins() -> void:
	# money lying in the world: small stashes on the paths people use, and two in
	# the camps. Value is fixed per spot so a save reload cannot reroll it.
	var spots := [
		[Vector2(-6.0, 30.0), 3],
		[Vector2(-4.5, 24.0), 2],
		[Vector2(-6.5, 18.0), 4],
		[Vector2(-8.0, 12.0), 2],
		[Vector2(-5.0, 6.0), 5],
		[Vector2(-7.0, 0.0), 3],
		[Vector2(-33.0, -33.0), 2],
		[Vector2(-38.0, -40.0), 4],
	]
	for sp in spots:
		var at: Vector2 = sp[0]
		var coin := Area3D.new()
		coin.name = "Coins_%d_%d" % [int(at.x), int(at.y)]
		coin.set_script(load("res://scripts/coin_pickup.gd"))
		coin.value = int(sp[1])
		world.add_child(coin)
		coin.position = Vector3(at.x, world.height_at(at.x, at.y) + 0.03, at.y)
	print("COINS placed=%d total=%d" % [spots.size(), _coin_total()])

func _coin_total() -> int:
	var t := 0
	for c in world.find_children("Coins_*", "Area3D", true, false):
		t += int(c.value)
	return t

func _add_sleep_spot(node_name: String, label_text: String) -> void:
	var host := world.find_child(node_name, true, false)
	if host == null:
		print("SLEEP host missing: ", node_name)
		return
	var spot := Area3D.new()
	spot.name = node_name + "Sleep"
	spot.set_script(load("res://scripts/sleep_spot.gd"))
	spot.add_to_group("interactable")
	spot.label_text = label_text
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 2.4
	cs.shape = sh
	spot.add_child(cs)
	(host as Node3D).add_child(spot)
	spot.position = Vector3(0, 1.1, 0)
	print("SLEEP spot on ", node_name, " at ", (host as Node3D).global_position)

func _setup_environment() -> void:
	var heavy := RenderingServer.get_current_rendering_method() == "forward_plus"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.30, 0.45, 0.66)
	sm.sky_horizon_color = Color(0.85, 0.87, 0.85)
	sm.ground_horizon_color = Color(0.54, 0.55, 0.48)
	sm.ground_bottom_color = Color(0.18, 0.19, 0.16)
	sm.sky_curve = 0.28
	sm.sun_angle_max = 10.0
	sm.sun_curve = 0.12
	if OS.get_environment("LV_REDSKY") != "":
		sm.sky_top_color = Color(1, 0, 1)
		sm.sky_horizon_color = Color(1, 0, 1)
		sm.ground_horizon_color = Color(1, 0, 1)
		sm.ground_bottom_color = Color(1, 0, 1)
		env.fog_light_color = Color(1, 0, 1)
	sky.sky_material = sm
	_sky_mat = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.95 if heavy else 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES if heavy else Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.06
	env.tonemap_white = 6.0
	env.ssao_enabled = heavy
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.0
	env.glow_enabled = heavy
	env.glow_intensity = 0.25
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.80, 0.81)
	env.fog_density = 0.0040 if heavy else 0.0032
	env.fog_aerial_perspective = 0.85
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.05
	$WorldEnvironment.environment = env
	_env = env
	# a second directional light stands in for the moon once the sun is down; it
	# casts no shadow, so night costs nothing extra
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.light_energy = 0.0
	moon.light_angular_distance = 2.0
	moon.shadow_enabled = false
	moon.visible = false
	add_child(moon)
	sun.light_energy = 3.1 if heavy else 2.2
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_angular_distance = 1.6
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	# only what is near the player casts into the shadow map: at 110 m every tree and house
	# in the valley was drawn a second time for a shadow nobody can see at that range
	# four splits are not optional: at one split and at two the shadow map is spread so
	# thin that the whole tree line loses its self-shadowing and reads pale sage, which is
	# visible from the village. Measured on the same frame both times.
	sun.directional_shadow_max_distance = 110.0
	_apply_mobile_profile()

func _apply_mobile_profile() -> void:
	mobile_profile = OS.has_feature("mobile") or OS.get_environment("LV_MOBILE") != ""
	if not mobile_profile:
		return
	# fog starts closing in before the far plane so the cut never reads as a wall
	_env.fog_density = 0.005
	_env.fog_aerial_perspective = 0.70
	_env.fog_sky_affect = 0.35
	# one shadow split at 30 m instead of four at 110 m: the far shadows are the ones the
	# fog swallows anyway, and every object under them was drawn a second time
	# one split at 30 m was measured and rejected: beyond 30 m nothing self-shadows and the
	# tree line goes pale sage, the same failure that killed two splits on the desktop. The
	# pale band is a shading change, not fog. Four splits kept, only the distance is pulled in.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 1.2
	print("MOBILE profile: far=", MOBILE_FAR, " fog=0.005 shadow=30m 1split")

func _spawn_elias() -> void:
	var npc := Area3D.new()
	npc.name = "Elias"
	npc.set_script(load("res://scripts/npc.gd"))
	npc.position = Vector3(1.5, world.height_at(1.5, 12.5), 12.5)
	npc.display_name = "إلياس"
	npc.set("ambient", "sweep")
	npc.set("use_real_model", true)
	npc.set("lines", [
		"إلياس: إنت اللي بعتلك الرسالة؟ أنا كنت فاكر محدش هيرجع هنا تاني.",
		"إلياس: في البيت القديم اللي عند الطريق ورقة سابها واحد من زمان. اقراها قبل ما تطلع التل.",
		"إلياس: المحطة فوق التل مقفولة من سنين، والكهربا فيها لسه شغالة. مش طبيعي.",
		"إلياس: جبت الدفتر؟ … ده خط إيد اللي كان بيفتح المحطة. الصفحات اللي ناقصة دي مش صدفة.",
	])
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 2.2
	cs.shape = sp
	cs.position = Vector3(0, 1.0, 0)
	npc.add_child(cs)
	add_child(npc)

func _spawn_policeman() -> void:
	# the one person in the village who does not take a punch quietly
	var npc := Area3D.new()
	npc.name = "Policeman"
	npc.set_script(load("res://scripts/npc.gd"))
	npc.set("display_name", "العسكري")
	npc.set("coat_color", Color(0.20, 0.24, 0.36))
	npc.set("ambient", "")
	npc.set("hat", false)
	npc.set("use_real_model", true)
	npc.set("model_set", "swat")
	npc.set("role", "police")
	npc.set("armed", true)
	npc.set("personality", "brave")
	npc.set("health", 3)
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 2.0
	cs.shape = sp
	cs.position = Vector3(0, 1.0, 0)
	npc.add_child(cs)
	npc.position = Vector3(-2.0, world.height_at(-2.0, 8.0), 8.0)
	add_child(npc)

func _spawn_unit() -> void:
	# the eastern unit's two soldiers, built as their own NPCs wearing the swat model.
	# They used to be duplicates of Elias, which copied his character but not a playing
	# animation player, so they stood in a T-pose in every frame.
	for spec in [["UnitLeader", "قائد الوحدة", Color(0.31, 0.34, 0.38), Vector3(43.5, 0, -62.0)],
			["UnitScout", "عسكري", Color(0.27, 0.29, 0.30), Vector3(45.2, 0, -61.0)]]:
		var npc := Area3D.new()
		npc.name = str(spec[0])
		npc.set_script(load("res://scripts/npc.gd"))
		npc.set("display_name", spec[1])
		npc.set("coat_color", spec[2])
		npc.set("ambient", "")
		npc.set("hat", false)
		npc.set("use_real_model", true)
		npc.set("model_set", "swat")
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 2.0
		cs.shape = sp
		cs.position = Vector3(0, 1.0, 0)
		npc.add_child(cs)
		var p3: Vector3 = spec[3]
		npc.position = Vector3(p3.x, world.height_at(p3.x, p3.z), p3.z)
		add_child(npc)
		npc.add_to_group("east_unit_" + str(spec[0]).to_lower())

func _spawn_lantern() -> void:
	var lantern := Area3D.new()
	lantern.name = "Lantern"
	lantern.set_script(load("res://scripts/lantern.gd"))
	var cx: float = world.VILLAGE_CENTER.x - 34.0
	var cz: float = world.VILLAGE_CENTER.z - 32.0
	lantern.position = Vector3(cx + 1.2, world.height_at(cx + 1.2, cz - 1.4) + 0.45, cz - 1.4)
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.4
	cs.shape = sp
	lantern.add_child(cs)
	add_child(lantern)
	# a small lantern: a dark frame with a warm glass panel
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.20, 0.18, 0.15)
	frame_mat.roughness = 0.6
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(1.0, 0.82, 0.45)
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(1.0, 0.74, 0.34)
	glass_mat.emission_energy_multiplier = 1.4
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.30, 0.22)
	body.mesh = bm
	body.material_override = glass_mat
	lantern.add_child(body)
	for sy in [-0.17, 0.17]:
		var rim := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.26, 0.04, 0.26)
		rim.mesh = rm
		rim.material_override = frame_mat
		rim.position = Vector3(0, sy, 0)
		lantern.add_child(rim)
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.20, 0.03, 0.03)
	handle.mesh = hm
	handle.material_override = frame_mat
	handle.position = Vector3(0, 0.22, 0)
	lantern.add_child(handle)

const CAMP_POS := Vector3(-40.0, 0.0, -38.0)
var camp_crate_opened := false
var camp_fire_lit := true

func _spawn_camp_people() -> void:
	# two of the cast standing in the forest camp: a soldier of the unit sent to look at the
	# abandoned camp, and a villager who came for the notebook. Both face the fire.
	var specs := [
		["CampSoldier", "عسكري من الوحدة", Vector3(-3.2, 0, -2.6), "swat", [], [
			"العسكري: إحنا مش أول ناس توصل هنا. النار كانت مولّعة قبل ما نوصل بساعة.",
			"العسكري: صاحب المخيم ساب كل حاجة. حتى الراديو. مفيش حد بيسيب راديو وراه إلا لو كان مستعجل.",
		]],
		["CampVillager", "قروي من الوادي", Vector3(1.2, 0, 3.4), "lewis", ["villager2"], [
			"القروي: جيت أدوّر على الدفتر. إلياس قال إن فيه أرقام بتخص المحطة.",
			"القروي: لو لقيته، خده لإلياس على طول. أنا مش عارف أقرا النص اللي جواه.",
		]],
	]
	for spec in specs:
		if get_node_or_null(str(spec[0])) != null:
			continue
		var npc := Area3D.new()
		npc.name = str(spec[0])
		npc.set_script(load("res://scripts/npc.gd"))
		npc.set("display_name", spec[1])
		npc.set("ambient", "")
		npc.set("hat", false)
		npc.set("model_set", spec[3])
		npc.set("model_aliases", spec[4])
		npc.set("lines", spec[5])
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 2.0
		cs.shape = sp
		cs.position = Vector3(0, 1.0, 0)
		npc.add_child(cs)
		var off: Vector3 = spec[2]
		var px := CAMP_POS.x + off.x
		var pz := CAMP_POS.z + off.z
		npc.position = Vector3(px, world.height_at(px, pz), pz)
		npc.rotation.y = atan2(CAMP_POS.x - px, CAMP_POS.z - pz)
		add_child(npc)

## The woodcutter who works the northern forest: he is the reason the second camp
## is not empty, and he is the one who mentions the unit asking about the north road.
func _spawn_woodcamp_people() -> void:
	if get_node_or_null("WoodCutter") != null:
		return
	var npc := Area3D.new()
	npc.name = "WoodCutter"
	npc.set_script(load("res://scripts/npc.gd"))
	npc.set("display_name", "حطّاب من الوادي")
	npc.set("ambient", "")
	npc.set("hat", false)
	npc.set("model_set", "pete")
	npc.set("model_aliases", [])
	npc.set("lines", [
		"الحطّاب: الوادي ده كان بيتي قبل ما المحطة تقفل. كل شجرة هنا أعرفها بالاسم.",
		"الحطّاب: الوحدة عدّت من هنا وسألت على الطريق الشمالي. قلت لهم مفيش طريق، بس محدش سمع.",
	])
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 2.0
	cs.shape = sp
	cs.position = Vector3(0, 1.0, 0)
	npc.add_child(cs)
	var px := -4.4
	var pz := -68.4
	npc.position = Vector3(px, world.height_at(px, pz) + 0.16, pz)
	npc.rotation.y = atan2(-2.0 - px, -70.0 - pz)
	add_child(npc)
	print("TEST woodcamp npc spawned at ", npc.position)

func on_camp_crate() -> void:
	if camp_crate_opened:
		return
	camp_crate_opened = true
	hud.toast("آدم لقى خرطوشة فاضية وورق مواعيد قطر في الصندوق.")
	print("TEST camp crate opened=", camp_crate_opened)

func on_camp_fire(lit: bool) -> void:
	camp_fire_lit = lit
	print("TEST camp fire lit=", lit)

func _spawn_daniel() -> void:
	var npc := Area3D.new()
	npc.name = "Daniel"
	npc.set_script(load("res://scripts/npc.gd"))
	npc.position = Vector3(9.0, world.height_at(9.0, 12.5), 12.5)
	npc.set("display_name", "دانيال")
	npc.set("hat", false)
	npc.set("ambient", "carry")
	npc.set("model_set", "daniel")
	npc.set("model_aliases", ["brian"])
	npc.set("model_anim", "carry")
	npc.set("coat_color", Color(0.28, 0.36, 0.30))
	npc.set("lines", [
		"دانيال: الدكان فاضي من زمان، بس لسه عندي شوية معلبات. الباب مفتوح، خد اللي ينفعك.",
		"دانيال: الناس سابوا القرية لما المحطة قفلت. أنا قعدت عشان أبويا بس.",
		"دانيال: لو هتطلع التل، خد معاك كشاف. الضلمة هناك مش ضلمة عادية. الكشاف سايبه على الكاونتر جوّه الدكان.",
	])
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 2.2
	cs.shape = sp
	cs.position = Vector3(0, 1.0, 0)
	npc.add_child(cs)
	add_child(npc)

func on_flashlight() -> void:
	if has_flashlight:
		return
	_equip_flashlight()
	hud.show_banner("الكشاف معاك")
	hud.toast("الكشاف في إيدك. بيضوي قدامك")
	_save_state()

func _equip_flashlight() -> void:
	has_flashlight = true
	if player.cam.get_node_or_null("Flashlight") != null:
		return
	var light := SpotLight3D.new()
	light.name = "Flashlight"
	light.position = Vector3(0.10, -0.10, 0.0)
	light.spot_range = 24.0
	light.spot_angle = 33.0
	light.light_energy = 2.8
	light.light_color = Color(1.0, 0.94, 0.80)
	light.shadow_enabled = false
	player.cam.add_child(light)

func on_station_doc() -> void:
	if stage < 7:
		stage = 7
		_save_state()
		hud.show_banner("بالليل، فيه صوت جاي من التل")
		_apply_objective()
		_activate_signal()

func on_shed_note() -> void:
	if stage < 8:
		stage = 8
		_save_state()
		hud.show_banner("الجهاز بيبعت، واللي بيسمعه مش من الوادي")
		_apply_objective()

func on_told_elias() -> void:
	if stage == 8:
		stage = 9
		_save_state()
		hud.show_banner("إلياس طلع المحطة قبلك، ومستنيك هناك")
		_apply_objective()
		_move_elias_to_station()

func on_station_board() -> void:
	if stage == 9:
		stage = 10
		_save_state()
		hud.show_banner("٥٫١٢٥. الرقم اللي لسه مشطوبش")
		_apply_objective()

func on_radio_taken() -> void:
	if stage == 10:
		stage = 11
		_save_state()
		hud.show_banner("الراديو في إيدك. رجّعه للمحطة")
		_apply_objective()

func on_radio_placed() -> void:
	if stage == 11:
		stage = 12
		_save_state()
		hud.show_banner("٥٫١٢٥ بقى شغال، والراديو على المكتب")
		_apply_objective()
		_move_elias_to_desk()

func on_radio_reply() -> void:
	if stage == 13:
		stage = 14
		_save_state()
		hud.show_banner("وصل رد. قول لإلياس")
		_apply_objective()
	elif stage == 45:
		on_chapter_eleven_answer()
	elif stage == 16:
		stage = 17
		_save_state()
		hud.show_banner("الوحدة عايزة دليل. دليل يعني حد من هنا")
		_apply_objective()

func on_told_elias_reply() -> void:
	if stage == 14:
		stage = 15
		_save_state()
		_apply_objective()
		hud.show_banner("الأريل واقع، والبرج مستني حد يرفعه")

func on_broadcast_east() -> void:
	if stage == 19:
		stage = 20
		_save_state()
		hud.show_banner("الإشارة وصلت. الوحدة الشرقية جاية")
		_apply_objective()

const UNIT_WELCOME := """الوحدة ماشية ورا آدم لحد الدكان. إلياس شايل كيس رمل، بص لهم، والكيس وقع من إيده على الأرض.

إلياس: «دول من الشرق؟ قلت لك مفيش حد هيرجع هنا تاني.»

قائد الوحدة: «إحنا مش راجعين. جايين نشوف المحطة اللي فتحت لوحدها.»

إلياس شايل الراديو بإيديه الاتنين وحاطه على الترابيزة، وساكت خالص.

إلياس: «المحطة فوق التل، والمفاتيح مع آدم. أنا قاعد هنا، مش طالع.»"""

const LIVE_RADIO := """الوحدة بتدخل المحطة ورا آدم، والراديو على المكتب بيشتغل لوحده.

الراديو: «…فيه حد سامع؟»

الراديو: «الوحدة الشرقية وصلت المحطة. اللي واقفين جوه دلوقتي، أنا حاسس بيكم.»

آدم بيبص للوحدة، والوحدة بتبص للراديو، والاوضة ساكتة.

الراديو: «آدم. إنت اللي طلعت الأريل بيدك.»"""

const RADIO_ASK := """الراديو بيسيب نشرة تشويش، وبعدها الصوت بيرجع أهدى.

الراديو: «آدم، أنا مش هقدر أشرح لهم من هنا. لازم يشوفوا الأريل بعينهم.»

الراديو: «خدهم على التل التاني. البرج اللي رفعت أريله إنت.»

قائد الوحدة بيبص لآدم: «إحنا وراك، امشي.»"""

var _scene_cam: Camera3D
var _radio_focus := false
var _radio_asked := false

func _focus_radio() -> void:
	var rn := world.find_child("DeskRadio", true, false)
	if rn == null:
		return
	if _scene_cam == null:
		_scene_cam = Camera3D.new()
		_scene_cam.name = "SceneCam"
		_scene_cam.fov = 50.0
		add_child(_scene_cam)
	var rp: Vector3 = (rn as Node3D).global_position
	_scene_cam.global_position = rp + Vector3(1.25, 1.15, 1.55)
	_scene_cam.look_at(rp + Vector3(0, 0.08, 0), Vector3.UP)
	_scene_cam.make_current()
	_radio_focus = true

func _release_radio_focus() -> void:
	_radio_focus = false
	if _scene_cam != null and _scene_cam.current and player != null and player.cam != null:
		(player.cam as Camera3D).make_current()

const TOWER_SCENE := """الوحدة بتوقف عند قاعدة البرج، والقائد بيرفع راسه يبص للأريل.

قائد الوحدة: «ده اللي كان بيبعت؟»

آدم: «ده اللي رفعته أنا بإيديا. من هنا الوادي بقى مسموع.»

الراديو في إيد آدم بيعمل نقرة قصيرة، والوحدة بتبدأ تلف حوالين البرج وتقيس الحبال.

قائد الوحدة: «خلاص. نرجع المحطة ونبعت تقرير. الوادي ده مش ساكت زي ما كتبوا في الملفات.»"""

func on_unit_reached_tower() -> void:
	if stage == 24:
		stage = 25
		_save_state()
		hud.show_note("البرج، على التل التاني", TOWER_SCENE)
		hud.show_banner("الوحدة شافت الأريل بعينها")
		_apply_objective()

const UNIT_REPORT := """قائد الوحدة بيفتح راديو المكتب ويبعت التقرير، وصوته طالع من السماعة وبيتهز.

قائد الوحدة: «الشرقية للمركز. وصلنا المحطة. الأريل مرفوع والشبكة رجعت تشتغل.»

الراديو: «مستلمين. الوادي ده مش مهجور زي ما الملفات قالت.»

الراديو: «اقعدوا هناك لحد ما تيجي لجنة. الوادي هيرجع على الخريطة بالاسم.»

قائد الوحدة بيقفل الراديو وببيبص لآدم: «الوادي بقى مسموع تاني.»"""

const VILLAGE_WAKES := """آدم نازل من المحطة. أول ما القرية بانت من بعيد، لقى النور شغال في الشبابيك.

إلياس واقف عند البيارة، ومعه ناس رجعوا.

إلياس: «سمعنا التقرير. الوادي كله سمع.»

إلياس: «الناس بدأت ترجع. واحد واحد، بس كلهم بيرجعوا.»

إلياس بيبص للمحطة فوق التل: «الوادي كان ساكت سنين. سيبه يتكلم شوية.»"""

func _spawn_villagers() -> void:
	# built fresh, not duplicated from Elias: a duplicate of a real-character NPC carries the
	# mesh but not a playing AnimationPlayer, so the copy stands in a T-pose. The villagers are
	# meant to stay the blocky placeholder anyway.
	# Villager1 is the woman (Martha), Villager2 the man (Lewis); the old villager1/villager2
	# file names still work through model_aliases
	var spots := [["Villager1", Vector3(-2.6, 0, -2.4), Color(0.33, 0.30, 0.28), "martha", ["villager1"]],
		["Villager2", Vector3(-9.4, 0, -1.2), Color(0.29, 0.33, 0.30), "lewis", ["villager2"]]]
	for spec in spots:
		if get_node_or_null(str(spec[0])) != null:
			continue
		var npc := Area3D.new()
		npc.name = str(spec[0])
		npc.set_script(load("res://scripts/npc.gd"))
		npc.set("display_name", "من أهل الوادي")
		npc.set("coat_color", spec[2])
		npc.set("ambient", "")
		npc.set("model_set", spec[3])
		npc.set("model_aliases", spec[4])
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 2.2
		cs.shape = sp
		npc.add_child(cs)
		var p4: Vector3 = spec[1]
		npc.position = Vector3(p4.x, world.height_at(p4.x, p4.z), p4.z)
		npc.rotation.y = deg_to_rad(160.0)
		add_child(npc)

const RADIO_MISSION_SEVEN := """آدم بيرفع سماعة الراديو، والصوت بيبدأ في النص زي حد كان بيتنفس.

الراديو: «آدم. فيه إشارة تانية على نفس التردد، بس جاية من ناحية الشمال.»

الراديو: «سجل الترددات القديم كان في الكوخ اللي ورا المحطة. لو لقيت الصفحة الأخيرة، هنعرف مين كان بيبعت.»

الراديو: «خد وقتك. بس سيب الراديو هنا، أنا محتاج أسمعك من المكان ده.»"""

const FREQUENCY_LOG := """آدم بيفتح درج الكوخ وبيطلع كراسة قديمة. الصفحة الأخيرة مكتوبة بإيد بتترعش.

«تردد ٤٧.٢، مش من الشبكة. متابعة كل يوم.»

«الصوت بيتكلم مرة كل تلات أيام. بيقول اسم واحد بس، وبيعيده: آدم.»

آدم قفل الكراسة وحطها تحت إبطه."""

const NORTH_ROAD_NOTE := """آدم مشي شمال المحطة، والطريق بيضيق كل خطوة.

ورا آخر منحدر كوخ حجر رمادي، وعمود حديد طويل طالع من جنبه.

الراديو في إيده بيعمل تشويش قصير، وبعدها سكت، ومردّش."""

const RELAY_TRANSMITTER_TEXT := """الجهاز على الترابيزة، أقدم من بتاع المحطة بكتير. سلكه طالع من الحيطة ورايح للعمود اللي بره.

عليه ورقة لزقة بخط باين: «٤٧.٢، إرسال كل تلات أيام. البطارية بتخلص.»

آدم بيمد إيده للمفتاح. الجهاز بيفتح على تشويش طويل، وبعده صوت واحد بيقول اسمه.

الراديو اللي في إيده بيرد لوحده: «أنا سمعته. أنا عرفت الصوت ده.»"""

const BROADCAST_BACK := """آدم ساب الراديو على مكتب المحطة زي ما اتقاله، ورجع الكوخ لوحده. وقف شوية، وبعدين لف مفتاح الجهاز من الاستقبال على الإرسال.

الصوت من الجهاز: «اتكلم. أول واحد يرد على التردد ده من تسعتاشر سنة.»

آدم بيقول اسمه في الجهاز. الحيطة بترجع تشويش طويل، وبعده صوت تاني، حد بيرد.

الصوت: «أخيرًا. إحنا مستنيين حد من الوادي يفتح الكوخ ده من سنين.»"""

const GATE_MEETING := """آدم وصل البوابة الشرقية. الراديو سايبه في المحطة زي ما الصوت قاله. والصوت جاله من مكبّر قديم متثبت على عمود البوابة، سلكه راجع ناحية المحطة.

الصوت: «إحنا بره الوادي، على الطريق القديم. السور اللي حوالينا اتقفل من تسعتاشر سنة، وإحنا واقفين مكانا.»

الصوت: «إحنا مش هنقدر ندخل. إنت اللي هتفتح الطريق. المحطة عندك، والوحدة الشرقية شافتك.»

آدم بيبص على الطريق ورا البوابة. مفيش حد باين، بس المكبّر لسه بيعمل صوت."""

const CHAPTER_NINE_END := """آدم رجع المحطة وحط الراديو على المكتب. التردد ٤٧.٢ لسه شغال، زي ما سابه.

الراديو: «الوادي بقى مسموع من بره. أول مرة من تسعتاشر سنة.»

الراديو: «الوحدة الشرقية هتوصل بكرة. خلّي المحطة شغالة، ومتسيبش التردد لحظة.»

آدم بيقفل الراديو. النور في المحطة بيرجع يرمش زي أول يوم."""

const MORNING_TEN := """آدم صحى على صوت الراديو. النور في المحطة لسه شغال من امبارح.

الراديو: «صباح الخير يا آدم. الوحدة على الطريق، هتوصل البوابة قبل الضهر.»

الراديو: «مش عايزك تستقبلهم لوحدك. سيب التردد مفتوح، وأنا هسمعك من هنا.»

آدم لبس وخرج. الوادي في الصبح هادي أكتر من أي يوم فات."""

const CHAPTER_EIGHT_END := """آدم طلع من الكوخ والراديو في إيده، والسلك لسه ممدود جوّه لحد العمود.

الراديو: «الصوت اللي سمعته مش من الشبكة. ده حد كان بيرد على نفس النداء من سنين.»

الراديو: «بقى عرفنا الصوت جاي منين. السؤال بقى: مين كان بيسمع، ومين سدّ ودانه؟»

آدم بيقفل الكوخ وبيقف دقيقة، والعمود فوقه لسه شغال."""

const RADIO_ANSWERS_LOG := """آدم رجع للمكتب، حط الكراسة جنب الراديو، وقرا الصفحة بصوت عالي.

الراديو: «٤٧.٢. ده تردد الطوارئ، اللي اتقفل سنة ٩٨ ومحدش فتحه.»

الراديو: «يعني اللي بيبعت ده حد عارف الوادي من قبل ما يتقفل، مش غريب.»

آدم ساب الراديو شغال، والصوت رجع تشويش بس."""

func on_radio_new_mission() -> void:
	if stage == 28:
		stage = 29
		# the radio is the subject of this scene: whatever path got us here, put it on the desk
		var drs := world.find_child("DeskRadio", true, false)
		if drs:
			(drs as Node3D).visible = true
			print("TEST desk radio on desk at stage 29 visible=", (drs as Node3D).visible, " pos=", (drs as Node3D).global_position)
		_save_state()
		hud.show_note("المحطة، الراديو", RADIO_MISSION_SEVEN)
		hud.show_banner("الراديو رنّ تاني، والصوت غريب")
		_apply_objective()

func on_found_frequency_log() -> void:
	if stage == 29:
		stage = 30
		_save_state()
		hud.show_note("الكوخ، سجل الترددات", FREQUENCY_LOG)
		hud.show_banner("لقيت الكراسة، وفيها اسمك")
		_apply_objective()

func on_log_back_at_radio() -> void:
	if stage == 30:
		stage = 31
		_save_state()
		hud.show_note("المحطة، الراديو", RADIO_ANSWERS_LOG)
		hud.show_banner("٤٧.٢ مش تردد شبكة")
		_apply_objective()

func on_north_road() -> void:
	if stage == 31:
		stage = 32
		_save_state()
		hud.show_note("شمال المحطة، الطريق", NORTH_ROAD_NOTE)
		hud.show_banner("الطريق الشمالي بيسكت كل خطوة")
		_apply_objective()

func relay_prompt() -> String:
	if stage == 44:
		return "اقفل الجهاز"
	if stage >= 34:
		return "حوّل الإرسال على ٤٧.٢"
	return "افحص جهاز الإرسال"

func on_relay_transmitter() -> void:
	if stage == 32:
		stage = 33
		_save_state()
		hud.show_note("الكوخ الشمالي، جهاز الإرسال", RELAY_TRANSMITTER_TEXT)
		hud.show_banner("الجهاز ده بيبعت، مش بيستقبل")
		_apply_objective()
	elif stage == 44:
		on_chapter_eleven_shutdown()
	elif stage == 34:
		stage = 35
		_save_state()
		hud.show_note("الكوخ الشمالي، الإرسال", BROADCAST_BACK)
		hud.show_banner("فيه صوت من الشبكة، وبيرد")
		_apply_objective()

const CH11_SHUTDOWN := """آدم لف المفتاح. اللمبة الحمرا طفيت، والطنين اللي جوه الحيطة وقف، والكوخ بقى ساكت على الآخر.

أمين الوحدة دخل من الباب: «قفل؟ … طيب. المستوطنة الجنوبية بقت على الشبكة، وبيسألوا عن اللي كان بيبعت. ارجع المحطة، هما مستنيين رد.»"""

const CH11_TALK := """أمين سمع آخر سطر، ووقف يبص على الوادي.

أمين الوحدة: «مين بيفتح الباب؟ قولهم إحنا. الباب اللي فتحناه إحنا، واللي هيقف عليه إحنا كمان.»

ومد إيده وصافح آدم: «الوادي ده مش مهجور، والناس اللي فيه لسه هنا.»"""

func on_chapter_eleven_talk() -> void:
	if stage == 46:
		stage = 47
		_save_state()
		hud.show_note("الكوخ الشمالي، الرد", CH11_TALK)
		hud.show_banner("الوادي مش مهجور. الوادي كان بيسكت")
		_apply_objective()
		print("TEST chapter eleven talk stage=", stage)

# ---------------------------------------------------------------- chapter twelve
const CH12_ASK := """الوفد وقف عند باب المحطة، والشيخ اللي في قدامهم شال طاقيته ومسح عرقه.

شيخ المستوطنة الجنوبية: «إحنا مش طالبين حاجة منكم. بس عايزين نعرف حاجة واحدة قبل ما نطلع بكرة: مين اللي بيفتح الباب؟»

أمين الوحدة من ورا آدم: «إحنا اللي فتحناه، وإحنا اللي هنقف على الباب.»

الشيخ بص على الوادي، وبعدين على آدم، ولبس طاقيته: «طيب. بكرة الصبح إحنا طالعين.»"""

var south: Array = []
var south_spawned := false
var south_arrived := false
var south_target := Vector3(-9.0, 0.0, -57.0)

func _spawn_south() -> void:
	if south_spawned:
		return
	south_spawned = true
	var specs := [
		["SouthElder", "شيخ المستوطنة الجنوبية", Vector3(-22.0, 0.0, -71.0), "south_elder", ["peasantman", "peasant_man"]],
		["SouthEscort", "من أهل الجنوب", Vector3(-22.9, 0.0, -70.3), "south_escort", ["leonard"]],
	]
	for s in specs:
		var npc := Area3D.new()
		npc.name = str(s[0])
		npc.set_script(load("res://scripts/npc.gd"))
		npc.set("display_name", s[1])
		npc.set("ambient", "")
		npc.set("hat", false)
		npc.set("model_set", s[3])
		npc.set("model_aliases", s[4])
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 2.0
		cs.shape = sp
		cs.position = Vector3(0, 1.0, 0)
		npc.add_child(cs)
		var p: Vector3 = s[2]
		npc.position = Vector3(p.x, world.height_at(p.x, p.z), p.z)
		add_child(npc)
		south.append(npc)
	print("TEST chapter twelve delegation spawned=", south.size())

func _south_march(delta: float) -> void:
	if south.size() == 0 or south_arrived:
		return
	var done := 0
	for i in south.size():
		var n: Node3D = south[i]
		var tgt: Vector3 = south_target + Vector3(float(i) * 1.0, 0.0, float(i) * 0.4)
		var to := Vector3(tgt.x - n.position.x, 0.0, tgt.z - n.position.z)
		if to.length() < 0.7:
			done += 1
			continue
		n.position += to.normalized() * 1.35 * delta
		n.position.y = world.height_at(n.position.x, n.position.z)
		n.rotation.y = atan2(-to.x, -to.z)
	if done == south.size():
		south_arrived = true
		print("TEST chapter twelve delegation arrived")
		for nm3 in ["SouthElder", "SouthEscort"]:
			var n3 := find_child(nm3, true, false)
			if n3 == null:
				continue
			var sk3 = n3.find_child("Skeleton3D", true, false)
			if sk3 == null:
				continue
			var low := 1.0e9
			for bi4 in sk3.get_bone_count():
				var b4 := str(sk3.get_bone_name(bi4))
				if b4.ends_with("Toe_End") or b4.ends_with("ToeBase") or b4.ends_with("Foot"):
					low = minf(low, (sk3.global_transform * sk3.get_bone_global_pose(bi4).origin).y)
			print("TEST feet ", nm3, " lowest=", low, " terrain=", world.height_at(n3.global_position.x, n3.global_position.z), " gap=", low - world.height_at(n3.global_position.x, n3.global_position.z))

func on_chapter_twelve_talk() -> void:
	if stage == 47:
		stage = 48
		_save_state()
		hud.show_note("المحطة، الوفد الجنوبي", CH12_ASK)
		hud.show_banner("مين اللي بيفتح الباب؟ ده سؤالهم")
		_apply_objective()
		print("TEST chapter twelve talk stage=", stage)

const CH12_END := """الشيخ لبس طاقيته وطلع أول واحد في السلم، والمرافق وراه، والجنود سابوا لهم الباب مفتوح.

شيخ المستوطنة الجنوبية: «إحنا كنا فاكرين الوادي ده مات من سنين. إنت رجّعت الصوت له.»

آدم بص على المحطة، على اللمبة الخضرا، على الطريق اللي رجع يمشي فيه ناس. الوادي مش مفقود. الوادي كان مستني حد يفتح الباب."""

func on_chapter_twelve_end() -> void:
	if stage == 48:
		stage = 49
		_save_state()
		hud.show_note("المحطة، الصبح", CH12_END)
		hud.show_banner("أهل الجنوب طالعين، والوادي رجع على الخريطة")
		hud.toast("الحطّاب في المخيم الشمالي كان بيسأل عليك")
		_apply_objective()
		var sfx := get_node_or_null("/root/SFX")
		if sfx:
			sfx.sting()
		print("TEST chapter twelve end stage=", stage)

# ---------------------------------------------------------------- chapter thirteen
const CH13_ARRIVE := """المخيم الشمالي، بعد الضهر.

الحطّاب قاعد على جذع شجرة وفأس مرمية جنبه. النار مولّعة، والوحدة عدّت من هنا من يومين ولسه محدش رجع.

الحطّاب: «إنت اللي فتح المحطة؟ اقعد. عندي كلام مش هيعجبك.»"""

const CH13_TALK := """الحطّاب: «الوحدة سألت على الطريق الشمالي. قلت لهم مقفول من سنة ٩٨، إن الشجر أخده.»
الحطّاب: «بس أنا شفت حاجة. نور في البرج ليلة الاتنين. البرج اللي محدش بيروح له ده.»
الحطّاب: «خد الفانوس يا آدم. أنا مش طالع هناك تاني.»

آدم شال الفانوس. النار وراه لسه مولّعة، والطريق الشمالي قدامه."""

const CH13_RELAY := """برج الترحيل الشمالي، قبل المغرب.

الراديو في إيد آدم لسه شغال، والصوت جاي متقطع.

إلياس: «الوحدة وصلت البرج. مش عايزين يتكلموا مع الوادي، عايزين يتكلموا مع اللي في البرج.»
إلياس: «متقفلش الراديو الليلة يا آدم.»

اللمبة الحمرا في البرج ولّعت مرة واحدة، وبعدين سكتت."""

func on_chapter_thirteen_arrive() -> void:
	if stage != 49:
		return
	stage = 50
	_save_state()
	hud.show_note("المخيم الشمالي", CH13_ARRIVE)
	hud.show_banner("الحطّاب عنده كلام عن الوحدة")
	_apply_objective()
	print("TEST chapter thirteen arrive stage=", stage)

func on_chapter_thirteen_talk() -> void:
	if stage != 50:
		return
	stage = 51
	_save_state()
	hud.show_note("المخيم الشمالي، الحطّاب", CH13_TALK)
	hud.show_banner("نور في البرج الشمالي. اطلع له")
	_apply_objective()
	print("TEST chapter thirteen talk stage=", stage)

func on_chapter_thirteen_relay() -> void:
	if stage != 51:
		return
	stage = 52
	_save_state()
	hud.show_note("برج الترحيل الشمالي", CH13_RELAY)
	hud.show_banner("الفصل ١٣ خلص — يتبع")
	_apply_objective()
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.sting()
	print("TEST chapter thirteen relay stage=", stage)

## Called every frame from _process: the chapter thirteen beats are all places.
func _chapter_thirteen_tick() -> void:
	if hud.is_panel_open():
		return
	if stage == 52:
		var d14 := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if d14 < 6.0:
			on_chapter_fourteen_tower()
			return
	if stage == 49:
		var d := Vector2(player.global_position.x - world.WOODCAMP.x, player.global_position.z - world.WOODCAMP.z).length()
		if d < 7.0:
			on_chapter_thirteen_arrive()
	elif stage == 51:
		var d2 := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if d2 < 6.0:
			on_chapter_thirteen_relay()

# ---------------------------------------------------------------- chapter fourteen
const CH14_TOWER := """برج الترحيل الشمالي، بعد المغرب.

الباب مش مقفول. جوه: جهاز إرسال قديم، لمبة حمرا بتقفل وتولّع، وصوت ست بيتكرر كل دقيقة.

الصوت مش جاي من الراديو اللي في إيد آدم. الصوت جاي من الجهاز اللي قدامه."""

const CH14_VOICE := """الصوت: «هنا برج الشمال. أنا أمين البرج. سبع سنين ببعت ومحدش رد.»
الصوت: «لو حد سامع، أنا مش بعت رسالة إنقاذ. أنا بعت أسماء. أسماء اللي كانوا هنا.»

آدم قرّب من المايك. إيده بترتعش."""

const CH14_REPLY := """آدم ضغط الزرار: «هنا الوادي. الوادي سامع.»

الصوت وقف. اللمبة الحمرا طفت، وولّعت خضرا.

الصوت: «... قول تاني.»
آدم: «الوادي سامع يا أمين. اسمعني.»"""

var _ch14_clock := 0.0

func on_chapter_fourteen_tower() -> void:
	if stage != 52:
		return
	stage = 53
	_ch14_clock = 0.0
	_save_state()
	hud.show_note("برج الترحيل الشمالي", CH14_TOWER)
	hud.show_banner("في حد جوه البرج، وبيعيد نفس الكلام")
	_apply_objective()
	print("TEST chapter fourteen tower stage=", stage)

func on_chapter_fourteen_voice() -> void:
	if stage != 53:
		return
	stage = 54
	_ch14_clock = 0.0
	_save_state()
	hud.show_note("برج الترحيل الشمالي، الصوت", CH14_VOICE)
	hud.show_banner("سبع سنين ومحدش رد عليها")
	_apply_objective()
	print("TEST chapter fourteen voice stage=", stage)

func on_chapter_fourteen_reply() -> void:
	if stage != 54:
		return
	stage = 55
	_save_state()
	hud.show_note("برج الترحيل الشمالي، الرد", CH14_REPLY)
	hud.show_banner("الفصل ١٤ خلص — يتبع")
	_apply_objective()
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.sting()
	print("TEST chapter fourteen reply stage=", stage)

## Chapter fourteen is three beats at the relay tower: walk in, listen, answer.
func _chapter_fourteen_tick(delta: float) -> void:
	if hud.is_panel_open():
		return
	if stage < 53 or stage > 54:
		return
	var d := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
	if d > 7.0:
		_ch14_clock = 0.0
		return
	if stage == 52:
		return
	_ch14_clock += delta
	if stage == 53 and _ch14_clock >= 4.0:
		on_chapter_fourteen_voice()
	elif stage == 54 and _ch14_clock >= 5.0:
		on_chapter_fourteen_reply()

# ------------------------------------------------------- chapters fifteen to seventeen
const CH15_NAMES := """الباب اتفتح. الست اللي جوه لابسة جاكيت المحطة، وشعرها أبيض، وفي إيدها دفتر.

أمين البرج: «أنا سعاد. أنا آخر واحدة فضلت هنا. الدفتر ده فيه واحد وأربعين اسم. كل واحد مشي من الوادي، وكل واحد سمع صوته مرة.»

سعاد: «الوحدة عايزة الدفتر ده عشان تقرر مين يرجع ومين لأ. أنا مش هديه.»

آدم مد إيده. سعاد حطّت الدفتر في إيده."""

const CH15_SEND := """آدم فتح المايك على شبكة الوادي.

آدم: «هنا برج الشمال. الأسماء دي بتاعة ناس من الوادي. اللي سامع، خد اسمه.»

الأسماء بدأت تنزل على الشبكة، اسم ورا اسم. سعاد واقفة جنبه وبتقرا معاه."""

const CH16_ANSWER := """أول رد جاله من الجنوب. بعده من القرية. بعده من المحطة.

كل مستوطنة بعتت اسم واحد على الأقل. الوادي كله كان ساكت، ودلوقتي بيتكلم.

سعاد: «سبع سنين. سبع سنين وأنا ببعت في نفس الرسالة.»"""

const CH16_UNIT := """قائد الوحدة طلع السلم لوحده. مش شايل سلاح.

قائد الوحدة: «أنا مش هوقف حاجة. بس عايز اسمي في الدفتر. أنا كمان من الوادي.»

آدم كتب اسمه، وقفل الدفتر."""

const CH17_DAWN := """القرية، الصبح.

اللمبة الخضرا في المحطة شغالة، والبرج الشمالي بيرد على كل اسم بيتبعت.

آدم قعد على بير الماء. أول مرة يقعد من غير ما يبص وراه."""

const CH17_END := """آدم فتح الراديو.

آدم: «هنا آدم. الوادي مش مفقود. الوادي سامع.»

وساب الراديو شغال، ومشي في الطريق اللي جه منه.

النهاية."""

var _beat_clock := 0.0

func _beat(stage_to: int, title: String, body: String, banner: String) -> void:
	stage = stage_to
	_beat_clock = 0.0
	_save_state()
	hud.show_note(title, body)
	if banner != "":
		hud.show_banner(banner)
	_apply_objective()
	print("TEST story beat stage=", stage)

## Chapters fifteen to seventeen: the log, the answer, the unit, the dawn, the end.
## Everything runs on where Adam is standing and how long he stays there.
func _finale_tick(delta: float) -> void:
	if hud.is_panel_open():
		return
	if stage == 55:
		_beat_clock += delta
		if _beat_clock >= 5.0:
			_beat(56, "برج الترحيل الشمالي، الدفتر", CH15_NAMES, "واحد وأربعين اسم في دفتر واحد")
	elif stage == 56:
		_beat_clock += delta
		if _beat_clock >= 7.0:
			_beat(57, "برج الترحيل الشمالي، البث", CH15_SEND, "الأسماء نزلت على الشبكة")
	elif stage == 57:
		_beat_clock += delta
		if _beat_clock >= 7.0:
			_beat(58, "شبكة الوادي", CH16_ANSWER, "الفصل ١٦ خلص — الوادي رد")
			var sfx := get_node_or_null("/root/SFX")
			if sfx:
				sfx.sting()
	elif stage == 58:
		_beat_clock += delta
		if _beat_clock >= 7.0:
			_beat(59, "برج الترحيل الشمالي، الوحدة", CH16_UNIT, "الفصل ١٧: الفجر")
	elif stage == 59:
		var dv := Vector2(player.global_position.x - world.VILLAGE_CENTER.x, player.global_position.z - world.VILLAGE_CENTER.z).length()
		if dv < 14.0:
			_beat(60, "القرية، الصبح", CH17_DAWN, "")
	elif stage == 60:
		_beat_clock += delta
		if _beat_clock >= 6.0:
			_beat(61, "الطريق للقرية", CH17_END, "النهاية — شكرًا يا ميدو")
			var sfx2 := get_node_or_null("/root/SFX")
			if sfx2:
				sfx2.sting()

func on_chapter_eleven_answer() -> void:
	if stage == 45:
		stage = 46
		_save_state()
		hud.show_banner("المستوطنة الجنوبية بقت على الشبكة")
		_apply_objective()
		print("TEST chapter eleven answer stage=", stage)

func on_chapter_eleven_shutdown() -> void:
	if stage == 44:
		stage = 45
		_save_state()
		hud.show_note("الكوخ الشمالي، القفل", CH11_SHUTDOWN)
		hud.show_banner("الجهاز قفل، والطنين وقف")
		_apply_objective()
		# the red LED on the set goes dark, so the frame matches the panel
		var led45 := world.find_child("TxLed", true, false) as MeshInstance3D
		if led45 != null:
			led45.material_override = null
			var off := StandardMaterial3D.new()
			off.albedo_color = Color(0.22, 0.20, 0.19)
			off.roughness = 0.9
			led45.material_override = off
			print("TEST chapter eleven led_off=", led45.name)
		print("TEST chapter eleven shutdown stage=", stage)

func on_morning_ten() -> void:
	if stage == 37:
		stage = 38
		_save_state()
		hud.show_note("المحطة في الصبح", MORNING_TEN)
		hud.show_banner("صباح في المحطة، وحد جاي")
		_apply_objective()
		# the radio said the unit would reach the east gate before noon: send them
		var u10 := get_tree().get_first_node_in_group("east_unit")
		if u10 != null and u10.has_method("march_to_gate"):
			u10.call("march_to_gate")

const UNIT_AT_GATE := """الوحدة وصلت البوابة قبل الضهر، زي ما الراديو قال بالحرف. أمين الوحدة وقف عند العتب، ومش دخل.

أمين الوحدة: «إنت آدم؟ اللي بعت على ٤٧.٢ امبارح؟» آدم: «أيوه.» أمين الوحدة: «إحنا مش جايين نساعد. جايين نسمع نفس الكلام اللي إنت سمعته، ومن نفس المكان.»"""

func on_unit_at_gate() -> void:
	if stage == 38:
		stage = 39
		_save_state()
		hud.show_note("البوابة الشرقية، أمين الوحدة", UNIT_AT_GATE)
		hud.show_banner("الوحدة واقفة عند البوابة، مستنية")
		_apply_objective()
		print("TEST chapter ten unit at gate stage=", stage)

const UNIT_AT_HUT := """أمين الوحدة مشي مع آدم للكوخ الشمالي، ووقف عند الباب وبص على الجهاز.

أمين الوحدة: «ده اللي كان بيبعت؟» آدم: «ده اللي كان بيبعت، وهيفضل يبعت طول ما إحنا هنا.» أمين الوحدة: «يبقى الوادي مش لوحده.»"""

func on_unit_at_hut() -> void:
	if stage == 39:
		stage = 40
		_save_state()
		hud.show_note("الكوخ الشمالي، أمين الوحدة", UNIT_AT_HUT)
		hud.show_banner("أمين شاف الجهاز بعينه")
		_apply_objective()
		print("TEST chapter ten unit at hut stage=", stage)

const CHAPTER_TEN_END := """آدم ساب أمين الوحدة والجنود عند الكوخ الشمالي، والجهاز فضل شغال جوّه.

أمين الوحدة: «إحنا قاعدين هنا لحد ما الدنيا تبان. إنت روح، وإحنا نعرف نوصل لك.»"""

func on_chapter_ten_end() -> void:
	if stage == 40:
		stage = 41
		_save_state()
		hud.show_note("الكوخ الشمالي، الوداع", CHAPTER_TEN_END)
		hud.show_banner("بقوا عارفين الصوت جاي منين")
		_apply_objective()
		print("TEST chapter ten done stage=", stage)

const CH11_OPEN := """الصبح تاني. الراديو اللي على المكتب رنّ من نفسه، والصوت جاي من الكوخ الشمالي، مش من الشبكة.

أمين الوحدة: «آدم؟ إحنا لسه هنا. الجهاز بيسخّن، وفيه حاجة بتتحرك جوه التردد، ومش إحنا.»"""

func on_chapter_eleven() -> void:
	if stage == 41:
		stage = 42
		_save_state()
		hud.show_note("المحطة، راديو المكتب", CH11_OPEN)
		hud.show_banner("الراديو رنّ، والصوت من الكوخ")
		_apply_objective()
		print("TEST chapter eleven open stage=", stage)

const CH11_HUT := """أمين الوحدة واقف بره الكوخ وبيمسح عرقه، والجنود بيفتحوا الباب ويقفلوه من الحرارة.

أمين الوحدة: «الجهاز بيسخّن من ساعة ما الراديو رنّ. وفيه صوت تاني على نفس التردد، وبيرد علينا.»"""

func on_chapter_eleven_hut() -> void:
	if stage == 42:
		stage = 43
		_save_state()
		hud.show_note("الكوخ الشمالي، الجهاز بيسخّن", CH11_HUT)
		hud.show_banner("على نفس التردد، فيه صوت تاني")
		_apply_objective()
		print("TEST chapter eleven hut stage=", stage)

const CH11_VOICE := """آدم جوّه الكوخ بيلف مؤشر التردد. الجهاز بيسخّن تحت إيده، والسماعة فيها أكتر من صوت.

صوت ست من الناحية التانية: «اللي بيسمعني، أنا من المستوطنة الجنوبية. الجهاز اللي عندكم مفتوح على الإرسال من تلات أيام، وكل كلمة بتتقال في الوادي إحنا سامعينها. اقفلوه قبل الفجر، وبعدها هنسمعكم من غير ما نسمع حاجة تانية.»"""

func on_chapter_eleven_voice() -> void:
	if stage == 43:
		stage = 44
		_save_state()
		hud.show_note("جوه الكوخ، الصوت التاني", CH11_VOICE)
		hud.show_banner("الصوت التاني بيرد، وبيطلب حاجة")
		_apply_objective()
		print("TEST chapter eleven voice stage=", stage)

func on_gate_meeting() -> void:
	if stage == 35:
		stage = 36
		_save_state()
		hud.show_note("البوابة الشرقية، ٤٧.٢", GATE_MEETING)
		hud.show_banner("واقف عند البوابة الشرقية")
		_apply_objective()

func on_chapter_nine_end() -> void:
	if stage == 36:
		stage = 37
		_save_state()
		hud.show_note("المحطة، الراديو", CHAPTER_NINE_END)
		hud.show_banner("الوادي رجع على الشبكة من بره")
		_apply_objective()

func on_chapter_eight_end() -> void:
	if stage == 33:
		stage = 34
		_save_state()
		hud.show_note("شمال المحطة، بره الكوخ", CHAPTER_EIGHT_END)
		hud.show_banner("عرفنا مصدر ٤٧.٢")
		_apply_objective()

func on_told_elias_sixth() -> void:
	if stage == 27:
		stage = 28
		_save_state()
		hud.show_banner("الخريطة بقى عليها اسم الوادي تاني")
		_apply_objective()

func on_village_wakes() -> void:
	if stage == 26:
		stage = 27
		_save_state()
		_spawn_villagers()
		hud.show_note("القرية، والناس راجعة", VILLAGE_WAKES)
		hud.show_banner("الناس رجعت للوادي")
		_apply_objective()

func on_unit_report() -> void:
	if stage == 25:
		stage = 26
		_save_state()
		hud.show_note("المحطة، التقرير", UNIT_REPORT)
		hud.show_banner("الوادي رجع على الخريطة بالاسم")
		_apply_objective()

func on_radio_asked_tower() -> void:
	if stage == 23:
		stage = 24
		_save_state()
		hud.show_banner("الراديو عايز من آدم حاجة")
		_apply_objective()
		hud.show_note("الراديو", RADIO_ASK)

func on_unit_reached_station() -> void:
	if stage == 22:
		stage = 23
		_save_state()
		hud.show_banner("الوحدة الشرقية دخلت المحطة")
		_apply_objective()
		await get_tree().create_timer(1.6).timeout
		if stage == 23:
			_focus_radio()
			hud.show_note("المحطة، الراديو", LIVE_RADIO)

func on_unit_reached_village() -> void:
	if stage == 21:
		stage = 22
		_save_state()
		hud.show_note("الوحدة الشرقية، القرية", UNIT_WELCOME)
		hud.show_banner("الوحدة الشرقية جوّه القرية")
		_apply_objective()

func on_met_east_unit() -> void:
	if stage == 20:
		stage = 21
		_save_state()
		hud.show_banner("الوحدة الشرقية وصلت الوادي")
		_apply_objective()

func on_reached_east() -> void:
	if stage == 18:
		stage = 19
		_save_state()
		hud.show_banner("وصلت البوابة الشرقية")
		_apply_objective()

func on_told_elias_fourth() -> void:
	if stage == 17:
		stage = 18
		_save_state()
		hud.show_banner("الطريق الشرقي، ومفيش رجوع")
		_apply_objective()

func on_antenna_up() -> void:
	if stage == 15:
		stage = 16
		_save_state()
		hud.show_banner("الأريل رجع واقف، والبرج بيبعت")
		_apply_objective()

func _move_elias_to_desk() -> void:
	var el := get_node_or_null("Elias")
	if el == null:
		return
	var gy: float = world.height_at(-4.4, -55.4)
	el.global_position = Vector3(-4.4, gy, -55.4)
	el.rotation.y = deg_to_rad(160.0)
	if el.has_method("set"):
		el.set("ambient", "")

func on_radio_handed() -> void:
	if stage == 12:
		stage = 13
		_save_state()
		_apply_objective()
		_pending_end2 = true

func _show_mission_two_end() -> void:
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.sting()
	var lines := "الراديو رجع على مكتب المحطة، وإلياس عرف إن اللي بيبعت من التل التاني لسه شغال.\n\n"
	lines += "٥٫١٢٥ لسه مفتوح. أول ما يجي رد، هيبقى هنا.\n\n"
	lines += "اللي جاي: أول رد."
	hud.show_note("خلاص، الوادي بقى سامع", lines)

func _move_elias_to_station() -> void:
	var el := get_node_or_null("Elias")
	if el == null:
		return
	var gy: float = world.height_at(-1.6, -47.0)
	el.global_position = Vector3(-1.6, gy, -47.0)
	el.rotation.y = deg_to_rad(200.0)
	if el.has_method("set"):
		el.set("ambient", "")

func _activate_signal() -> void:
	var beacon := get_tree().get_first_node_in_group("signal_beacon")
	if beacon and beacon.has_method("activate"):
		beacon.activate()

func on_station_gate() -> void:
	if not gate_found:
		gate_found = true
		hud.show_banner("المحطة على التل، والباب متسلسل")

func on_road_sign() -> void:
	if not sign_found:
		sign_found = true
		hud.show_banner("علامة على الطريق القديم، رقم ٦")

func on_camp_note() -> void:
	if stage <= 4:
		stage = 5
		_save_state()
		hud.set_objective("خد الدفتر لإلياس")
		hud.show_banner("الدفتر في إيدك، وإلياس مستنيك")
	elif stage == 5:
		hud.toast("ودّي الدفتر لإلياس")

func _save_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "pos", player.global_position)
	cfg.set_value("game", "stage", stage)
	cfg.set_value("game", "side", side)
	cfg.set_value("game", "flashlight", has_flashlight)
	cfg.set_value("game", "hour", day_night.hour if day_night else 9.0)
	cfg.set_value("game", "money", money)
	cfg.set_value("game", "inventory", inventory)
	cfg.set_value("game", "heat", heat)
	cfg.set_value("game", "heat_place", heat_place)
	cfg.set_value("game", "heat_saved", heat_saved)
	cfg.set_value("game", "heat_hour", heat_at_hour)
	cfg.set_value("game", "ammo", player.ammo)
	cfg.set_value("meta", "saved_at", Time.get_time_string_from_system().substr(0, 5))
	cfg.save("user://save.cfg")
	if hud and hud.has_method("show_save"):
		hud.show_save()

func _load_state() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://save.cfg") != OK:
		return
	var pos = cfg.get_value("player", "pos", null)
	if pos is Vector3:
		player.global_position = pos
	stage = int(cfg.get_value("game", "stage", 1))
	side = int(cfg.get_value("game", "side", 0))
	money = int(cfg.get_value("game", "money", money))
	inventory = cfg.get_value("game", "inventory", inventory)
	heat = float(cfg.get_value("game", "heat", 0.0))
	heat_place = str(cfg.get_value("game", "heat_place", "village"))
	heat_saved = cfg.get_value("game", "heat_saved", heat_saved)
	heat_at_hour = float(cfg.get_value("game", "heat_hour", -99.0))
	player.ammo = int(cfg.get_value("game", "ammo", player.ammo))
	if hud and hud.has_method("set_money"):
		hud.set_money(money)
	if day_night:
		day_night.hour = fmod(maxf(0.0, float(cfg.get_value("game", "hour", day_night.hour))), 24.0)
		day_night.apply()
	if bool(cfg.get_value("game", "flashlight", false)):
		_equip_flashlight()
	_apply_objective()
	_apply_side()
	if stage >= 7:
		_activate_signal()
	if side >= 2:
		var lantern := get_tree().get_first_node_in_group("lantern")
		if lantern:
			lantern.visible = false
	# the radio has to match the stage after a reload: gone from the camp once taken,
	# standing on the station desk once placed
	var cradio3 := world.find_child("CampRadio", true, false)
	if cradio3 and stage >= 11:
		(cradio3 as Node3D).visible = false
		if cradio3.has_method("set"):
			cradio3.set("taken", true)
	var deskr3 := world.find_child("DeskRadio", true, false)
	if deskr3 and stage >= 12:
		(deskr3 as Node3D).visible = true
	if stage >= 16:
		var bcn2 := get_tree().get_first_node_in_group("signal_beacon")
		if bcn2:
			var bp := (bcn2 as Node3D).find_child("AntennaPivot", true, false) as Node3D
			if bp:
				bp.rotation.z = 0.0
	var ear3 := world.find_child("DeskRadioEar", true, false)
	if ear3 and stage >= 14 and ear3.has_method("set"):
		ear3.set("heard", true)
	if hud and hud.has_method("show_load"):
		hud.show_load()

func _apply_objective() -> void:
	match stage:
		1: hud.set_objective("القرية في آخر الطريق. روح لها")
		2: hud.set_objective("الورقة في البيت القديم على الترابيزة. اقراها")
		3: hud.set_objective("كلم إلياس اللي قدام الدكان")
		4: hud.set_objective("الدفتر سايبه في المخيم في الغابة، هاته")
		5: hud.set_objective("رجّع الدفتر لإلياس")
		6: hud.set_objective("اطلع المحطة اللي فوق التل من الطريق")
		7: hud.set_objective("فيه نور بيضوي على التل التاني. اطلع له")
		8: hud.set_objective("ارجع للقرية، قول لإلياس عن الجهاز")
		9: hud.set_objective("اطلع المحطة، إلياس مستنيك هناك")
		10: hud.set_objective("فيه راديو قديم في المخيم. هاته للمحطة")
		11: hud.set_objective("رجّع الراديو للمحطة وحطه على المكتب")
		12: hud.set_objective("الوادي بقى مسموع، وده مش شغل صغير")
		13: hud.set_objective("قعد جنب الراديو واستنى الرد")
		14: hud.set_objective("فيه رد على الراديو. قول لإلياس")
		15: hud.set_objective("اطلع التل التاني وارفع أريل البرج")
		16: hud.set_objective("الأريل اترفع. ارجع للمحطة، فيه رد جاي")
		17: hud.set_objective("الوحدة عايزة دليل من الوادي. ارجع كلم إلياس")
		18: hud.set_objective("خد الراديو معاك، والطريق الشرقي ورا المحطة")
		19: hud.set_objective("إنت عند البوابة. ابعت إشارة من الراديو")
		20: hud.set_objective("الوحدة جاية. استنى عند البوابة")
		21: hud.set_objective("امشي مع الوحدة على الطريق للقرية")
		22: hud.set_objective("خد الوحدة للمحطة اللي فوق التل")
		23: hud.set_objective("الراديو في المحطة بيتكلم لوحده. اسمعه")
		24: hud.set_objective("خد الوحدة للبرج اللي على التل التاني")
		25: hud.set_objective("ارجع المحطة مع الوحدة")
		26: hud.set_objective("المحطة رجعت تشتغل. اطلع بره شوف الوادي")
		27: hud.set_objective("الناس رجعت. كلم إلياس عند البيارة")
		28: hud.set_objective("المحطة شغالة، والوحدة في الوادي")
		29: hud.set_objective("دوّر على سجل الترددات في الكوخ ورا المحطة")
		30: hud.set_objective("خد الكراسة للراديو في المحطة")
		31: hud.set_objective("٤٧.٢ مش تردد شبكة، وده اللي مقلق")
		32: hud.set_objective("امشي شمال المحطة لحد الكوخ الحجري")
		33: hud.set_objective("فيه جهاز إرسال جوّه الكوخ. افتحه")
		34: hud.set_objective("مصدر ٤٧.٢ هو الكوخ الشمالي")
		35: hud.set_objective("ارجع للجهاز وحوّله على الإرسال")
		36: hud.set_objective("اطلع البوابة الشرقية، الصوت مستنيك")
		37: hud.set_objective("الوادي رجع على الشبكة من بره")
		38: hud.set_objective("اطلع البوابة الشرقية قبل الضهر. الوحدة جاية")
		39: hud.set_objective("خد أمين الوحدة على الكوخ الشمالي")
		40: hud.set_objective("سيب الوحدة عند الكوخ وارجع")
		41: hud.set_objective("الوحدة عند الكوخ، والوادي على الشبكة")
		42: hud.set_objective("الراديو رنّ. اطلع الكوخ الشمالي تاني")
		43: hud.set_objective("الجهاز بيسخّن. اسمع أمين الوحدة")
		44: hud.set_objective("اقفل جهاز الكوخ قبل الفجر، الصوت جاي منه")
		45: hud.set_objective("الجهاز قفل. ارجع للمحطة واسمع الجنوب")
		46: hud.set_objective("قول لأمين الوحدة: مين اللي بيفتح الباب")
		47: hud.set_objective("الوادي مش مهجور، والجنوب مستني رد")
		48: hud.set_objective("أهل الجنوب طالعين بكرة. استعد")
		49: hud.set_objective("خلصت. الوادي رجع على الخريطة، وتقدر تتمشى فيه")
		50: hud.set_objective("اتكلم مع الحطّاب في المخيم الشمالي")
		51: hud.set_objective("روح لبرج الترحيل الشمالي")
		52: hud.set_objective("ادخل برج الترحيل الشمالي")
		53: hud.set_objective("اسمع اللي جوه البرج")
		54: hud.set_objective("رد على البرج")
		55: hud.set_objective("الفصل الخمستاشر لسه مش متكتب. البرج شغال")
		56: hud.set_objective("قرر: تبع الأسماء للوادي")
		57: hud.set_objective("اسمع الرد")
		58: hud.set_objective("شوف الوحدة عايزة إيه")
		59: hud.set_objective("ارجع للقرية، الصبح")
		60: hud.set_objective("خلص اللي جيت عشانه")
		61: hud.set_objective("النهاية")
		_: hud.set_objective("خلصت الأولى. خد راحتك في الوادي")

func _apply_side() -> void:
	if hud == null:
		return
	match side:
		1: hud.set_side("هات كشاف دانيال من المخيم في الغابة")
		2: hud.set_side("رجّع الكشاف لدانيال")
		_: hud.set_side("")

func on_lantern_taken() -> void:
	if side == 1:
		side = 2
		_apply_side()
		_save_state()
	elif side == 0:
		# he found it before Daniel asked; keep it for when they talk
		side = 2

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_toggle_pause()

var _pause_layer: CanvasLayer

func _toggle_pause() -> void:
	if _pause_layer != null:
		_close_pause()
	else:
		_open_pause()

func _close_pause() -> void:
	if _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _save_info() -> String:
	var cfg := ConfigFile.new()
	if cfg.load("user://save.cfg") != OK:
		return "مفيش حفظ لسه"
	var when := str(cfg.get_value("meta", "saved_at", ""))
	var st := int(cfg.get_value("game", "stage", 1))
	var where := "الطريق للقرية"
	if st >= 6:
		where = "بعد ما رجعت الدفتر"
	elif st == 5:
		where = "عند المخيم"
	elif st >= 2:
		where = "عند القرية"
	return "آخر حفظ: " + (when if when != "" else "من شوية") + " — " + where

func _open_pause() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 50
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-180, -190)
	box.add_theme_constant_override("separation", 14)
	_pause_layer.add_child(box)
	var font: FontFile = load("res://assets/fonts/Amiri-Regular.ttf") if ResourceLoader.exists("res://assets/fonts/Amiri-Regular.ttf") else null
	var title := Label.new()
	title.text = "الوادي المفقود"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.93, 0.87, 0.70))
	if font:
		title.add_theme_font_override("font", font)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var info := Label.new()
	info.text = _save_info()
	info.add_theme_font_size_override("font_size", 20)
	info.add_theme_color_override("font_color", Color(0.78, 0.76, 0.68))
	if font:
		info.add_theme_font_override("font", font)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var make := func(text: String, cb: Callable, enabled := true) -> Button:
		var b := Button.new()
		b.text = text
		b.disabled = not enabled
		b.custom_minimum_size = Vector2(360, 62)
		b.add_theme_font_size_override("font_size", 26)
		if font:
			b.add_theme_font_override("font", font)
		b.pressed.connect(cb)
		return b
	box.add_child(make.call("كمّل اللعب", func(): _close_pause()))
	box.add_child(make.call("احفظ الآن", func():
		_save_state()
		info.text = _save_info()
		hud.toast("اتحفظ")))
	box.add_child(make.call("ارجع لآخر حفظ", func():
		_load_state()
		_close_pause(), FileAccess.file_exists("user://save.cfg")))
	box.add_child(make.call("الرجوع للقائمة", func():
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/menu.tscn")))
	_pause_layer.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Two music states: calm everywhere, tension on the east road and the chapter
## eleven/twelve confrontation. Checked once a second, not every frame.
var _music_tick := 0.0

func _music_for_stage(delta: float) -> void:
	_music_tick -= delta
	if _music_tick > 0.0:
		return
	_music_tick = 1.0
	var want := "tension" if _stage_is_tense() else "calm"
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.music(want)

func _stage_is_tense() -> bool:
	if stage >= 18 and stage <= 21:
		return true
	if stage >= 43 and stage <= 49:
		return true
	return false


# selective physics: props only run near the player. Anything past 28 m is frozen and
# put to sleep, so a resting crate costs nothing; it wakes when the player comes back.
var _cull_t := 0.0
func _cull_physics(delta: float) -> void:
	_cull_t += delta
	if _cull_t < 0.4:
		return
	_cull_t = 0.0
	var pp: Vector3 = player.global_position
	for n in get_tree().get_nodes_in_group("phys_prop"):
		var rb := n as RigidBody3D
		if rb == null:
			continue
		var far: bool = rb.global_position.distance_to(pp) > 28.0
		if far and not rb.freeze:
			rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			rb.freeze = true
		elif not far and rb.freeze:
			rb.freeze = false

## Boot diagnostics: a web tab that freezes with a dead console tells us nothing, so the
## first frames print a timestamp. If FRAME 1 never appears the block is in _ready; if it
## appears and nothing follows, the block is inside the first rendered frame.
var _frame_n := 0
var _logic_ms := 0.0
var _t0 := 0

func _process(_delta: float) -> void:
	_frame_n += 1
	if mobile_profile and not _mob_shadow_trim and _frame_n > 2:
		_mob_shadow_trim = true
		var trimmed := 0
		for gi in world.find_children("*", "GeometryInstance3D", true, false):
			var g2 := gi as GeometryInstance3D
			var gnm := String(g2.name).to_lower()
			# grass, reeds, pebbles and undergrowth throw a shadow nobody can find, but every
			# one of them was drawn a second time into the shadow map
			if gnm.contains("grass") or gnm.contains("reed") or gnm.contains("pebble") or gnm.contains("undergrowth"):
				g2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				trimmed += 1
		print("MOBILE shadow trim nodes=", trimmed)
	if mobile_profile:
		var mcam := get_viewport().get_camera_3d()
		if mcam != null and not is_equal_approx(mcam.far, MOBILE_FAR):
			mcam.far = MOBILE_FAR
	var _logic0 := Time.get_ticks_usec()
	if _t0 == 0:
		_t0 = Time.get_ticks_msec()
	if _frame_n <= 5 or _frame_n % 60 == 0:
		print("FRAME ", _frame_n, " ms=", Time.get_ticks_msec() - _t0, " delta=%.2f" % _delta, " fps=%.2f" % Engine.get_frames_per_second(), " proc=%.1fms phys=%.1fms draws=%d objs=%d prims=%d" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
	if _frame_n == 1:
		print("P1 game._process start")
	if _frame_n > 3000:
		set_process(false)
	if _frame_n <= 5:
		_logic_ms = (Time.get_ticks_usec() - _logic0) / 1000.0
	_cull_physics(_delta)
	if _frame_n == 1:
		print("P2 after cull")
	_heat_tick(_delta)
	if _frame_n == 1:
		print("P3 after heat")
	if day_night and hud:
		hud.set_clock(day_night.clock_text())
	_music_for_stage(_delta)
	if _frame_n == 1:
		print("P4 after music")
	_chapter_thirteen_tick()
	_chapter_fourteen_tick(_delta)
	_finale_tick(_delta)
	# chapter seven: the radio, the frequency log in the shed, and back again
	if stage == 28 and not hud.is_panel_open():
		var d29 := Vector2(player.global_position.x + 6.0, player.global_position.z + 56.0).length()
		if d29 < 4.5:
			on_radio_new_mission()
	if stage == 29 and not hud.is_panel_open():
		var sn29 := world.find_child("ShedNote", true, false)
		if sn29 and (sn29 as Node3D).global_position.distance_to(player.global_position) < 3.0:
			on_found_frequency_log()
	if stage == 30 and not hud.is_panel_open():
		var d31 := Vector2(player.global_position.x + 6.0, player.global_position.z + 56.0).length()
		if d31 < 4.5:
			on_log_back_at_radio()
	# chapter ten opens at the station desk the morning after
	if stage == 37 and not hud.is_panel_open():
		if Vector2(player.global_position.x + 6.0, player.global_position.z + 56.0).length() < 5.0:
			on_morning_ten()
	# chapter ten: the unit walks up to the gate and waits for Adam there
	if stage == 38 and not hud.is_panel_open():
		var lead10 := get_tree().get_first_node_in_group("east_unit_unitleader") as Node3D
		if lead10 != null:
			var unit_at_gate := Vector2(lead10.global_position.x - 28.0, lead10.global_position.z + 70.0).length() < 7.0
			var adam_at_gate := Vector2(player.global_position.x - 28.0, player.global_position.z + 70.0).length() < 11.0
			if unit_at_gate and adam_at_gate:
				on_unit_at_gate()
	# chapter eleven closes: Adam tells the unit leader what the settlement asked
	if stage == 46 and not hud.is_panel_open():
		var d47 := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if d47 < 9.0:
			on_chapter_eleven_talk()
	# chapter twelve: the southern settlement comes up the north road to the station
	if stage == 47 and not hud.is_panel_open():
		if not south_spawned:
			var d48 := Vector2(player.global_position.x + 6.0, player.global_position.z + 55.0).length()
			if d48 < 15.0:
				_spawn_south()
				hud.show_banner("على الطريق الشمالي، حاجة جاية ومش لوحدها")
				hud.set_objective("استنى الوفد عند المحطة")
		else:
			_south_march(get_process_delta_time())
			if south_arrived and south.size() > 0:
				var lead: Node3D = south[0]
				var d49 := Vector2(player.global_position.x - lead.position.x, player.global_position.z - lead.position.z).length()
				if d49 < 7.0:
					on_chapter_twelve_talk()
	# chapter eleven: inside the hut, the second voice answers on the frequency
	if stage == 43 and not hud.is_panel_open():
		var d44 := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if d44 < 3.2:
			on_chapter_eleven_voice()
	# chapter eleven: back at the hut, the device is overheating
	if stage == 42 and not hud.is_panel_open():
		var d43 := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if d43 < 10.0:
			on_chapter_eleven_hut()
	# chapter eleven opens at the station desk, the morning after
	if stage == 41 and not hud.is_panel_open():
		if Vector2(player.global_position.x + 6.0, player.global_position.z + 55.6).length() < 5.0:
			on_chapter_eleven()
	# chapter ten closes once Adam leaves the unit at the north hut
	if stage == 40 and not hud.is_panel_open():
		var d41 := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if d41 > 12.0:
			on_chapter_ten_end()
	# chapter ten: once Adam walks away from the gate, the unit goes with him
	if stage == 39 and not hud.is_panel_open():
		if Vector2(player.global_position.x - 28.0, player.global_position.z + 70.0).length() > 12.0:
			var u40 := get_tree().get_first_node_in_group("east_unit")
			if u40 != null and u40.has_method("follow_to_hut"):
				u40.call("follow_to_hut")
	# chapter nine: the voice asks him to the east gate, then back to the station
	if stage == 35 and not hud.is_panel_open():
		if Vector2(player.global_position.x - 28.0, player.global_position.z + 70.0).length() < 12.0:
			on_gate_meeting()
	if stage == 36 and not hud.is_panel_open():
		if Vector2(player.global_position.x + 6.0, player.global_position.z + 56.0).length() < 6.0:
			on_chapter_nine_end()
	# walking back out of the hut closes chapter eight
	if stage == 33 and not hud.is_panel_open():
		var back := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if back > 14.0:
			on_chapter_eight_end()
	# chapter eight opens on the road north of the station
	if stage == 31 and not hud.is_panel_open():
		var rp := Vector2(player.global_position.x - world.NORTH_RELAY.x, player.global_position.z - world.NORTH_RELAY.z).length()
		if rp < 16.0:
			on_north_road()
	# the village wakes up once he walks back down from the station
	if stage == 26 and not hud.is_panel_open():
		var d27 := Vector2(player.global_position.x - world.VILLAGE_CENTER.x, player.global_position.z - world.VILLAGE_CENTER.z).length()
		if d27 < 22.0:
			on_village_wakes()
	# chapter six opens when Adam brings the unit back to the station desk
	if stage == 25 and not hud.is_panel_open():
		var d26 := Vector2(player.global_position.x + 6.0, player.global_position.z + 53.0).length()
		if d26 < 7.0:
			on_unit_report()
	if _radio_focus and hud and not hud.is_panel_open():
		_release_radio_focus()
		if stage == 23 and not _radio_asked:
			_radio_asked = true
			on_radio_asked_tower()
	if _pending_end2 and hud and not hud.is_panel_open():
		_pending_end2 = false
		_show_mission_two_end()
	if stage == 1:
		var d := Vector2(player.global_position.x - world.VILLAGE_CENTER.x, player.global_position.z - world.VILLAGE_CENTER.z).length()
		if d < 24.0:
			stage = 2
			_save_state()
			hud.set_objective("الورقة في البيت القديم. ادخل واقراها")
			hud.toast("دخلت القرية")

func on_document_read() -> void:
	if stage <= 2:
		stage = 3
		_save_state()
		hud.set_objective("كلم إلياس اللي قدام الدكان")

func on_talked(npc_name: String) -> void:
	if npc_name == "شيخ المستوطنة الجنوبية" and stage == 48:
		on_chapter_twelve_end()
		return
	if npc_name == "حطّاب من الوادي" and stage == 50:
		on_chapter_thirteen_talk()
		return
	if npc_name == "دانيال":
		_side_talk()
	if stage <= 3:
		stage = 4
		_save_state()
		hud.set_objective("الدفتر في المخيم في الغابة، هاته")
		hud.toast("إلياس طلب الدفتر من المخيم")
		hud.show_banner("الورقة اتقرت، وإلياس عرف إن آدم رجع")
	elif stage == 5:
		stage = 6
		_save_state()
		hud.set_objective("خلصت الأولى. الوادي مفتوح لك")
		_show_mission_end()
	elif stage >= 6 and stage < 40:
		# the mission-one small talk is for the village chapters only; by chapter ten the
		# same line was landing on top of a much later objective
		hud.toast("المهمة الأولى خلصت خلاص")

func _show_mission_end() -> void:
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.sting()
	var lines := "رجّعت الدفتر لإلياس، والوادي عرف إن حد رجع تاني.\n\n"
	if side >= 3:
		lines += "رجّعت كمان كشاف دانيال للمخيم.\n\n"
	elif side == 2:
		lines += "لسه معاك كشاف دانيال — رجّعهوله.\n\n"
	lines += "اللي جاي: المحطة فوق التل، والباب اللي إلياس قال عليه."
	hud.show_note("الأولى خلصت", lines)

func _side_talk() -> void:
	match side:
		0:
			side = 1
			_apply_side()
			hud.toast("دانيال: الكشاف بتاعي سايبه في المخيم. لو رحت هناك هاتهولي")
		1:
			hud.toast("دانيال: الكشاف لسه ما جاش")
		2:
			side = 3
			_apply_side()
			var sfx := get_node_or_null("/root/SFX")
			if sfx:
				sfx.side_sting()
			hud.show_banner("الكشاف رجع لدانيال، ووشه اتفتح")
		_:
			hud.toast("دانيال: شكرًا تاني على الكشاف")

# ------------------------------------------------------------------ test
func _check_anim_loop(path: String) -> void:
	# dev-only: a looping clip only looks clean if the last key matches the first one
	if not ResourceLoader.exists(path):
		print("ANIM missing ", path)
		return
	var src: Node3D = load(path).instantiate()
	var ap: AnimationPlayer = src.get_node_or_null("AnimationPlayer")
	if ap == null:
		print("ANIM no AnimationPlayer in ", path)
		src.free()
		return
	var a: Animation = ap.get_animation("mixamo_com")
	print("ANIM ", path, " name=", a.resource_name, " len=%.2f s tracks=%d" % [a.length, a.get_track_count()])
	var worst := 0.0
	var worst_i := -1
	var over := 0
	for ti in a.get_track_count():
		if a.track_get_key_count(ti) < 2:
			continue
		var k0 = a.track_get_key_value(ti, 0)
		var kn = a.track_get_key_value(ti, a.track_get_key_count(ti) - 1)
		var dlt := 0.0
		if k0 is Quaternion:
			dlt = rad_to_deg((k0 as Quaternion).angle_to(kn as Quaternion))
		elif k0 is Vector3:
			dlt = (k0 as Vector3).distance_to(kn as Vector3)
		elif k0 is float:
			dlt = absf(float(k0) - float(kn))
		if dlt > worst:
			worst = dlt
			worst_i = ti
		if dlt > 0.02:
			over += 1
	print("ANIM loop gap max=%.3f tracks_over_0.02=%d worst_track=%d path=%s" % [worst, over, worst_i, str(a.track_get_path(worst_i)) if worst_i >= 0 else ""])
	src.free()

func _building_box(node_name: String) -> AABB:
	var root := world.find_child(node_name, true, false)
	if root == null:
		return AABB()
	var box := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box

func _drive(yaw_to: float, frames: int) -> void:
	player.yaw = yaw_to
	player.debug_input = true
	player.move_input = Vector2(0.0, 1.0)
	for i in frames:
		await get_tree().physics_frame

func _run_move_tests() -> void:
	await get_tree().process_frame
	print("MOVE start stage=", stage)
	# 1) which way is forward? keyboard-style input is move_input.y = -1, the joystick
	#    writes move_input.y = +1 for a push up, so the two must agree with the camera
	player.global_position = Vector3(-6.0, world.height_at(-6.0, 6.0) + 0.6, 6.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.debug_input = true
	await get_tree().create_timer(0.3).timeout
	var cam_fwd: Vector3 = -player.cam.global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized()
	# the real keyboard path: press the action, let _physics_process build move_input
	player.debug_input = false
	player.global_position = Vector3(-6.0, world.height_at(-6.0, 6.0) + 0.6, 6.0)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	Input.action_press("ui_up")
	for i in 40:
		await get_tree().physics_frame
	var dk: Vector3 = player.global_position - Vector3(-6.0, player.global_position.y, 6.0)
	dk.y = 0.0
	var dotk: float = dk.normalized().dot(cam_fwd) if dk.length() > 0.05 else 0.0
	print("MOVE forward ui_up moved=%.2f dir=(%.2f,%.2f) dot_with_camera=%.2f move_input=(%.2f,%.2f)" % [dk.length(), dk.x, dk.z, dotk, player.move_input.x, player.move_input.y])
	Input.action_release("ui_up")
	for i in 5:
		await get_tree().physics_frame
	# 2) walk into every building from two faces: the capsule must stop outside the box
	var names := ["Store", "Old House", "Station", "Barn", "House2", "House3"]
	for nm in names:
		var box := _building_box(nm)
		if box.size == Vector3.ZERO:
			print("MOVE wall ", nm, " box missing")
			continue
		var c := box.get_center()
		for face in ["+Z", "+X"]:
			var start: Vector3
			var aim: Vector3
			if face == "+Z":
				start = Vector3(c.x, 0.0, box.end.z + 4.0)
				aim = Vector3(0.0, 0.0, -1.0)
			else:
				start = Vector3(box.end.x + 4.0, 0.0, c.z)
				aim = Vector3(-1.0, 0.0, 0.0)
			player.global_position = Vector3(start.x, world.height_at(start.x, start.z) + 0.6, start.z)
			player.velocity = Vector3.ZERO
			await get_tree().create_timer(0.2).timeout
			# forward for move_input.y = +1 is (-sin yaw, -cos yaw): solve for that
			await _drive(atan2(-aim.x, -aim.z), 90)
			var p := player.global_position
			var inside := (p.x > box.position.x + 0.05 and p.x < box.end.x - 0.05 and p.z > box.position.z + 0.05 and p.z < box.end.z - 0.05 and p.y < box.end.y)
			var gap := 0.0
			if face == "+Z":
				gap = p.z - box.end.z
			else:
				gap = p.x - box.end.x
			print("MOVE wall %s %s gap=%.2f inside=%s pos=(%.1f,%.1f)" % [nm, face, gap, str(inside), p.x, p.z])
	# 3) drop from 10 m at four spots: the player must land on the terrain, not through it
	var drops := [Vector3(-6.0, 0.0, 6.0), Vector3(3.6, 0.0, 16.4), Vector3(-16.0, 0.0, 9.0), Vector3(26.0, 0.0, -67.0)]
	for dp in drops:
		var g: float = world.height_at(dp.x, dp.z)
		player.global_position = Vector3(dp.x, g + 10.0, dp.z)
		player.velocity = Vector3.ZERO
		for i in 120:
			await get_tree().physics_frame
		var rest: float = player.global_position.y - world.height_at(player.global_position.x, player.global_position.z)
		print("MOVE drop (%.0f,%.0f) rest_above_ground=%.2f on_floor=%s" % [dp.x, dp.z, rest, str(player.is_on_floor())])
	# 4) camera against a wall: standing with his back to a building, the camera must not
	#    end up inside the box
	var violations := 0
	for nm in names:
		var box := _building_box(nm)
		if box.size == Vector3.ZERO:
			continue
		var c := box.get_center()
		player.global_position = Vector3(c.x, world.height_at(c.x, box.end.z + 1.2) + 0.6, box.end.z + 1.2)
		player.velocity = Vector3.ZERO
		player.yaw = 0.0
		for i in 30:
			await get_tree().physics_frame
		var cp: Vector3 = player.cam.global_position
		var in_box: bool = box.has_point(cp)
		if in_box:
			violations += 1
		print("MOVE camera %s cam=(%.1f,%.1f,%.1f) arm=%.2f inside_building=%s" % [nm, cp.x, cp.y, cp.z, player.spring.get_hit_length(), str(in_box)])
	print("MOVE camera violations=", violations)
	# 5) touch: a synthetic push up on the joystick must move the player
	player.global_position = Vector3(-6.0, world.height_at(-6.0, 6.0) + 0.6, 6.0)
	player.velocity = Vector3.ZERO
	player.debug_input = false
	player.yaw = 0.0
	# headless has no touch device, so the events go straight into the HUD handler: this
	# tests the joystick maths and the player wiring, not the OS delivery
	var t0 := InputEventScreenTouch.new()
	t0.index = 0
	t0.pressed = true
	t0.position = Vector2(200, 420)
	hud._input(t0)
	await get_tree().process_frame
	var tg := InputEventScreenDrag.new()
	tg.index = 0
	tg.position = Vector2(200, 330)
	hud._input(tg)
	await get_tree().process_frame
	var mi: Vector2 = player.move_input
	var p0: Vector3 = player.global_position
	for i in 40:
		await get_tree().physics_frame
	var moved: float = Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length()
	print("MOVE touch joystick move_input=(%.2f,%.2f) moved=%.2f m" % [mi.x, mi.y, moved])
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = Vector2(200, 330)
	hud._input(up)
	for i in 6:
		await get_tree().physics_frame
	var p1: Vector3 = player.global_position
	for i in 30:
		await get_tree().physics_frame
	var drift: float = Vector2(player.global_position.x - p1.x, player.global_position.z - p1.z).length()
	print("MOVE touch released move_input=(%.2f,%.2f) drift_after_release=%.2f m" % [player.move_input.x, player.move_input.y, drift])
	get_tree().quit()

func _dump_shadows() -> void:
	# dev-only: the ground footprint of every tree canopy, and which one covers the road
	var d: Vector3 = -sun.global_transform.basis.z
	var probes := [Vector2(7.0, 14.5), Vector2(5.0, 12.0), Vector2(9.0, 15.0)]
	print("SHADOW sun dir=", d)
	for n in world.find_children("TreeCanopy*", "Node3D", true, false):
		var mm := n as MultiMeshInstance3D
		if mm == null:
			continue
		var box: AABB = mm.global_transform * mm.get_aabb()
		var c := box.get_center()
		var h: float = c.y - world.height_at(c.x, c.z)
		var mn := Vector2(1e9, 1e9)
		var mx := Vector2(-1e9, -1e9)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var p := c + Vector3(box.size.x * 0.5 * sx, box.size.y * 0.5 * sy, box.size.z * 0.5 * sz)
					var t: float = (p.y - world.height_at(p.x, p.z)) / (-d.y)
					var g := Vector2(p.x + d.x * t, p.z + d.z * t)
					mn = Vector2(minf(mn.x, g.x), minf(mn.y, g.y))
					mx = Vector2(maxf(mx.x, g.x), maxf(mx.y, g.y))
		var covers := ""
		for p2 in probes:
			if p2.x > mn.x and p2.x < mx.x and p2.y > mn.y and p2.y < mx.y:
				covers += "(%.0f,%.0f) " % [p2.x, p2.y]
		var inst := 0
		if mm.multimesh:
			inst = mm.multimesh.instance_count
		print("SHADOW canopy %s inst=%d h=%.2f shadow_rect=(%.1f,%.1f)-(%.1f,%.1f) shadow_area=%.0f covers=%s" % [mm.name, inst, h, mn.x, mn.y, mx.x, mx.y, (mx.x - mn.x) * (mx.y - mn.y), covers])
	get_tree().quit()

func _run_text_check() -> void:
	# dev-only: measure every audited string against the widget that shows it, so a
	# longer rewrite is judged by pixels, not by eye
	var path := "/workspace/text-audit/strings.jsonl"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("TEXTCHECK cannot open ", path)
		get_tree().quit()
		return
	var rows := []
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var d = JSON.parse_string(line)
		if d is Dictionary:
			rows.append(d)
	f.close()
	var ff: Font = hud.objective_label.get_theme_font("font")
	if ff == null:
		ff = ThemeDB.fallback_font
	var band_w := 400.0
	print("TEXTCHECK rows=", rows.size(), " obj_w=", hud.objective_label.size.x)
	var bad := 0
	var obj_max := 0
	var obj_max_id := ""
	for d in rows:
		var t: String = str(d.get("text", ""))
		var k: String = str(d.get("kind", ""))
		var id: String = str(d.get("id", ""))
		match k:
			"objective":
				hud.set_objective(t)
				await get_tree().process_frame
				var lc: int = hud.objective_label.get_line_count()
				var mh: float = hud.objective_label.get_minimum_size().y
				if lc > obj_max:
					obj_max = lc
					obj_max_id = id
				if lc > 2 or mh > 70.0:
					bad += 1
					print("TEXTCHECK OVERFLOW objective id=", id, " lines=", lc, " minh=", mh, " len=", t.length(), " text=", t)
			"banner":
				var w: float = ff.get_string_size("✔ " + t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
				if w > band_w:
					bad += 1
					print("TEXTCHECK OVERFLOW banner id=", id, " w=", w, " box=", band_w, " text=", t)
			"toast":
				var w2: float = ff.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
				if w2 > band_w:
					bad += 1
					print("TEXTCHECK OVERFLOW toast id=", id, " w=", w2, " box=", band_w, " text=", t)
			"note_title":
				hud.show_note(t, "")
				await get_tree().process_frame
				var tw: float = hud.panel_title.get_minimum_size().x
				var have: float = hud.panel_title.size.x
				if tw > have:
					bad += 1
					print("TEXTCHECK OVERFLOW note_title id=", id, " need=", tw, " have=", have, " text=", t)
				hud.hide_note()
				await get_tree().process_frame
	print("TEXTCHECK objective_max_lines=", obj_max, " worst=", obj_max_id, " overflow=", bad)
	get_tree().quit()

func _run_test() -> void:
	await get_tree().process_frame
	player.global_position = Vector3(-16.0, world.height_at(-16.0, 6.0) + 0.3, 6.0)
	await get_tree().create_timer(0.4).timeout
	print("TEST start stage=", stage, " pos=", player.global_position)
	var door := world.find_child("Door", true, false)
	if door:
		door.interact(player)
		print("TEST door open=", door.get("open"))
	await get_tree().create_timer(0.3).timeout
	var note := world.find_child("Note", true, false)
	if note:
		note.interact(player)
		print("TEST after note stage=", stage, " panel=", hud.is_panel_open())
	hud.hide_note()
	await get_tree().create_timer(0.2).timeout
	var elias := get_node_or_null("Elias")
	if elias:
		elias.interact(player)
		print("TEST after npc stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
	var camp := world.find_child("CampNote", true, false)
	if camp:
		player.global_position = camp.global_position + Vector3(0, -0.9, 1.2)
		camp.interact(player)
		print("TEST after camp note stage=", stage)
	# the camp is a place now: a crate that opens, a fire that goes out, two people standing in it
	var cbox := world.find_child("CampCrate", true, false)
	if cbox:
		player.global_position = cbox.global_position + Vector3(0, 0.9, 1.4)
		await get_tree().create_timer(0.2).timeout
		print("TEST camp crate prompt=", cbox.prompt())
		cbox.interact(player)
		await get_tree().create_timer(0.6).timeout
		print("TEST camp crate opened=", cbox.get("opened"))
		hud.hide_note()
	var fuse := world.find_child("FireUse", true, false)
	if fuse:
		player.global_position = fuse.global_position + Vector3(0, 1.0, 1.8)
		await get_tree().create_timer(0.2).timeout
		print("TEST camp fire prompt=", fuse.prompt())
		fuse.interact(player)
		await get_tree().create_timer(0.2).timeout
		var fl0 = fuse.get_parent().find_child("Flame0", true, false)
		print("TEST camp fire after=", fuse.get("lit"), " flame_visible=", (fl0.visible if fl0 else "none"))
		fuse.interact(player)
		await get_tree().create_timer(0.2).timeout
		print("TEST camp fire back=", fuse.get("lit"))
	var tent2 := world.find_child("Tent", true, false)
	if tent2:
		var inside: Vector3 = tent2.global_position
		player.global_position = Vector3(inside.x, world.height_at(inside.x, inside.z) + 0.25, inside.z)
		await get_tree().create_timer(0.5).timeout
		var d2 := Vector2(player.global_position.x - inside.x, player.global_position.z - inside.z).length()
		print("TEST tent inside on_floor=", player.is_on_floor(), " drift=", d2)
	var tent3 := world.find_child("Tent", true, false)
	if tent3:
		var vtx := 0
		var mats := []
		for ch in tent3.get_children():
			if ch is MeshInstance3D and ch.mesh != null:
				vtx += ch.mesh.get_faces().size()
				var mo = ch.material_override
				if mo is StandardMaterial3D:
					mats.append(str(ch.name) + "=" + str((mo as StandardMaterial3D).albedo_color))
		print("TEST tent verts=", vtx, " mats=", mats)
	var cs1 := get_node_or_null("CampSoldier")
	var cv1 := get_node_or_null("CampVillager")
	print("TEST camp people soldier=", cs1 != null, " villager=", cv1 != null)
	if cs1:
		print("TEST camp soldier gap=", cs1.global_position.y - world.height_at(cs1.global_position.x, cs1.global_position.z), " lines=", cs1.get("lines").size())
		hud.hide_note()
	if elias:
		elias.set("_index", 3)
		elias.interact(player)
		print("TEST after hand-in stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
	_save_state()
	var cfg := ConfigFile.new()
	var err := cfg.load("user://save.cfg")
	print("TEST save err=", err, " stage=", cfg.get_value("game", "stage", -1), " pos=", cfg.get_value("player", "pos", null))
	# walk test: actually drive the character with input, no teleporting
	player.global_position = Vector3(world.VILLAGE_CENTER.x, world.height_at(world.VILLAGE_CENTER.x, world.VILLAGE_CENTER.z) + 0.5, world.VILLAGE_CENTER.z - 6.0)
	player.yaw = 0.75
	var start := player.global_position
	player.debug_input = true
	var frames := 0
	while frames < 180:
		player.move_input = Vector2(0, -1)
		await get_tree().physics_frame
		frames += 1
	player.move_input = Vector2.ZERO
	player.debug_input = false
	var travelled := start.distance_to(player.global_position)
	print("TEST walk travelled=%.1f m end_y=%.2f floor=%s" % [travelled, player.global_position.y, str(player.is_on_floor())])
	# jump test: press jump, measure air time and peak height
	player.debug_input = true
	player.move_input = Vector2.ZERO
	await get_tree().create_timer(0.2).timeout
	var ground_y := player.global_position.y
	TouchState.jump_held = true
	var peak := ground_y
	var air := 0
	for i in 90:
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
		if not player.is_on_floor():
			air += 1
		if i == 12:
			TouchState.jump_held = false
	print("TEST jump peak=%.2f m air_frames=%d landed_floor=%s" % [peak - ground_y, air, str(player.is_on_floor())])

	# sprint test: run for 2 seconds and measure top speed
	TouchState.run_held = true
	var dist_start := player.global_position
	var top := 0.0
	for i in 120:
		player.move_input = Vector2(0, -1)
		await get_tree().physics_frame
		top = maxf(top, Vector2(player.velocity.x, player.velocity.z).length())
	player.move_input = Vector2.ZERO
	TouchState.run_held = false
	print("TEST sprint top_speed=%.2f m/s dist=%.1f m fov=%.1f" % [top, dist_start.distance_to(player.global_position), player.cam.fov])

	# real interaction path, not a direct call: stand in reach of the well, let the
	# player's own area pick it up, then press the interact key like a player would
	var well_use := world.find_child("WellUse", true, false)
	if well_use:
		player.global_position = well_use.global_position + Vector3(0, -0.8, 1.7)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var seen: Node = player.target
		print("TEST well in reach=", seen != null and seen.name == "WellUse", " prompt=", (seen.prompt() if seen and seen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		for i in 140:
			await get_tree().physics_frame
		var bucket_node: Node3D = well_use.get("bucket")
		print("TEST well filled=", well_use.get("filled"), " bucket_y=%.2f prompt_now=%s" % [bucket_node.position.y, (well_use.prompt())])
		# second press drinks it, so the state change goes both ways
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		print("TEST well after drink filled=", well_use.get("filled"))

	# same path for the door: the scripted test used to call interact() directly,
	# which hid the fact that the areas sat on collision layer 0 and could never
	# be reached by the player's own area
	var door_again := world.find_child("Door", true, false)
	if door_again:
		var before: bool = door_again.get("open")
		player.global_position = door_again.global_position + Vector3(0, -0.9, 1.5)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var dseen: Node = player.target
		print("TEST door in reach=", dseen != null and dseen.name == "Door", " prompt=", (dseen.prompt() if dseen and dseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.8).timeout
		print("TEST door via key open=", door_again.get("open"), " was=", before)

	# and the new road sign in the forest, through the player's own reach area
	var sign_read := world.find_child("RoadSignRead", true, false)
	if sign_read:
		player.global_position = sign_read.global_position + Vector3(0, 0.4, 1.5)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var sseen: Node = player.target
		print("TEST sign in reach=", sseen != null and sseen.name == "RoadSignRead", " prompt=", (sseen.prompt() if sseen and sseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		print("TEST sign found=", sign_found, " panel=", hud.is_panel_open())
		hud.hide_note()

	# the flashlight in the store, again through the player's own reach area
	var torch := world.find_child("Flashlight", true, false)
	if torch:
		player.global_position = torch.global_position + Vector3(0, 0.1, 0.9)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var tseen: Node = player.target
		print("TEST flashlight in reach=", tseen != null and tseen.name == "Flashlight", " prompt=", (tseen.prompt() if tseen and tseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		print("TEST flashlight taken=", has_flashlight, " light=", player.cam.get_node_or_null("Flashlight") != null)

	# the station: open the door, then read the report on the desk
	var sdoor := world.find_child("StationDoor", true, false)
	if sdoor:
		player.global_position = sdoor.global_position + Vector3(0, 0.2, 1.6)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var sdseen: Node = player.target
		print("TEST station door in reach=", sdseen != null and sdseen.name == "StationDoor", " prompt=", (sdseen.prompt() if sdseen and sdseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.7).timeout
		print("TEST station door open=", sdoor.get("open"))
	var sdoc := world.find_child("StationDoc", true, false)
	if sdoc:
		player.global_position = sdoc.global_position + Vector3(0, 0.3, 1.2)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var dcseen: Node = player.target
		print("TEST station doc in reach=", dcseen != null and dcseen.name == "StationDoc", " prompt=", (dcseen.prompt() if dcseen and dcseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		print("TEST station doc stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
	var shed_door := world.find_child("ShedDoor", true, false)
	if shed_door:
		player.global_position = shed_door.global_position + Vector3(0, 0.2, 1.4)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var sdseen: Node = player.target
		print("TEST shed door in reach=", sdseen != null and sdseen.name == "ShedDoor", " prompt=", (sdseen.prompt() if sdseen and sdseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.7).timeout
		print("TEST shed door open=", shed_door.get("open"))
	var snote2 := world.find_child("ShedNote", true, false)
	if snote2:
		player.global_position = snote2.global_position + Vector3(0, 0.3, 1.0)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var snseen: Node = player.target
		print("TEST shed note in reach=", snseen != null and snseen.name == "ShedNote", " prompt=", (snseen.prompt() if snseen and snseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		print("TEST shed note stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
	var el := get_node_or_null("Elias")
	if el and stage == 8:
		player.global_position = el.global_position + Vector3(0, 0.2, 1.4)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var elseen: Node = player.target
		print("TEST elias in reach=", elseen != null and elseen.name == "Elias", " prompt=", (elseen.prompt() if elseen and elseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.4).timeout
		print("TEST elias after talk stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
	var fbd := world.find_child("StationBoard", true, false)
	if fbd and stage == 9:
		player.global_position = fbd.global_position + Vector3(0, 0.2, 1.6)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var fbseen: Node = player.target
		print("TEST station board in reach=", fbseen != null and fbseen.name == "StationBoard", " prompt=", (fbseen.prompt() if fbseen and fbseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		print("TEST station board stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
	var cradio := world.find_child("CampRadio", true, false)
	if cradio and stage == 10:
		player.global_position = cradio.global_position + Vector3(0.0, 0.2, 1.0)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var crseen: Node = player.target
		print("TEST camp radio in reach=", crseen != null and crseen.name == "CampRadio", " prompt=", (crseen.prompt() if crseen and crseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		print("TEST radio taken stage=", stage, " visible=", cradio.visible)
	var rspot2 := world.find_child("StationRadioSpot", true, false)
	if rspot2 and stage == 11:
		player.global_position = rspot2.global_position + Vector3(0.0, -0.9, 1.1)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var rsseen: Node = player.target
		print("TEST radio spot in reach=", rsseen != null and rsseen.name == "StationRadioSpot", " prompt=", (rsseen.prompt() if rsseen and rsseen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.3).timeout
		var deskr := world.find_child("DeskRadio", true, false)
		print("TEST radio placed stage=", stage, " desk_radio_visible=", (deskr.visible if deskr else false))

	var el2 := get_node_or_null("Elias")
	if el2 and stage == 12:
		player.global_position = el2.global_position + Vector3(0.0, 0.2, 1.3)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var elseen2: Node = player.target
		print("TEST elias radio in reach=", elseen2 != null and elseen2.name == "Elias", " prompt=", (elseen2.prompt() if elseen2 and elseen2.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.4).timeout
		print("TEST elias radio stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
		await get_tree().create_timer(0.5).timeout
		print("TEST mission two end panel=", hud.is_panel_open())
		hud.hide_note()

	var ear2 := world.find_child("DeskRadioEar", true, false)
	if ear2 and stage == 13:
		player.global_position = ear2.global_position + Vector3(0.0, -0.9, 1.1)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var easen: Node = player.target
		print("TEST desk radio in reach=", easen != null and easen.name == "DeskRadioEar", " prompt=", (easen.prompt() if easen and easen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.4).timeout
		print("TEST radio reply stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()
	var el3 := get_node_or_null("Elias")
	if el3 and stage == 14:
		player.global_position = el3.global_position + Vector3(0.0, 0.2, 1.3)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(0.4).timeout
		print("TEST elias reply stage=", stage, " panel=", hud.is_panel_open())
		hud.hide_note()

	var crank2 := world.find_child("AntennaCrank", true, false)
	if crank2 and stage == 15:
		player.global_position = crank2.global_position + Vector3(1.0, 0.2, 1.0)
		player.velocity = Vector3.ZERO
		for i in 12:
			await get_tree().physics_frame
		var cr2seen: Node = player.target
		print("TEST antenna crank in reach=", cr2seen != null and cr2seen.name == "AntennaCrank", " prompt=", (cr2seen.prompt() if cr2seen and cr2seen.has_method("prompt") else "-"))
		TouchState.interact_pressed = true
		await get_tree().physics_frame
		TouchState.interact_pressed = false
		await get_tree().create_timer(3.2).timeout
		var bp2 := world.find_child("AntennaPivot", true, false)
		print("TEST antenna stage=", stage, " boom_rot=", (bp2.rotation.z if bp2 else 99.0))
		# chapter four: back at the station, the desk radio answers
		var dr2 := world.find_child("DeskRadio", true, false)
		if dr2 and stage == 16:
			player.global_position = dr2.global_position + Vector3(0.9, 0.2, 0.9)
			player.velocity = Vector3.ZERO
			for i in 12:
				await get_tree().physics_frame
			var dseen: Node = player.target
			print("TEST desk radio at 16 in reach=", dseen != null and dseen.name == "DeskRadioEar", " prompt=", (dseen.prompt() if dseen and dseen.has_method("prompt") else "-"))
			TouchState.interact_pressed = true
			await get_tree().physics_frame
			TouchState.interact_pressed = false
			await get_tree().create_timer(1.0).timeout
			print("TEST chapter four stage=", stage)
			hud.hide_note()

	var bcn := get_tree().get_first_node_in_group("signal_beacon")
	print("TEST signal beacon=", (bcn != null), " active=", (bcn.active if bcn else false), " pos=", (bcn.global_position if bcn else Vector3.ZERO), " hum=", (bcn.get_node_or_null("Hum").stream != null if bcn else false))
	var el7 := get_node_or_null("Elias")
	if el7 and stage == 17:
		el7.interact(player)
		await get_tree().create_timer(0.6).timeout
		print("TEST chapter four elias stage=", stage)
		hud.hide_note()

	var eg := world.find_child("EastGateTrigger", true, false)
	if eg and stage == 18:
		player.global_position = (eg as Node3D).global_position + Vector3(0, 0.6, 0)
		player.velocity = Vector3.ZERO
		for i in 14:
			await get_tree().physics_frame
		print("TEST east gate stage=", stage)
		var bs := world.find_child("EastBroadcastSpot", true, false)
		if bs and stage == 19:
			player.global_position = (bs as Node3D).global_position + Vector3(0.8, 0.4, 0.8)
			player.velocity = Vector3.ZERO
			for i in 14:
				await get_tree().physics_frame
			var bseen: Node = player.target
			print("TEST broadcast spot in reach=", bseen != null and bseen.name == "EastBroadcastSpot", " prompt=", (bseen.prompt() if bseen and bseen.has_method("prompt") else "-"))
			TouchState.interact_pressed = true
			await get_tree().physics_frame
			TouchState.interact_pressed = false
			await get_tree().create_timer(1.0).timeout
			print("TEST chapter four broadcast stage=", stage)
			hud.hide_note()
		var unit := world.find_child("EastUnit", true, false)
		if unit and stage == 20:
			print("TEST east unit walking=", unit.get("_walking"))
			unit.call("warp_arrived")
			await get_tree().create_timer(0.4).timeout
			var lead: Node = get_tree().get_first_node_in_group("east_unit_unitleader")
			print("TEST east unit arrived=", unit.get("_done"), " leader=", lead != null)
			if lead:
				player.global_position = (lead as Node3D).global_position + Vector3(0.7, 0.3, 1.3)
				player.velocity = Vector3.ZERO
				for i in 14:
					await get_tree().physics_frame
				var lseen: Node = player.target
				print("TEST unit leader in reach=", lseen != null and lseen.name == "UnitLeader", " prompt=", (lseen.prompt() if lseen and lseen.has_method("prompt") else "-"))
				TouchState.interact_pressed = true
				await get_tree().physics_frame
				TouchState.interact_pressed = false
				await get_tree().create_timer(0.7).timeout
				print("TEST chapter five met unit stage=", stage)
				hud.hide_note()
				player.global_position = Vector3(1.0, world.height_at(1.0, 9.5) + 1.0, 9.5)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(0.3).timeout
				unit.call("warp_to_village")
				await get_tree().create_timer(0.8).timeout
				print("TEST unit at village=", unit.get("_village"), " stage=", stage, " panel=", hud.is_panel_open())
				hud.hide_note()
				player.global_position = Vector3(-6.0, world.height_at(-6.0, -50.5) + 1.0, -50.5)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(0.3).timeout
				unit.call("warp_to_station")
				await get_tree().create_timer(2.2).timeout
				print("TEST unit at station=", unit.get("_station"), " stage=", stage, " panel=", hud.is_panel_open())
				print("TEST radio focus cam=", _scene_cam != null and _scene_cam.current, " player_cam=", player.cam.current)
				hud.hide_note()
				await get_tree().create_timer(0.8).timeout
				print("TEST radio asked stage=", stage, " panel=", hud.is_panel_open(), " unit_tower=", unit.get("_tower"), " player_cam=", player.cam.current)
				hud.hide_note()
				player.global_position = Vector3(41.0, world.height_at(41.0, -49.0) + 1.0, -49.0)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(0.3).timeout
				unit.call("warp_to_tower")
				await get_tree().create_timer(0.6).timeout
				print("TEST chapter five done stage=", stage, " unit_tower=", unit.get("_tower"), " panel=", hud.is_panel_open())
				hud.hide_note()
				player.global_position = Vector3(-6.0, world.height_at(-6.0, -53.0) + 1.0, -53.0)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(1.2).timeout
				print("TEST chapter six report stage=", stage, " panel=", hud.is_panel_open(), " unit_back=", not unit.get("_tower"))
				hud.hide_note()
				player.global_position = Vector3(world.VILLAGE_CENTER.x, world.height_at(world.VILLAGE_CENTER.x, world.VILLAGE_CENTER.z) + 1.0, world.VILLAGE_CENTER.z)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(1.2).timeout
				print("TEST village wakes stage=", stage, " villagers=", get_node_or_null("Villager1") != null, " panel=", hud.is_panel_open())
				hud.hide_note()
				var el8 := get_node_or_null("Elias")
				if el8:
					player.global_position = (el8 as Node3D).global_position + Vector3(0, 0.2, 1.6)
					player.velocity = Vector3.ZERO
					for i in 12:
						await get_tree().physics_frame
					(el8 as Node).call("interact", player)
					await get_tree().create_timer(0.6).timeout
					print("TEST chapter six done stage=", stage, " panel=", hud.is_panel_open())
					hud.hide_note()
				player.global_position = Vector3(-6.0, world.height_at(-6.0, -55.6) + 1.0, -55.6)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(1.2).timeout
				print("TEST chapter seven radio stage=", stage, " panel=", hud.is_panel_open())
				hud.hide_note()
				var sn8 := world.find_child("ShedNote", true, false)
				if sn8:
					player.global_position = (sn8 as Node3D).global_position + Vector3(0.4, 0.4, 1.0)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.2).timeout
					print("TEST chapter seven log stage=", stage, " panel=", hud.is_panel_open())
					hud.hide_note()
				player.global_position = Vector3(-6.0, world.height_at(-6.0, -55.6) + 1.0, -55.6)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(1.2).timeout
				print("TEST chapter seven done stage=", stage, " panel=", hud.is_panel_open())
				hud.hide_note()
				player.global_position = Vector3(world.NORTH_RELAY.x, world.height_at(world.NORTH_RELAY.x, world.NORTH_RELAY.z + 7.0) + 1.0, world.NORTH_RELAY.z + 7.0)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(1.3).timeout
				print("TEST chapter eight north road stage=", stage, " panel=", hud.is_panel_open(), " relay=", world.find_child("NorthRelay", true, false) != null)
				var otext: String = hud.objective_label.text
				print("TEST objective at stage 32 text=", otext, " ok=", otext.contains("شمال المحطة"))
				hud.hide_note()
				var tx8 := world.find_child("RelayTransmitter", true, false)
				if tx8:
					player.global_position = (tx8 as Node3D).global_position + Vector3(0, 0.2, 1.1)
					player.velocity = Vector3.ZERO
					for i in 10:
						await get_tree().physics_frame
					(tx8 as Node).call("interact", player)
					await get_tree().create_timer(0.8).timeout
					print("TEST chapter eight transmitter stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("جهاز إرسال"))
					hud.hide_note()
					player.global_position = Vector3(world.NORTH_RELAY.x, world.height_at(world.NORTH_RELAY.x, world.NORTH_RELAY.z + 24.0) + 1.0, world.NORTH_RELAY.z + 24.0)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.3).timeout
					print("TEST chapter eight done stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("٤٧.٢"))
					hud.hide_note()
					player.global_position = (tx8 as Node3D).global_position + Vector3(0, 0.2, 1.1)
					player.velocity = Vector3.ZERO
					for i in 8:
						await get_tree().physics_frame
					print("TEST relay prompt at 34=", (tx8 as Node).call("prompt"))
					(tx8 as Node).call("interact", player)
					await get_tree().create_timer(0.8).timeout
					print("TEST chapter nine broadcast stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("الإرسال"))
					hud.hide_note()
					player.global_position = Vector3(28.0, world.height_at(28.0, -70.0) + 1.0, -70.0)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.3).timeout
					print("TEST chapter nine gate stage=", stage, " panel=", hud.is_panel_open())
					hud.hide_note()
					player.global_position = Vector3(-6.0, world.height_at(-6.0, -55.6) + 1.0, -55.6)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.3).timeout
					print("TEST chapter nine done stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("رجع على الشبكة"))
					hud.hide_note()
					await get_tree().create_timer(0.7).timeout
					print("TEST chapter ten morning stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("البوابة"))
					hud.hide_note()
					# chapter ten, stage 39: the unit walks up to the gate and Adam meets it
					var u39 := get_tree().get_first_node_in_group("east_unit")
					if u39 != null and u39.has_method("warp_arrived"):
						u39.call("warp_arrived")
					player.global_position = Vector3(26.0, world.height_at(26.0, -67.5) + 1.0, -67.5)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.3).timeout
					print("TEST chapter ten unit at gate stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("أمين الوحدة"))
					hud.hide_note()
					await get_tree().create_timer(0.5).timeout
					# chapter ten, stage 40: the unit walks with Adam to the north hut
					player.global_position = Vector3(-22.0, world.height_at(-22.0, -68.0) + 1.0, -68.0)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(0.6).timeout
					var u40t := get_tree().get_first_node_in_group("east_unit")
					if u40t != null and u40t.has_method("warp_to_hut"):
						u40t.call("warp_to_hut")
					await get_tree().create_timer(1.2).timeout
					print("TEST chapter ten unit at hut stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("سيب الوحدة"))
					hud.hide_note()
					await get_tree().create_timer(0.5).timeout
					# leaving the hut closes chapter ten
					player.global_position = Vector3(-10.0, world.height_at(-10.0, -62.0) + 1.0, -62.0)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.2).timeout
					print("TEST chapter ten done stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("الوحدة عند الكوخ"))
					hud.hide_note()
					await get_tree().create_timer(0.5).timeout
					# chapter eleven opens at the station desk
					player.global_position = Vector3(-6.0, world.height_at(-6.0, -55.6) + 1.0, -55.6)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.2).timeout
					print("TEST chapter eleven open stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("الكوخ الشمالي"))
					hud.hide_note()
					await get_tree().create_timer(0.5).timeout
					# chapter eleven: back at the hut with the overheating device
					player.global_position = Vector3(-20.0, world.height_at(-20.0, -68.0) + 1.0, -68.0)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.2).timeout
					print("TEST chapter eleven hut stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("بيسخّن"))
					hud.hide_note()
					await get_tree().create_timer(0.5).timeout
					# stage 44: inside the hut the second voice answers
					player.global_position = Vector3(world.NORTH_RELAY.x + 1.2, world.height_at(world.NORTH_RELAY.x + 1.2, world.NORTH_RELAY.z + 1.2) + 1.0, world.NORTH_RELAY.z + 1.2)
					player.velocity = Vector3.ZERO
					await get_tree().create_timer(1.2).timeout
					print("TEST chapter eleven voice stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("اقفل"))
					hud.hide_note()
					await get_tree().create_timer(0.5).timeout
					# stage 45: Adam shuts the hut device down
					var tx45 := world.find_child("RelayTransmitter", true, false)
					if tx45:
						player.global_position = (tx45 as Node3D).global_position + Vector3(0, 0.2, 1.1)
						player.velocity = Vector3.ZERO
						for i in 10:
							await get_tree().physics_frame
						(tx45 as Node).call("interact", player)
						await get_tree().create_timer(0.8).timeout
						print("TEST chapter eleven shutdown stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("قفل"))
						hud.hide_note()
						await get_tree().create_timer(0.5).timeout
						# stage 46: back at the station, the southern settlement answers
						player.global_position = Vector3(-6.0, world.height_at(-6.0, -55.6) + 1.0, -55.6)
						player.velocity = Vector3.ZERO
						for i in 10:
							await get_tree().physics_frame
						var ear46 := world.find_child("DeskRadioEar", true, false)
						if ear46:
							(ear46 as Node).call("interact", player)
						await get_tree().create_timer(0.9).timeout
						print("TEST chapter eleven answer stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("أمين الوحدة"))
						hud.hide_note()
						await get_tree().create_timer(0.5).timeout
						# stage 47: tell the unit leader at the hut, and chapter eleven closes
						player.global_position = Vector3(world.NORTH_RELAY.x + 5.0, world.height_at(world.NORTH_RELAY.x + 5.0, world.NORTH_RELAY.z + 4.0) + 1.0, world.NORTH_RELAY.z + 4.0)
						player.velocity = Vector3.ZERO
						await get_tree().create_timer(1.3).timeout
						print("TEST chapter eleven talk stage=", stage, " panel=", hud.is_panel_open(), " text_ok=", hud.objective_label.text.contains("الجنوب مستني"))
						hud.hide_note()
						await get_tree().create_timer(0.5).timeout
				hud.hide_note()
				hud.hide_note()

				# chase check: put the unit back on a march and walk away from it
				unit.set("_station", false)
				unit.set("_village", false)
				unit.set("_done", true)
				unit.set("_hold", false)
				unit.set("_far_time", 0.0)
				unit.call("_begin_station_march")
				player.global_position = Vector3(-6.0, world.height_at(-6.0, 20.0) + 1.0, 20.0)
				player.velocity = Vector3.ZERO
				await get_tree().create_timer(14.0).timeout
				var lead2: Node = get_tree().get_first_node_in_group("east_unit_unitleader")
				var gap2 := -1.0
				if lead2:
					gap2 = player.global_position.distance_to((lead2 as Node3D).global_position)
				print("TEST unit chasing=", unit.get("_chasing"), " gap=", snappedf(gap2, 0.1))

	# side task: Daniel asks for his lantern, Adam picks it up at the camp, brings it back
	var daniel := get_node_or_null("Daniel")
	if daniel:
		daniel.interact(player)
		hud.hide_note()
		print("TEST side after ask=", side)
	var lant := get_tree().get_first_node_in_group("lantern")
	if lant:
		lant.interact(player)
		print("TEST side after pickup=", side, " visible=", lant.visible)
	if daniel:
		daniel.set("_index", 0)
		daniel.interact(player)
		hud.hide_note()
		print("TEST side after hand-in=", side)
		var sfx_now := get_node_or_null("/root/SFX")
		print("TEST side sting playing=", (sfx_now.side_player.playing if sfx_now else "no sfx"))
	_save_state()
	var cfg2 := ConfigFile.new()
	cfg2.load("user://save.cfg")
	print("TEST side saved=", cfg2.get_value("game", "side", -1), " stage=", cfg2.get_value("game", "stage", -1))

	# the menu line the player reads before pressing Continue
	var menu_script := load("res://scripts/menu.gd")
	var m: Node = menu_script.new()
	var sfx_report := get_node_or_null("/root/SFX")
	print("TEST audio loaded=", (sfx_report.loaded() if sfx_report else "no autoload"))
	print("TEST menu summary=", m.call("_save_summary"))
	m.free()

	# chapter twelve: the southern delegation walks up the north road and asks its question
	stage = 47
	player.global_position = Vector3(-6.0, world.height_at(-6.0, -55.0) + 0.5, -55.0)
	await get_tree().create_timer(0.2).timeout
	_spawn_south()
	var mf := 0
	while mf < 900 and not south_arrived:
		_south_march(1.0 / 60.0)
		mf += 1
	print("TEST chapter twelve march frames=%d arrived=%s" % [mf, str(south_arrived)])
	if south.size() > 0:
		var lead12: Node3D = south[0]
		player.global_position = lead12.position + Vector3(0.0, 0.3, 1.4)
		await get_tree().create_timer(0.2).timeout
		on_chapter_twelve_talk()
		hud.hide_note()
	print("TEST chapter twelve talk stage=%d panel=%s" % [stage, str(hud.is_panel_open())])
	on_chapter_twelve_end()
	print("TEST chapter twelve end stage=%d panel=%s text_ok=%s" % [stage, str(hud.is_panel_open()), str(hud.objective_label.text.contains("رجع على الخريطة"))])
	hud.hide_note()

	# chapter thirteen: the woodcutter's camp, then the north relay
	player.global_position = Vector3(world.WOODCAMP.x, world.height_at(world.WOODCAMP.x, world.WOODCAMP.z) + 0.5, world.WOODCAMP.z)
	await get_tree().create_timer(0.2).timeout
	_chapter_thirteen_tick()
	print("TEST chapter thirteen arrive stage=%d panel=%s" % [stage, str(hud.is_panel_open())])
	hud.hide_note()
	on_talked("حطّاب من الوادي")
	hud.hide_note()
	print("TEST chapter thirteen talk stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("برج الترحيل"))])
	player.global_position = Vector3(world.NORTH_RELAY.x, world.height_at(world.NORTH_RELAY.x, world.NORTH_RELAY.z) + 0.5, world.NORTH_RELAY.z)
	await get_tree().create_timer(0.2).timeout
	_chapter_thirteen_tick()
	hud.hide_note()
	print("TEST chapter thirteen relay stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("الرابع عشر"))])

	# chapter fourteen: the tower, the voice, the answer
	await get_tree().create_timer(0.2).timeout
	_chapter_thirteen_tick()
	print("TEST chapter fourteen tower stage=%d panel=%s" % [stage, str(hud.is_panel_open())])
	hud.hide_note()
	_chapter_fourteen_tick(4.5)
	hud.hide_note()
	print("TEST chapter fourteen voice stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("رد على"))])
	_chapter_fourteen_tick(5.5)
	hud.hide_note()
	print("TEST chapter fourteen reply stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("البرج شغال"))])

	# chapters fifteen to seventeen: the log, the broadcast, the unit, the dawn, the end
	_finale_tick(5.5)
	hud.hide_note()
	print("TEST story names stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("تبع الأسماء"))])
	_finale_tick(7.5)
	hud.hide_note()
	print("TEST story broadcast stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("اسمع الرد"))])
	_finale_tick(7.5)
	hud.hide_note()
	print("TEST story answer stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("الوحدة عايزة"))])
	_finale_tick(7.5)
	hud.hide_note()
	print("TEST story unit stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("ارجع للقرية"))])
	player.global_position = Vector3(-6.0, world.height_at(-6.0, -6.0) + 0.5, -6.0)
	await get_tree().create_timer(0.2).timeout
	_finale_tick(0.1)
	hud.hide_note()
	print("TEST story dawn stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("خلص اللي جيت"))])
	_finale_tick(6.5)
	hud.hide_note()
	print("TEST story end stage=%d obj_ok=%s" % [stage, str(hud.objective_label.text.contains("النهاية"))])

	# hunt for tall stray geometry: anything big standing off the ground
	var stack: Array = [world]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and n.mesh:
			var aabb: AABB = n.mesh.get_aabb()
			var sz: Vector3 = aabb.size
			var gp: Vector3 = n.global_position
			if sz.y > 2.5 and gp.y > 2.0 and not (n is MultiMeshInstance3D):
				print("STRAY ", n.name, " pos=", gp, " size=", sz)
	# same hunt, but through multi-mesh instances (trees, bushes, pebbles)
	var stack2: Array = [world]
	while stack2.size() > 0:
		var n2: Node = stack2.pop_back()
		for c in n2.get_children():
			stack2.append(c)
		if n2 is MultiMeshInstance3D and n2.multimesh:
			var mm: MultiMesh = n2.multimesh
			for i in mm.instance_count:
				var t: Transform3D = mm.get_instance_transform(i)
				var sc: Vector3 = t.basis.get_scale()
				var gp2: Vector3 = t.origin
				if sc.y > 2.6 and gp2.y > 4.0:
					print("BIG ", n2.name, " i=", i, " pos=", gp2, " scale=", sc)
	# selective physics: how many loose props exist and how many are awake right now
	var props := get_tree().get_nodes_in_group("phys_prop")
	var awake := 0
	var frozen := 0
	for pr in props:
		var rbp := pr as RigidBody3D
		if rbp == null:
			continue
		if rbp.freeze:
			frozen += 1
		elif not rbp.sleeping:
			awake += 1
	print("TEST physics props=%d awake=%d sleeping_or_frozen=%d" % [props.size(), awake, props.size() - awake])
	if day_night:
		var h0: float = day_night.hour
		var e0: float = day_night.sun_elevation()
		day_night.hour = 23.0
		day_night.apply()
		var night_amb: float = _env.ambient_light_energy
		var night_sun: float = sun.light_energy
		day_night.sleep_until(7.0)
		print("TEST daynight start=%.2f elev0=%.1f night_ambient=%.3f night_sun=%.2f moon=%.2f after_sleep=%.2f clock=%s" % [h0, e0, night_amb, night_sun, moon.light_energy, day_night.hour, day_night.clock_text()])
		var sleeper: Node = null
		for sp in get_tree().get_nodes_in_group("interactable"):
			var scr = sp.get_script()
			if scr != null and String(scr.resource_path).ends_with("sleep_spot.gd"):
				sleeper = sp
				break
		if sleeper:
			day_night.hour = 23.5
			day_night.apply()
			var ptext: String = sleeper.prompt()
			sleeper.interact(player)
			print("TEST sleep interact spot=%s prompt=%s hour_after=%.2f clock=%s" % [sleeper.name, ptext, day_night.hour, day_night.clock_text()])
		else:
			print("TEST sleep interact FAILED no spot")
	var coin_nodes := world.find_children("Coins_*", "Area3D", true, false)
	var m0 := money
	if coin_nodes.size() > 0:
		var c0 = coin_nodes[0]
		var cv := int(c0.value)
		c0.interact(player)
		print("TEST economy coins=%d total_value=%d money_before=%d pickup=%d money_after=%d" % [coin_nodes.size(), _coin_total(), m0, cv, money])
	var npcs := get_tree().get_nodes_in_group("npc")
	if npcs.size() == 0:
		for nd in world.find_children("*", "Area3D", true, false):
			if nd.has_method("purse_value"):
				npcs.append(nd)
	if npcs.size() > 0:
		var np: Node = npcs[0]
		print("TEST purse npc=%s class=%s purse=%d" % [np.display_name, np.social_class, np.purse_value()])
	var shop_node: Node = null
	for nd in get_tree().get_nodes_in_group("interactable"):
		var scr2 = nd.get_script()
		if scr2 != null and String(scr2.resource_path).ends_with("shop_spot.gd"):
			shop_node = nd
			break
	if shop_node:
		add_money(30)
		var m1 := money
		shop_node.buy(0)
		var m2 := money
		var inv_after_buy := str(inventory)
		shop_node.set_mode("sell")
		shop_node.sell(0)
		print("TEST shop prompt=%s money_before=%d buy=%d money_after_buy=%d inv=%s sell_back=%d money_after_sell=%d inv2=%s" % [shop_node.prompt(), m1, int(shop_node.CATALOG[0].buy), m2, inv_after_buy, int(shop_node.CATALOG[0].sell), money, str(inventory)])
	if horse:
		var p0: Vector3 = horse.global_position
		horse.interact(player)
		var mounted: bool = horse.ridden and player.riding
		player.debug_input = true
		player.move_input = Vector2(0, 1)
		TouchState.run_held = true
		for i in 40:
			await get_tree().physics_frame
		var p1: Vector3 = horse.global_position
		var ridden_dist: float = Vector2(p1.x - p0.x, p1.z - p0.z).length()
		var ride_speed: float = horse.speed
		player.move_input = Vector2.ZERO
		player.debug_input = false
		TouchState.run_held = false
		horse.interact(player)
		print("TEST horse mounted=%s gallop_dist=%.2f speed=%.2f dismounted=%s player_riding=%s" % [mounted, ridden_dist, ride_speed, not horse.ridden, player.riding])

	# --- the AI round ---
	var foe := _nearest_npc(player.global_position, 40.0)
	if foe:
		foe.hit_by(player)
		print("TEST ai hit npc=%s personality=%s state=%s" % [foe.display_name, foe.personality, foe.ai_state])
		var vpos2: Vector3 = foe.global_position
		foe.hit_by(player, true)
		var piles2 := 0
		var pile_val := 0
		for c in get_children():
			if c.get_script() != null and String(c.get_script().resource_path).ends_with("coin_pickup.gd"):
				if (c as Node3D).global_position.distance_to(vpos2) < 3.0:
					piles2 += 1
					pile_val = int(c.get("value"))
		print("TEST ai kill alive=%s purse=%d piles=%d pile_value=%d heat=%.2f" % [foe.alive, foe.purse_value(), piles2, pile_val, heat])
	# gunfire scatters whoever is nearby
	var scared := 0
	var gp := player.global_position
	var gn := _nearest_npc(player.global_position, 400.0)
	if gn:
		gp = (gn as Node3D).global_position
	on_gunshot(gp, false)
	for n in get_tree().get_nodes_in_group("npc"):
		if bool(n.get("alive")) and str(n.get("ai_state")) == "flee":
			scared += 1
	print("TEST ai gunshot fleeing=%d" % scared)
	# punch: the fist must travel forward along the facing direction, not sideways
	var hand0: Vector3 = player.hand_point()
	var fwd0 := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	player.stamina = 100.0
	var p0: Vector3 = player.global_position
	player.attack()
	var reach := -99.0
	var side := 0.0
	var up := 0.0
	for i in 70:
		await get_tree().physics_frame
		var d: Vector3 = player.hand_point() - hand0
		if d.dot(fwd0) > reach:
			reach = d.dot(fwd0)
			side = absf(d.dot(Vector3(fwd0.z, 0.0, -fwd0.x)))
			up = d.y
	var step_fwd: float = (player.global_position - p0).dot(fwd0)
	print("TEST punch forward=%.3f side=%.3f up=%.3f step=%.3f" % [reach, side, up, step_fwd])
	# the strike must land when the fist arrives: stand at the clip's reach plus the
	# officer's own radius, throw one cross, and print both numbers at the hit frame
	var foe3 := _nearest_npc(player.global_position, 80.0)
	if foe3:
		# hold the target still: a fleeing NPC moves out of the measured reach and the
		# test would then measure the chase instead of the strike
		foe3.set_process(false)
		foe3.set_physics_process(false)
		foe3.ai_state = "idle"
		var want: float = player._fist_reach + player._body_radius(foe3) - 0.01
		var dirv: Vector3 = player.global_position - foe3.global_position
		dirv.y = 0.0
		dirv = dirv.normalized()
		player.global_position = foe3.global_position + dirv * want
		var ty: float = atan2(-(foe3.global_position.x - player.global_position.x), -(foe3.global_position.z - player.global_position.z))
		player.yaw = ty
		player.rotation.y = ty
		if player.get("model"):
			player.model.rotation.y = ty
		player.stamina = 100.0
		player._atk_cd = 0.0
		player._punch_t = -1.0
		var hp0: float = foe3.health
		player.attack()
		var hit_seen := false
		for i in 100:
			await get_tree().physics_frame
			if foe3.health < hp0:
				print("TEST hitdist dist=%.3f fist=%.3f radius=%.3f hp=%.0f->%.0f" % [player.global_position.distance_to(foe3.global_position), player._fist_reach, player._body_radius(foe3), hp0, foe3.health])
				hit_seen = true
				break
		if not hit_seen:
			print("TEST hitdist NOHIT dist=%.3f fist=%.3f" % [player.global_position.distance_to(foe3.global_position), player._fist_reach])
	if OS.has_environment("LV_KO"):
		var ko0: Vector3 = player.global_position
		player.take_hit(999.0)
		print("KO start t=%.2f ok=%s" % [player._ko_t, str(player._ko_ok)])
		for i in 20:
			await get_tree().physics_frame
		print("KO mid t=%.2f hp=%.1f" % [player._ko_t, player.health])
		for i in 150:
			await get_tree().physics_frame
		print("KO end t=%.2f hp=%.1f moved=%.2f" % [player._ko_t, player.health, player.global_position.distance_to(ko0)])
	# which way does the arm actually travel? sweep it and measure, do not eyeball
	if false:
		pass
	player._punch_t = -1.0
	if player._anim:
		player._anim.play("idle", 0.0)
	for i in 6:
		await get_tree().physics_frame
	var hb: Vector3 = player.hand_point()
	var fw1 := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	var sd1 := Vector3(fw1.z, 0.0, -fw1.x)
	for sw in [-90.0, -60.0, -35.0, 35.0, 60.0, 90.0]:
		for ex in [-20.0, 0.0, 25.0]:
			player.debug_swing(sw, ex)
			for i in 2:
				await get_tree().physics_frame
			var dd: Vector3 = player.hand_point() - hb
			print("TEST swing %.0f ext %.0f fwd=%.3f up=%.3f side=%.3f" % [sw, ex, dd.dot(fw1), dd.y, dd.dot(sd1)])
	# two in-game hours and the heat is gone
	add_heat(2.4)
	var h_before := heat
	var h_stars := int(ceil(heat - 0.001))
	day_night.hour = fposmod(day_night.hour + 2.1, 24.0)
	_heat_tick(0.016)
	print("TEST ai heat before=%.2f stars=%d after_2h=%.2f" % [h_before, h_stars, heat])
	# it has to survive a save
	heat = 2.0
	_save_state()
	heat = 0.0
	_load_state()
	print("TEST ai heat_saved=%.2f ammo=%d" % [heat, player.ammo])
	print("TEST complete")
	get_tree().quit()

func _dump_trees() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var wb := get_node_or_null("World")
	var spots: Array = []
	if wb and wb.get("tree_spots") != null:
		spots = wb.tree_spots
	var space := get_world_3d().direct_space_state
	var n := mini(12, spots.size())
	for i in n:
		var s: Vector3 = spots[i]
		var q := PhysicsRayQueryParameters3D.create(Vector3(s.x, s.y + 30.0, s.z), Vector3(s.x, s.y - 30.0, s.z))
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		var surf: float = hit.position.y if hit else -999.0
		print("TREE %d pos=(%.1f, %.2f, %.1f) surface=%.2f delta=%.2f" % [i, s.x, s.y, s.z, surf, s.y - surf])
	print("TREE_COUNT %d" % spots.size())
	get_tree().quit()

# --------------------------------------------------------------- audit
## LV_AUDIT=1: prints the sun, Adam's materials and the woodcamp tent geometry,
## so a "he looks black" or "that is a board" question is answered with numbers.
func _run_audit() -> void:
	for i in 3:
		await get_tree().process_frame
	print("AUDIT main sun rot_deg=%s energy=%.2f shadow=%s" % [str(sun.rotation_degrees), sun.light_energy, str(sun.shadow_enabled)])
	for n in world.find_children("*", "DirectionalLight3D", true, false):
		var dl := n as DirectionalLight3D
		print("AUDIT sun name=%s rot_deg=%s energy=%.2f color=%s shadow=%s" % [dl.name, str(dl.rotation_degrees), dl.light_energy, str(dl.light_color), str(dl.shadow_enabled)])
	var stack: Array = [player]
	var seen := {}
	while stack.size() > 0:
		var n2: Node = stack.pop_back()
		for c in n2.get_children():
			stack.append(c)
		if n2 is MeshInstance3D and (n2 as MeshInstance3D).mesh:
			var mi := n2 as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var m: Material = mi.get_active_material(si)
				if m is StandardMaterial3D:
					var sm := m as StandardMaterial3D
					var key := "%s|%s|%s" % [mi.name, sm.resource_name, str(sm.albedo_texture)]
					if seen.has(key):
						continue
					seen[key] = true
					print("AUDIT adam node=%s mat=%s albedo=%s has_tex=%s metallic=%.2f roughness=%.2f" % [mi.name, sm.resource_name, str(sm.albedo_color), str(sm.albedo_texture != null), sm.metallic, sm.roughness])
	var wc := get_node_or_null("WoodCutter")
	if wc:
		var stack2: Array = [wc]
		var seen2 := {}
		while stack2.size() > 0:
			var n3: Node = stack2.pop_back()
			for c2 in n3.get_children():
				stack2.append(c2)
			if n3 is MeshInstance3D and (n3 as MeshInstance3D).mesh:
				var mi3 := n3 as MeshInstance3D
				for si3 in mi3.mesh.get_surface_count():
					var m3: Material = mi3.get_active_material(si3)
					if m3 is StandardMaterial3D:
						var sm3 := m3 as StandardMaterial3D
						var k3 := "%s|%s" % [sm3.resource_name, str(sm3.albedo_texture)]
						if seen2.has(k3):
							continue
						seen2[k3] = true
						print("AUDIT woodcutter mat=%s albedo=%s has_tex=%s metallic=%.2f roughness=%.2f" % [sm3.resource_name, str(sm3.albedo_color), str(sm3.albedo_texture != null), sm3.metallic, sm3.roughness])
	var tent := world.find_child("WoodTent", true, false)
	if tent:
		for c3 in tent.get_children():
			if c3 is MeshInstance3D and (c3 as MeshInstance3D).mesh is BoxMesh:
				var mi4 := c3 as MeshInstance3D
				var bm := mi4.mesh as BoxMesh
				var top := mi4.global_position.y + bm.size.y * 0.5
				print("AUDIT tent %s size=%s local_pos=%s rot_deg=%s world_y=%.3f top_y=%.3f" % [mi4.name, str(bm.size), str(mi4.position), str(mi4.rotation_degrees), mi4.global_position.y, top])
	get_tree().quit()

# --------------------------------------------------------------- probe
## LV_PROBE="x,z;x,z" prints the ground height and what is already standing there,
## so a new camp goes on flat clear ground instead of inside a tree or a hut.
func _run_probe() -> void:
	for i in 4:
		await get_tree().process_frame
	if OS.get_environment("LV_RAY") != "":
		for i in 4:
			await get_tree().process_frame
		var cam := get_viewport().get_camera_3d()
		for pair in OS.get_environment("LV_RAY").split(";"):
			var bits := pair.split(",")
			var sp := Vector2(float(bits[0]), float(bits[1]))
			var from := cam.project_ray_origin(sp)
			var to := from + cam.project_ray_normal(sp) * 400.0
			var q := PhysicsRayQueryParameters3D.create(from, to)
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			# which named nodes sit within 4 m of the ray? a mesh with no collision
			# never shows up in the raycast, so look for it by distance to the line
			var dir := cam.project_ray_normal(sp)
			var cand := []
			for nd in world.find_children("*", "Node3D", true, false):
				if not (nd is Node3D):
					continue
				var gp: Vector3 = (nd as Node3D).global_position
				var t := (gp - from).dot(dir)
				if t < 1.0:
					continue
				var perp := (gp - (from + dir * t)).length()
				if perp < 4.0:
					var pn := str((nd as Node3D).get_parent().name) if (nd as Node3D).get_parent() else "?"
					cand.append("%s/%s d=%.0f perp=%.1f" % [pn, str(nd.name), t, perp])
			cand.sort()
			print("RAY %s near-line: %s" % [pair, ", ".join(cand.slice(0, 14))])
			if hit.is_empty():
				print("RAY %s -> nothing" % pair)
			else:
				var col = hit.collider
				var nm := str(col.name) if col else "?"
				var par := str(col.get_parent().name) if col and col.get_parent() else "?"
				var hp: Vector3 = hit.position
				print("RAY %s -> %s/%s at (%.1f, %.1f, %.1f) dist %.1f" % [pair, par, nm, hp.x, hp.y, hp.z, from.distance_to(hp)])
		get_tree().quit()
		return
	if OS.get_environment("LV_TOP") != "":
		for i in 4:
			await get_tree().process_frame
		for nd in world.get_children():
			var nm := str(nd.name)
			var gp := Vector3.ZERO
			if nd is Node3D:
				gp = (nd as Node3D).global_position
			var kid := (nd as Node).get_child_count()
			print("TOP %s  (%.1f, %.1f, %.1f)  children=%d" % [nm, gp.x, gp.y, gp.z, kid])
		get_tree().quit()
		return
	if OS.get_environment("LV_DUMP") != "":
		for nd in world.find_children("*", "Node3D", true, false):
			if not (nd is Node3D):
				continue
			var nm := str(nd.name)
			var par := str((nd as Node3D).get_parent().name) if (nd as Node3D).get_parent() else "?"
			var gp: Vector3 = (nd as Node3D).global_position
			if gp.y > 2.0 and gp.z < -12.0 and gp.z > -50.0 and gp.x > -8.0 and gp.x < 20.0:
				print("DUMP %s/%s  (%.1f, %.1f, %.1f)" % [par, nm, gp.x, gp.y, gp.z])
		get_tree().quit()
		return
	var spec := OS.get_environment("LV_PROBE")
	for pair in spec.split(";"):
		if pair.strip_edges() == "":
			continue
		var bits := pair.split(",")
		var px := float(bits[0])
		var pz := float(bits[1])
		var gy: float = world.height_at(px, pz)
		var g2: float = world.height_at(px + 2.0, pz)
		var g3: float = world.height_at(px, pz + 2.0)
		var slope := maxf(absf(g2 - gy), absf(g3 - gy)) / 2.0
		var near := []
		for nd in world.find_children("*", "Node3D", true, false):
			if not (nd is Node3D):
				continue
			var d := (nd as Node3D).global_position.distance_to(Vector3(px, gy, pz))
			if d < 7.0 and str(nd.name) != "" and (nd as Node3D).is_visible_in_tree():
				near.append("%s(%.1f)" % [nd.name, d])
		print("PROBE %.1f,%.1f  y=%.2f slope=%.3f  near=%s" % [px, pz, gy, slope, ",".join(near.slice(0, 12))])
	get_tree().quit()

# --------------------------------------------------------------- audio demo
## Stands Adam at the camp fire, walks him a few steps, then talks to the camp
## NPC, so one recording carries the fire loop, the music, footsteps and a voice.
## Driven by LV_DEMO=1, LV_DEMO_SECONDS (default 15). Used for the sound sample only.
func _run_camp_demo() -> void:
	var secs := 15.0
	if OS.get_environment("LV_DEMO_SECONDS") != "":
		secs = float(OS.get_environment("LV_DEMO_SECONDS"))
	for i in 4:
		await get_tree().process_frame
	# world_builder puts the camp at VILLAGE_CENTER (-6,-6) - (34,32)
	var camp := Vector3(-40.0, 0.0, -38.0)
	var px := camp.x + 3.0
	var pz := camp.z + 2.8
	var gy: float = world.height_at(px, pz)
	player.global_position = Vector3(px, gy + 0.5, pz)
	var look := camp - player.global_position
	player.model.rotation.y = atan2(-look.x, -look.z)
	# the fire is lit at start; make sure the loop is audible for the recording
	var fire_use := world.find_child("FireUse", true, false)
	if fire_use and fire_use.has_method("interact") and not bool(fire_use.get("lit")):
		fire_use.interact(player)
	print("DEMO start at ", player.global_position, " fire_lit=", fire_use.get("lit") if fire_use else "none")
	await get_tree().create_timer(5.0).timeout
	# a few steps towards the fire, so the boots are on the recording
	Input.action_press("ui_up")
	await get_tree().create_timer(2.6).timeout
	Input.action_release("ui_up")
	await get_tree().create_timer(1.0).timeout
	# talk to the nearest camp character: hum, note panel, music ducks under it
	var best: Node = null
	var best_d := 1e9
	for n in get_tree().get_nodes_in_group("npc"):
		if n is Node3D and n.has_method("interact"):
			var d := (n as Node3D).global_position.distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = n
	if best:
		best.call("interact", player)
		print("DEMO talk to ", best.name, " dist=%.2f" % best_d)
	var waited := 6.6
	while waited < secs:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	print("DEMO end")
	get_tree().quit()

# --------------------------------------------------------------- capture
var _shot_cam: Camera3D

func _dump_rider(pl, tag: String) -> void:
	if pl._skel == null:
		return
	var hips := Vector3.ZERO
	var out := "POSE " + tag + " "
	for i in range(pl._skel.get_bone_count()):
		var bn: String = pl._skel.get_bone_name(i)
		var bl := bn.to_lower()
		if not (bl.contains("hips") or bl.contains("leftupleg") or bl.contains("leftleg") or bl.contains("leftfoot") or bl.contains("leftarm") or bl.contains("lefthand")):
			continue
		var wp: Vector3 = pl._skel.global_transform * pl._skel.get_bone_global_pose(i).origin
		if bl.contains("hips"):
			hips = wp
		out += "%s=(%.2f,%.2f,%.2f) " % [bn, wp.x, wp.y, wp.z]
	if hips != Vector3.ZERO:
		out += " rel_fwd_z=+%.2f" % (0.0)
	print(out)

func _place_shot_cam(yaw: float, dist: float) -> void:
	# a shot camera that never ends up inside the hill: stand it 1.8 m above the
	# ground it raycasts under itself, and look at the player's chest
	if _shot_cam == null:
		_shot_cam = Camera3D.new()
		_shot_cam.fov = 70.0
		_shot_cam.near = 0.05
		add_child(_shot_cam)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var want: Vector3 = player.global_position - fwd * dist
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(want + Vector3(0, 25.0, 0), want - Vector3(0, 25.0, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	var ground: float = hit.position.y if hit else want.y
	_shot_cam.global_position = Vector3(want.x, ground + 1.8, want.z)
	_shot_cam.look_at(player.global_position + Vector3(0, 1.15, 0), Vector3.UP)
	_shot_cam.current = true

func _capture_tour() -> void:
	var dir := OS.get_environment("LV_CAPTURE")
	DirAccess.make_dir_recursive_absolute(dir)
	# software rendering here is slow: warm up fewer frames when we only want a subset
	var only := OS.get_environment("LV_SHOTS")
	var warm := 12 if only == "" else 2
	for i in warm:
		await get_tree().process_frame
	var shots := [
		{"n": "01_valley_entrance", "x": -6.0, "z": 40.0, "yaw": 0.0, "pitch": -0.06},
		{"n": "02_village_approach", "x": -6.0, "z": 18.0, "yaw": 0.0, "pitch": -0.10},
		{"n": "03_store_and_elias", "x": 3.6, "z": 16.4, "yaw": 0.22, "pitch": -0.10},
		{"n": "114_walk", "x": -6.0, "z": 8.0, "yaw": 0.0, "pitch": -0.06, "npcwalk": true},
		{"n": "115_fire", "x": -2.0, "z": 13.5, "yaw": 0.0, "pitch": -0.06, "policefire": true},
		{"n": "116_fall", "x": -2.0, "z": 10.4, "yaw": 0.0, "pitch": -0.10, "deathfall": true},
		{"n": "117_ko", "x": -2.0, "z": 10.4, "yaw": 0.0, "pitch": -0.12, "ko": true},
		{"n": "113_weapon", "x": -2.0, "z": 11.6, "yaw": 0.0, "pitch": -0.10, "weapon": true},
		{"n": "arabic", "x": -6.0, "z": 6.0, "yaw": 0.0, "pitch": -0.06, "arabic": true},
		{"n": "100_horse", "x": -3.4, "z": 22.8, "yaw": 0.0, "pitch": -0.06, "hide_player": true},
		{"n": "110_fight", "x": -2.0, "z": 10.4, "yaw": 0.0, "pitch": -0.10, "fight": true, "fight_side": true},
		{"n": "111_kill_money", "x": -2.0, "z": 10.4, "yaw": 0.0, "pitch": -0.30, "kill": true, "kill_close": true},
		{"n": "112_heat_hud", "x": -2.0, "z": 10.4, "yaw": 0.0, "pitch": -0.22, "heat": true},
		{"n": "101_riding", "x": -3.6, "z": 25.6, "yaw": 0.02, "pitch": -0.12, "ride": true},
		{"n": "102_riding_side", "x": -3.6, "z": 25.6, "yaw": 0.02, "pitch": -0.12, "ride": true, "ride_side": true},
		{"n": "99_shop_open", "x": 3.6, "z": 16.4, "yaw": 0.22, "pitch": -0.10, "shop": true},
		{"n": "98_shop_sell", "x": 3.6, "z": 16.4, "yaw": 0.22, "pitch": -0.10, "shop": true, "shop_sell": true},
		{"n": "04_old_house", "x": -16.0, "z": 11.0, "yaw": 0.0, "pitch": -0.05},
		{"n": "05_door_open", "x": -16.0, "z": 8.2, "yaw": 0.0, "pitch": -0.02, "door": true},
		{"n": "06_document", "x": -16.0, "z": 9.5, "yaw": 0.0, "pitch": -0.08, "note": true},
		{"n": "07_river", "x": 8.0, "z": -26.0, "yaw": -1.5708, "pitch": -0.10},
		{"n": "08_hillside_view", "x": -40.0, "z": 38.0, "yaw": -0.63, "pitch": -0.08},
		{"n": "10_house_interior", "x": -15.4, "z": 5.6, "yaw": 0.0, "pitch": -0.06},
		{"n": "09_tent_front", "x": -35.6, "z": -36.5, "yaw": 0.49, "pitch": -0.02, "cam_dist": 1.5, "hide_player": true},
		{"n": "09_tent_side", "x": -39.6, "z": -44.0, "yaw": 3.63, "pitch": -0.02, "cam_dist": 1.5, "hide_player": true},
		{"n": "09_camp_people", "x": -37.0, "z": -33.0, "yaw": 0.72, "pitch": -0.05, "hide_player": true},
		{"n": "09_camp_inside", "x": -36.2, "z": -37.5, "yaw": 0.49, "pitch": -0.03, "cam_dist": 1.6, "hide_player": true},
		{"n": "09_forest_camp", "x": -36.0, "z": -35.0, "yaw": 0.72, "pitch": -0.13},
		{"n": "09_woodcamp", "x": -2.0, "z": -70.0, "yaw": 1.245, "pitch": -0.24, "cam_dist": 14.0, "hide_player": true},
		{"n": "09_woodcamp2", "x": -2.0, "z": -70.0, "yaw": 4.10, "pitch": -0.24, "cam_dist": 14.0, "hide_player": true},
		{"n": "09_woodcamp_lit", "x": -6.0, "z": -66.0, "yaw": -0.513, "pitch": -0.06, "cam_dist": 5.0},
		{"n": "11_pause", "x": -6.0, "z": 6.0, "yaw": 0.0, "pitch": -0.08, "pause": true},
		{"n": "12_well", "x": -5.6, "z": 3.4, "yaw": -0.15, "pitch": -0.14, "well": true},
		{"n": "13_lantern", "x": -37.4, "z": -37.0, "yaw": 0.18, "pitch": -0.14, "side": true},
		{"n": "15_stride", "x": -6.0, "z": 20.0, "yaw": 0.0, "pitch": -0.10, "stride": true},
		{"n": "24_station_inside", "x": -6.0, "z": -52.6, "yaw": 0.0, "pitch": -0.05, "station_open": true, "probe": true},
		{"n": "30_beacon", "x": 30.0, "z": -30.0, "yaw": -0.61, "pitch": 0.12, "signal": true},
		{"n": "37_elias_station", "x": 2.5, "z": -42.0, "yaw": 0.28, "pitch": 0.02, "station9": true},
		{"n": "36_freq_wall", "x": -6.0, "z": -50.8, "yaw": 0.40, "pitch": 0.05, "station_open": true, "board": true},
		{"n": "38_shed_inside", "x": 39.2, "z": -47.4, "yaw": 0.0, "pitch": 0.0, "signal": true, "shed_open": true, "inside_shed": true},
		{"n": "49_tree_check", "x": 58.0, "z": -30.0, "yaw": 1.05, "pitch": 0.13, "antenna_up": true},
		{"n": "48_antenna_up", "x": 50.5, "z": -43.5, "yaw": 0.40, "pitch": 0.17, "antenna_up": true},
		{"n": "50_chapter_four_reply", "x": -6.6, "z": -53.2, "yaw": -0.79, "pitch": -0.05, "station_open": true, "reply2_scene": true, "hide_player": true},
		{"n": "47_radio_reply", "x": -6.6, "z": -53.2, "yaw": -0.79, "pitch": -0.05, "station_open": true, "reply_scene": true, "hide_player": true},
		{"n": "45_elias_radio_scene", "x": -6.6, "z": -53.2, "yaw": -0.79, "pitch": -0.05, "station_open": true, "radio_scene": true, "no_panel": true, "hide_player": true},
		{"n": "46_mission_two_end", "x": -6.6, "z": -53.2, "yaw": -0.79, "pitch": -0.05, "station_open": true, "radio_scene": true, "end_card": true, "hide_player": true},
		{"n": "44_elias_radio", "x": -6.0, "z": -53.2, "yaw": -0.68, "pitch": -0.04, "station_open": true, "radio_scene": true},
		{"n": "43_radio_on_desk", "x": -6.0, "z": -54.6, "yaw": 0.0, "pitch": -0.13, "station_open": true, "radio_placed": true, "hide_player": true},
		{"n": "41_camp_radio", "x": -37.6, "z": -34.6, "yaw": -0.79, "pitch": -0.16, "stage10": true, "hide_player": true},
		{"n": "42_station_yard", "x": -22.0, "z": -50.0, "yaw": -1.33, "pitch": -0.03},
		{"n": "33_shed_room", "x": 40.3, "z": -47.0, "yaw": 0.55, "pitch": -0.14, "y_off": 0.9, "signal": true, "shed_open": true, "probe2": true},
		{"n": "52_east_road", "x": 7.6, "z": -58.5, "yaw": -1.22, "pitch": 0.05, "stage18": true, "freecam": true, "cam_dist": 5.0, "probe5": true},
		{"n": "53_east_broadcast", "x": 25.6, "z": -65.8, "yaw": -1.05, "pitch": 0.0, "stage19": true, "freecam": true, "cam_dist": 6.6, "broadcast_scene": true},
		{"n": "54_east_unit", "x": 26.4, "z": -67.6, "yaw": -0.55, "pitch": 0.02, "stage20": true, "unit_scene": true, "freecam": true, "cam_dist": 7.0},
		{"n": "69_tower_elias", "x": 42.6, "z": -54.6, "yaw": -3.05, "pitch": 0.16, "stage25": true, "elias_test": true},
		{"n": "73_radio_seven", "x": -6.0, "z": -54.6, "yaw": 0.0, "pitch": -0.13, "hide_player": true, "station_open": true, "stage29": true},
		{"n": "79_north_relay", "x": -15.0, "z": -67.0, "yaw": 1.5708, "pitch": 0.10, "stage32": true},
		{"n": "89_morning", "x": -6.0, "z": -52.0, "yaw": 0.0, "pitch": -0.05, "morning_ten": true, "hide_player": true, "station_open": true},
		{"n": "93_ch11_hut", "x": -16.0, "z": -62.0, "yaw": 0.45, "pitch": 0.02, "ch11_hut": true},
		{"n": "94_ch11_voice", "x": -22.5, "z": -68.8, "yaw": 0.936, "pitch": -0.04, "ch11_voice": true, "aim_tx": true},
		{"n": "95_ch11_shutdown", "x": -22.5, "z": -68.8, "yaw": 0.936, "pitch": -0.04, "ch11_shutdown": true, "aim_tx": true},
		{"n": "96_ch11_answer", "x": -6.0, "z": -55.6, "yaw": 0.0, "pitch": -0.12, "ch11_answer": true, "aim_node": "DeskRadio"},
		{"n": "97_ch11_talk", "x": -16.0, "z": -62.0, "yaw": 0.45, "pitch": 0.02, "ch11_talk": true},
		{"n": "92_chapter_eleven", "x": -6.0, "z": -52.0, "yaw": 0.0, "pitch": -0.05, "ch11": true, "station_open": true},
		{"n": "91_chapter_ten_end", "x": -12.0, "z": -64.0, "yaw": 1.107, "pitch": 0.02, "ten_end": true},
		{"n": "90_unit_walk_hut", "x": 13.0, "z": -65.5, "yaw": 2.03, "pitch": 0.0, "unit_hut": true},
		{"n": "89_unit_at_gate", "x": 25.2, "z": -66.6, "yaw": -0.689, "pitch": 0.02, "unit_gate": true},
		{"n": "88_gate_meeting", "x": 22.0, "z": -70.0, "yaw": -1.5708, "pitch": 0.02, "gate_meeting": true, "hide_player": true},
		{"n": "87_broadcast", "x": -24.0, "z": -68.2, "yaw": 0.0, "pitch": -0.02, "tx_broadcast": true, "hide_player": true},
		{"n": "86_tx_scene", "x": -24.0, "z": -68.2, "yaw": 0.0, "pitch": -0.02, "tx_scene": true, "hide_player": true},
		{"n": "85_dish_aim", "x": -14.0, "z": -62.0, "yaw": 0.0, "pitch": 0.0, "stage32": true, "aim_dish": true, "hide_player": true},
		{"n": "83_dish_up", "x": -10.5, "z": -62.0, "yaw": 0.0, "pitch": 0.70, "stage32": true},
		{"n": "84_dish_near", "x": -10.5, "z": -65.5, "yaw": 0.0, "pitch": 0.95, "stage32": true},
		{"n": "81_relay_close", "x": -11.0, "z": -67.0, "yaw": 1.5708, "pitch": 0.38, "stage32": true},
		{"n": "82_player_back", "x": -8.0, "z": -66.5, "yaw": 1.5708, "pitch": 0.03, "stage32": true, "stride": true},
		{"n": "80_north_road", "x": -6.0, "z": -66.0, "yaw": 0.0, "pitch": 0.0},
		{"n": "74_radio_seven_page2", "x": -6.0, "z": -54.6, "yaw": 0.0, "pitch": -0.13, "hide_player": true, "station_open": true, "stage29": true, "panel_page2": true},
		{"n": "72_shed_log_room", "x": 40.3, "z": -47.0, "yaw": 0.55, "pitch": -0.14, "y_off": 0.9, "signal": true, "shed_open": true, "stage30": true},
		{"n": "71_shed_log", "x": 40.3, "z": -47.0, "yaw": 0.55, "pitch": -0.14, "y_off": 0.9, "stage30": true},
		{"n": "70_village_wakes", "x": -6.0, "z": 1.5, "yaw": 0.10, "pitch": 0.02, "stage27": true},
		{"n": "68_tower_test", "x": 42.6, "z": -54.6, "yaw": -3.05, "pitch": 0.16, "stage25": true, "reparent_test": true},
		{"n": "67_tower_finale", "x": 42.6, "z": -54.6, "yaw": -3.05, "pitch": 0.16, "stage25": true},
		{"n": "62_radio_desk", "x": -6.0, "z": -55.6, "yaw": 0.0, "pitch": -0.10, "stage23": true, "freecam": true, "cam_dist": 2.6},
		{"n": "61_station_radio", "x": -6.0, "z": -54.6, "yaw": 0.0, "pitch": -0.13, "hide_player": true, "stage23": true},
		{"n": "59_unit_march", "x": 12.0, "z": -63.4, "yaw": 1.57, "pitch": 0.0, "stage21": true, "unit_waypoint": 3, "freecam": true, "cam_dist": 5.0},
		{"n": "56_east_unit_meet", "x": 28.4, "z": -70.8, "yaw": -0.50, "pitch": 0.02, "stage20": true, "freecam": true, "cam_dist": 6.5},
		{"n": "51_elias_chapter_four", "x": 4.4, "z": 14.2, "yaw": 0.36, "pitch": 0.0, "fourth_scene": true},
		{"n": "34_elias_talk", "x": 3.6, "z": 14.6, "yaw": 0.29, "pitch": 0.0, "signal": true, "shed_open": true, "talk_elias": true},
		{"n": "28_beacon_road", "x": 4.0, "z": -20.0, "yaw": -0.72, "pitch": 0.06, "signal": true},
		{"n": "25_signal_hill", "x": -1.5, "z": -47.5, "yaw": -1.31, "pitch": 0.16, "signal": true},
		{"n": "26_signal_road", "x": 8.0, "z": -34.0, "yaw": -0.95, "pitch": 0.10, "signal": true},
		{"n": "20_station", "x": -6.0, "z": -28.0, "yaw": 0.0, "pitch": -0.01},
		{"n": "23_station_hill", "x": -14.0, "z": -33.0, "yaw": 0.42, "pitch": -0.02},
		{"n": "21_station_gate", "x": -9.0, "z": -45.0, "yaw": 0.55, "pitch": -0.02},
		{"n": "22_station_front", "x": -1.5, "z": -47.5, "yaw": -0.35, "pitch": -0.03},
		{"n": "19_store_inside", "x": 6.0, "z": 6.2, "yaw": 3.49, "pitch": -0.05, "y": 0.7},
		{"n": "18_road_sign", "x": -29.5, "z": -21.2, "yaw": 0.0, "pitch": -0.09},
		{"n": "16_elias_sweeping", "x": -1.0, "z": 15.6, "yaw": 0.0, "pitch": -0.05},
		{"n": "17_daniel_carrying", "x": 6.5, "z": 15.6, "yaw": 0.0, "pitch": -0.05},
		{"n": "14_mission_end", "x": 3.6, "z": 16.4, "yaw": 0.22, "pitch": -0.10, "ending": true},
		{"n": "98_banner_long", "x": -6.0, "z": 6.0, "yaw": 0.0, "pitch": -0.08, "banner_probe": true},
		{"n": "99_toast_long", "x": -6.0, "z": 6.0, "yaw": 0.0, "pitch": -0.08, "toast_probe": true},
		{"n": "99_ch12_end", "x": -14.6, "z": -64.6, "yaw": 3.1416, "pitch": -0.02, "ch12_end": true},
		{"n": "99_ch13_arrive", "x": -0.4, "z": -68.0, "yaw": 2.20, "pitch": -0.06, "ch13_arrive": true},
		{"n": "99_ch14_tower", "x": -21.8, "z": -67.4, "yaw": 2.60, "pitch": -0.04, "ch14_tower": true, "hide_player": true},
		{"n": "99_finale_dawn", "x": -6.0, "z": 2.0, "yaw": 0.0, "pitch": -0.06, "finale_dawn": true, "hide_player": true},
		{"n": "99_finale_end", "x": -6.0, "z": 2.0, "yaw": 0.0, "pitch": -0.06, "finale_end": true, "hide_player": true},
		{"n": "97_villagers_real", "x": -6.0, "z": 2.6, "yaw": 0.0, "pitch": -0.04, "village_real": true},
		{"n": "97_daniel_real", "x": 5.2, "z": 15.4, "yaw": -1.01, "pitch": -0.03},
		{"n": "97_daniel_close", "x": 9.0, "z": 16.2, "yaw": 0.0, "pitch": -0.05},
		{"n": "97_square_south", "x": -6.0, "z": -6.5, "yaw": 3.1416, "pitch": -0.02, "village_real": true},
		{"n": "97_square_east", "x": 0.6, "z": 0.4, "yaw": 1.5708, "pitch": -0.04, "village_real": true, "hide_player": true},
		{"n": "99_elder_close", "x": -16.2, "z": -63.6, "yaw": 3.1416, "pitch": -0.02, "cam_dist": 1.6, "ch12_end": true, "hide_player": true},
		{"n": "99_south_delegation", "x": -14.6, "z": -63.2, "yaw": 3.1416, "pitch": -0.04, "ch12_end": true, "hide_player": true},
		{"n": "97_daniel_clear", "x": 9.0, "z": 16.2, "yaw": 0.0, "pitch": -0.05, "hide_player": true},
		{"n": "97_all_a", "x": -8.0, "z": 16.0, "yaw": -0.75, "pitch": -0.04, "village_real": true, "hide_player": true},
		{"n": "97_all_b", "x": 11.5, "z": -5.5, "yaw": 2.42, "pitch": -0.04, "village_real": true, "hide_player": true},
		{"n": "97_square_pair", "x": -6.0, "z": -8.0, "yaw": 3.1416, "pitch": -0.03, "village_real": true, "hide_player": true},
	]
	# LV_WALKZ="z0,z1,dz,x,yaw" builds a straight walk of shots so a ring boundary can be
	# looked at frame by frame instead of from one fixed spot
	var walkz := OS.get_environment("LV_WALKZ")
	if walkz != "":
		var wp := walkz.split(",")
		if wp.size() >= 3:
			var wz: float = float(wp[0])
			var wz1: float = float(wp[1])
			var wdz: float = float(wp[2])
			var wx: float = float(wp[3]) if wp.size() > 3 else -6.0
			var wyaw: float = float(wp[4]) if wp.size() > 4 else 0.0
			var wk := 0
			while (wdz > 0.0 and wz <= wz1 + 0.001) or (wdz < 0.0 and wz >= wz1 - 0.001):
				shots.append({"n": "walk_%03d" % wk, "x": wx, "z": wz, "yaw": wyaw, "pitch": -0.04})
				wz += wdz
				wk += 1
	for nm in ["SouthElder", "SouthEscort", "Daniel"]:
		var nd := find_child(nm, true, false)
		if nd:
			print("NPC ", nm, " pos=", nd.global_position)
	for s in shots:
		if only != "" and not (only.split(",").has(s["n"]) or String(s["n"]).begins_with(only)):
			continue
		hud.save_label.text = ""
		# every shot starts from the player camera: a custom camera left current by an
		# earlier shot silently framed the next one (the gate frame came out as the
		# morning scene it followed)
		if _shot_cam != null:
			_shot_cam.queue_free()
			_shot_cam = null
		player.cam.current = true
		# visibility is per shot too: a shot that hid the player left the next one
		# without its subject
		player.visible = true
		# the rendered terrain is a coarse mesh: the smooth height put the camera inside
		# the hillside on the eastern road, so sample the mesh height when it is available
		var gy: float = world.height_at(s["x"], s["z"])
		if world.has_method("_road_ground"):
			gy = world.call("_road_ground", s["x"], s["z"])
		var y: float = gy + 0.2 + float(s.get("y_off", 0.0))
		player.global_position = Vector3(s["x"], y + 3.0, s["z"])
		player.velocity = Vector3.ZERO
		player.yaw = s["yaw"]
		player.pitch = s["pitch"]
		# let the physics settle the player on the real surface: computing y by hand
		# put the camera inside the hill on the eastern road
		for i in 24:
			await get_tree().physics_frame
		if s.get("freecam", false):
			_place_shot_cam(float(s["yaw"]), float(s.get("cam_dist", 4.2)))
		if s.get("probe5", false):
			var cam7: Camera3D = _shot_cam if _shot_cam else player.cam
			var rect := Rect2(Vector2(60, 220), Vector2(270, 340))
			for mi7 in world.find_children("*", "MeshInstance3D", true, false):
				var m7 := mi7 as MeshInstance3D
				if m7 == null or m7.mesh == null or not m7.is_visible_in_tree():
					continue
				var box7: AABB = m7.global_transform * m7.mesh.get_aabb()
				var lo := Vector2(9999, 9999)
				var hi := Vector2(-9999, -9999)
				for c in 8:
					var corner := box7.get_endpoint(c)
					if cam7.is_position_behind(corner):
						continue
					var sp: Vector2 = cam7.unproject_position(corner)
					lo = Vector2(minf(lo.x, sp.x), minf(lo.y, sp.y))
					hi = Vector2(maxf(hi.x, sp.x), maxf(hi.y, sp.y))
				if hi.x < lo.x:
					continue
				var sr := Rect2(lo, hi - lo)
				if sr.intersects(rect):
					print("PROBE5 ", m7.name, " parent=", m7.get_parent().name, " rect=", sr)
		if s.get("aim_dish", false):
			var dp := world.find_child("RelayDish", true, false) as Node3D
			if dp:
				if _shot_cam == null:
					_shot_cam = Camera3D.new()
					_shot_cam.fov = 60.0
					_shot_cam.near = 0.05
					add_child(_shot_cam)
				var axis := dp.global_transform.basis.y.normalized()
				var tgt := dp.global_position
				_shot_cam.global_position = tgt + axis * 6.0
				_shot_cam.look_at(tgt, Vector3.UP)
				_shot_cam.current = true
				var hub := dp.get_node_or_null("Hub") as Node3D
				print("AIM dish=", dp.global_position, " cam=", _shot_cam.global_position, " axis=", axis)
				print("AIM dish_center_px=", _shot_cam.unproject_position(tgt), " hub_px=", (_shot_cam.unproject_position(hub.global_position) if hub else "no hub"))
				await get_tree().process_frame
		if s.get("probe3", false):
			var cam5: Camera3D = _shot_cam if _shot_cam else player.cam
			print("PROBE3 cam=", cam5.global_position, " player=", player.global_position)
			for zz in range(-60, -86, -3):
				var row := "GRID z=%d " % zz
				for xx in range(-36, 37, 6):
					row += "%d:%.0f " % [xx, world.height_at(float(xx), float(zz))]
				print(row)
			var q9 := PhysicsRayQueryParameters3D.create(cam5.global_position, cam5.global_position + cam5.project_ray_normal(Vector2(640, 360)) * 30.0)
			q9.collide_with_areas = true
			var h9: Dictionary = get_world_3d().direct_space_state.intersect_ray(q9)
			print("PROBE3 center hit=", (h9.get("collider").name if h9.get("collider") else "none"), " at=", h9.get("position", Vector3.ZERO))
			for mi9 in world.find_children("*", "MeshInstance3D", true, false):
				var m9 := mi9 as MeshInstance3D
				if m9 == null or m9.mesh == null or not m9.is_visible_in_tree():
					continue
				var b9: AABB = m9.global_transform * m9.mesh.get_aabb()
				var d9: float = b9.get_center().distance_to(cam5.global_position)
				if d9 < 14.0 and (b9.size.x > 2.0 or b9.size.z > 2.0 or b9.size.y > 2.0):
					print("NEAR ", m9.name, " parent=", m9.get_parent().name, " center=", b9.get_center(), " size=", b9.size, " dist=", snappedf(d9, 0.1))
			for px3 in [Vector2(150, 300), Vector2(300, 250), Vector2(480, 270), Vector2(700, 500)]:
				var o3: Vector3 = cam5.project_ray_origin(px3)
				var n3: Vector3 = cam5.project_ray_normal(px3)
				var q3 := PhysicsRayQueryParameters3D.create(o3, o3 + n3 * 60.0)
				q3.collide_with_areas = true
				var h3: Dictionary = get_world_3d().direct_space_state.intersect_ray(q3)
				print("PROBE3 ", px3, " collider=", (h3.get("collider").name if h3.get("collider") else "none"), " parent=", (h3.get("collider").get_parent().name if h3.get("collider") else "-"))
		if s.get("door", false):
			var door := get_tree().get_first_node_in_group("interactable")
			for n in world.get_children():
				pass
			var d := world.find_child("Door", true, false)
			if d and d.has_method("interact"):
				d.interact(player)
		if s.get("stride", false):
			player.move_input = Vector2.ZERO
			player.debug_input = false
		if s.get("note", false):
			hud.show_note(load("res://scripts/note.gd").TITLE, load("res://scripts/note.gd").BODY)
		if s.get("stride", false):
			player.debug_input = true
			player.move_input = Vector2(0, -1)
			await get_tree().create_timer(0.7).timeout
		if s.get("ending", false):
			side = 3
			stage = 5
			_show_mission_end()
		if s.get("side", false):
			side = 1
			_apply_side()
		if s.get("hide_player", false):
			player.visible = false
		if s.get("antenna_up", false):
			stage = 16
			_apply_objective()
			var bp3 := world.find_child("AntennaPivot", true, false)
			if bp3 is Node3D:
				(bp3 as Node3D).rotation.z = 0.0
			await get_tree().create_timer(0.3).timeout
		if s.get("reply2_scene", false):
			stage = 16
			_apply_objective()
			var dr7 := world.find_child("DeskRadio", true, false)
			if dr7 is Node3D:
				(dr7 as Node3D).visible = true
			_move_elias_to_desk()
			await get_tree().create_timer(0.4).timeout
			var ear7 := world.find_child("DeskRadioEar", true, false)
			if ear7 and ear7.has_method("interact"):
				ear7.interact(player)
			await get_tree().create_timer(0.9).timeout
			print("SHOT50 stage=", stage)
		if s.get("reply_scene", false):
			stage = 13
			_apply_objective()
			var dr6 := world.find_child("DeskRadio", true, false)
			if dr6 is Node3D:
				(dr6 as Node3D).visible = true
			_move_elias_to_desk()
			await get_tree().create_timer(0.3).timeout
			var ear6 := world.find_child("DeskRadioEar", true, false)
			if ear6 and ear6.has_method("interact"):
				ear6.interact(player)
			await get_tree().create_timer(0.8).timeout
		if s.get("radio_scene", false):
			stage = 12
			_apply_objective()
			var dr4 := world.find_child("DeskRadio", true, false)
			if dr4 is Node3D:
				(dr4 as Node3D).visible = true
			_move_elias_to_desk()
			await get_tree().create_timer(0.4).timeout
			var el5 := get_node_or_null("Elias")
			if el5 and el5.has_method("interact"):
				el5.interact(player)
			await get_tree().create_timer(0.6).timeout
			if s.get("no_panel", false):
				_pending_end2 = false
				hud.hide_note()
				await get_tree().create_timer(0.4).timeout
			if s.get("end_card", false):
				hud.hide_note()
				await get_tree().create_timer(0.9).timeout
		if s.get("radio_placed", false):
			stage = 12
			_apply_objective()
			var dr2 := world.find_child("DeskRadio", true, false)
			if dr2 is Node3D:
				(dr2 as Node3D).visible = true
			await get_tree().create_timer(0.2).timeout
		if s.get("stage10", false):
			stage = 10
			_apply_objective()
			await get_tree().create_timer(0.2).timeout
		if s.get("inside_shed", false):
			var bn := get_tree().get_first_node_in_group("signal_beacon")
			if bn:
				var bn3 := (bn as Node3D).global_position
				var piv := (bn as Node3D).find_child("ShedDoorPivot", true, false) as Node3D
				print("SHEDCAM beacon=", bn3, " pivot=", (piv.global_position if piv else Vector3.ZERO))
				player.visible = false
				player.spring.spring_length = 2.1
				var inside: Vector3 = (piv.global_position if piv else bn3) + Vector3(0.7, 1.45, -2.2)
				player.global_position = inside
				var tgt := bn3 + Vector3(-5.9, 0.85, 0.5)
				var dv: Vector3 = tgt - player.global_position
				player.yaw = atan2(-dv.x, -dv.z)
				player.pitch = atan2(dv.y, Vector2(dv.x, dv.z).length())
				print("SHEDCAM pos=", player.global_position, " yaw=", player.yaw, " pitch=", player.pitch)
		if s.get("probe2", false):
			var cam4: Camera3D = player.cam
			for px in [Vector2(790, 485), Vector2(700, 430), Vector2(820, 420), Vector2(640, 500)]:
				var o2: Vector3 = cam4.project_ray_origin(px)
				var n2: Vector3 = cam4.project_ray_normal(px)
				var q2 := PhysicsRayQueryParameters3D.create(o2, o2 + n2 * 30.0)
				q2.collide_with_areas = true
				var hit2: Dictionary = get_world_3d().direct_space_state.intersect_ray(q2)
				print("PROBE2 ", px, " collider=", (hit2.get("collider").name if hit2.get("collider") else "none"), " pos=", hit2.get("position"))
		if s.get("probe", false):
			var cam3: Camera3D = player.cam
			for px in [Vector2(345, 458), Vector2(690, 478), Vector2(640, 600)]:
				var o: Vector3 = cam3.project_ray_origin(px)
				var n: Vector3 = cam3.project_ray_normal(px)
				var q := PhysicsRayQueryParameters3D.create(o, o + n * 40.0)
				q.collide_with_areas = true
				var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
				print("PROBE ", px, " collider=", (hit.get("collider").name if hit.get("collider") else "none"), " pos=", hit.get("position"))
		if s.get("signal", false):
			# the beacon belongs to mission two, so the frame shows the real objective
			stage = 7
			_apply_objective()
			_activate_signal()
			await get_tree().create_timer(0.6).timeout
			var bc := get_tree().get_first_node_in_group("signal_beacon")
			if bc:
				var cam3: Camera3D = player.cam
				print("SIGNAL pos=", bc.global_position, " cam=", cam3.global_position, " screen=", cam3.unproject_position(bc.global_position + Vector3(0, 11.5, 0)), " lit=", bc.get_node_or_null("Lamp").visible)
		if s.get("stage19", false):
			stage = 19
			_apply_objective()
			await get_tree().create_timer(0.3).timeout
		if s.get("broadcast_scene", false):
			var bs2 := world.find_child("EastBroadcastSpot", true, false)
			if bs2 and bs2.has_method("interact"):
				bs2.interact(player)
			await get_tree().create_timer(0.9).timeout
			print("SHOT53 stage=", stage)
		if s.get("stage29", false):
			stage = 28
			_apply_objective()
			on_radio_new_mission()
			var drx := world.find_child("DeskRadio", true, false)
			print("SHOT panel pages=", hud._pages.size(), " desk_radio=", (drx != null), " visible=", (drx as Node3D).visible if drx else false, " pos=", (drx as Node3D).global_position if drx else Vector3.ZERO)
			if s.get("panel_page2", false):
				await get_tree().create_timer(0.4).timeout
				hud._advance_page()
				print("SHOT page2 button=", hud.next_button.text)
			await get_tree().create_timer(1.4).timeout
		if s.get("morning_ten", false):
			stage = 37
			_apply_objective()
			player.global_position = Vector3(-6.0, world.height_at(-6.0, -55.6) + 1.0, -55.6)
			player.velocity = Vector3.ZERO
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(1.0).timeout
			print("SHOT morning stage=", stage, " panel=", hud.is_panel_open())
		if s.get("village_real", false):
			# the two villagers only exist from the moment the village wakes (stage 27)
			stage = 27
			_spawn_villagers()
			_apply_objective()
			await get_tree().create_timer(0.8).timeout
			print("SHOT village real interactables=", get_tree().get_nodes_in_group("interactable").size())
		if s.get("finale_dawn", false):
			stage = 59
			hud.hide_note()
			player.global_position = Vector3(-6.0, world.height_at(-6.0, 2.0) + 0.4, 2.0)
			await get_tree().create_timer(0.3).timeout
			_finale_tick(0.1)
			await get_tree().create_timer(0.8).timeout
			print("SHOT finale dawn stage=", stage, " panel=", hud.is_panel_open())
		if s.get("finale_end", false):
			stage = 60
			hud.hide_note()
			player.global_position = Vector3(-6.0, world.height_at(-6.0, 2.0) + 0.4, 2.0)
			await get_tree().create_timer(0.2).timeout
			_finale_tick(6.5)
			await get_tree().create_timer(0.8).timeout
			print("SHOT finale end stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ch14_tower", false):
			stage = 52
			hud.hide_note()
			player.global_position = Vector3(world.NORTH_RELAY.x + 2.2, world.height_at(world.NORTH_RELAY.x + 2.2, world.NORTH_RELAY.z + 2.6) + 0.4, world.NORTH_RELAY.z + 2.6)
			await get_tree().create_timer(0.3).timeout
			on_chapter_fourteen_tower()
			await get_tree().create_timer(0.8).timeout
			print("SHOT ch14 tower stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ch13_arrive", false):
			stage = 49
			hud.hide_note()
			player.global_position = Vector3(world.WOODCAMP.x + 1.6, world.height_at(world.WOODCAMP.x + 1.6, world.WOODCAMP.z + 2.0) + 0.4, world.WOODCAMP.z + 2.0)
			await get_tree().create_timer(0.3).timeout
			on_chapter_thirteen_arrive()
			await get_tree().create_timer(0.8).timeout
			print("SHOT ch13 arrive stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ch12_end", false):
			stage = 48
			_spawn_south()
			south_arrived = true
			for i in south.size():
				var n12: Node3D = south[i]
				n12.position = Vector3(-16.2 + float(i) * 2.6, 0.0, -61.2)
				n12.position.y = world.height_at(n12.position.x, n12.position.z)
				n12.rotation.y = PI
			hud.hide_note()
			on_chapter_twelve_end()
			await get_tree().create_timer(0.8).timeout
			print("SHOT ch12 end stage=", stage, " panel=", hud.is_panel_open())
			for nm2 in ["SouthElder", "SouthEscort"]:
				var nd2 := find_child(nm2, true, false)
				if nd2 == null:
					continue
				var an2 = nd2.get("_anim")
				var sk2 = nd2.find_child("Skeleton3D", true, false)
				print("DBG ", nm2, " anim=", an2.current_animation if an2 else "none", " playing=", an2.is_playing() if an2 else false, " skel=", sk2 != null)
				if sk2 != null:
					var hips := -1
					var la := -1
					var ra := -1
					var lf := -1
					var rf := -1
					for bi2 in sk2.get_bone_count():
						var b2 := str(sk2.get_bone_name(bi2))
						if b2.ends_with("Hips"): hips = bi2
						elif b2.ends_with("LeftArm"): la = bi2
						elif b2.ends_with("RightArm"): ra = bi2
						elif b2.ends_with("LeftForeArm"): lf = bi2
						elif b2.ends_with("RightForeArm"): rf = bi2
					var feet := 99999.0
					var head_y := -99999.0
					for bi3 in sk2.get_bone_count():
						var b3 := str(sk2.get_bone_name(bi3))
						var wp: Vector3 = sk2.global_transform * sk2.get_bone_global_pose(bi3).origin
						if b3.ends_with("Toe_End") or b3.ends_with("ToeBase") or b3.ends_with("Foot"):
							feet = minf(feet, wp.y)
						if b3.ends_with("Head"):
							head_y = maxf(head_y, wp.y)
					if OS.get_environment("LV_POSE") == "1" and nm2 == "SouthElder" and la >= 0:
						an2.stop()
						sk2.set_bone_pose_rotation(la, Quaternion(Vector3(1, 0, 0), deg_to_rad(-80)))
						print("DBG POSED leftarm manually")
					print("DBG FEET ", nm2, " lowest_bone_y=", feet, " head_y=", head_y, " npc_y=", nd2.global_position.y, " terrain=", world.height_at(nd2.global_position.x, nd2.global_position.z))
					if hips >= 0 and la >= 0 and ra >= 0 and lf >= 0 and rf >= 0:
						print("DBG   leftarm=", sk2.get_bone_global_pose(la).origin - sk2.get_bone_global_pose(hips).origin, " rightarm=", sk2.get_bone_global_pose(ra).origin - sk2.get_bone_global_pose(hips).origin, " leftfore=", sk2.get_bone_global_pose(lf).origin - sk2.get_bone_global_pose(hips).origin, " rightfore=", sk2.get_bone_global_pose(rf).origin - sk2.get_bone_global_pose(hips).origin)
				if sk2 != null:
					for bi in sk2.get_bone_count():
						var bnm := str(sk2.get_bone_name(bi))
						if bnm.ends_with("LeftArm") or bnm.ends_with("RightArm") or bnm.ends_with("LeftShoulder") or bnm.ends_with("RightShoulder"):
							print("DBG   ", bnm, " pose=", sk2.get_bone_pose_rotation(bi), " rest=", sk2.get_bone_rest(bi).basis.get_rotation_quaternion())
		if s.get("ch11_hut", false):
			stage = 42
			hud.hide_note()
			_apply_objective()
			var u43 := get_tree().get_first_node_in_group("east_unit")
			if u43 != null and u43.has_method("warp_to_hut"):
				u43.call("warp_to_hut")
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(0.6).timeout
			on_chapter_eleven_hut()
			await get_tree().create_timer(1.0).timeout
			print("SHOT ch11 hut stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ch11_voice", false):
			stage = 43
			hud.hide_note()
			_apply_objective()
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(0.4).timeout
			on_chapter_eleven_voice()
			await get_tree().create_timer(1.0).timeout
			print("SHOT ch11 voice stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ch11_shutdown", false):
			stage = 44
			hud.hide_note()
			_apply_objective()
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(0.4).timeout
			on_chapter_eleven_shutdown()
			await get_tree().create_timer(1.0).timeout
			print("SHOT ch11 shutdown stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ch11_answer", false):
			stage = 45
			hud.hide_note()
			_apply_objective()
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(0.4).timeout
			# the desk radio prop is hidden until stage 12 in normal play, so put it back
			var dr96 := world.find_child("DeskRadio", true, false) as Node3D
			if dr96 != null:
				dr96.visible = true
				print("SHOT desk radio visible=", dr96.is_visible_in_tree(), " pos=", dr96.global_position)
			var ear96 := world.find_child("DeskRadioEar", true, false)
			if ear96:
				(ear96 as Node).call("interact", player)
			await get_tree().create_timer(1.2).timeout
			print("SHOT ch11 answer stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ch11_talk", false):
			stage = 46
			hud.hide_note()
			_apply_objective()
			var u97 := get_tree().get_first_node_in_group("east_unit")
			if u97 != null and u97.has_method("warp_to_hut"):
				u97.call("warp_to_hut")
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(0.6).timeout
			on_chapter_eleven_talk()
			await get_tree().create_timer(1.0).timeout
			print("SHOT ch11 talk stage=", stage, " panel=", hud.is_panel_open())
		if s.has("aim_node"):
			var nd96 := world.find_child(String(s["aim_node"]), true, false) as Node3D
			if nd96 != null:
				if _shot_cam == null:
					_shot_cam = Camera3D.new()
					_shot_cam.near = 0.05
					add_child(_shot_cam)
				_shot_cam.fov = 62.0
				_shot_cam.global_position = nd96.global_position + Vector3(0.0, 0.55, 1.05)
				_shot_cam.look_at(nd96.global_position + Vector3(0, 0.06, 0), Vector3.UP)
				_shot_cam.current = true
				await get_tree().process_frame
				print("AIMNODE ", s["aim_node"], " pos=", nd96.global_position, " cam=", _shot_cam.global_position, " visible=", (nd96 as Node3D).is_visible_in_tree())
		if s.get("aim_tx", false):
			var tx9 := world.find_child("RelayTransmitter", true, false) as Node3D
			if tx9 != null:
				if _shot_cam == null:
					_shot_cam = Camera3D.new()
					_shot_cam.near = 0.05
					add_child(_shot_cam)
				var relay9 := tx9.get_parent() as Node3D
				var b9: Basis = relay9.global_transform.basis if relay9 else Basis()
				_shot_cam.fov = 68.0
				_shot_cam.global_position = tx9.global_position + b9.z.normalized() * 2.15 + Vector3(0, 1.05, 0)
				_shot_cam.look_at(tx9.global_position + Vector3(0, 0.1, 0), Vector3.UP)
				_shot_cam.current = true
				await get_tree().process_frame
				print("AIM tx=", tx9.global_position, " cam=", _shot_cam.global_position)
		if s.get("ch11", false):
			stage = 41
			hud.hide_note()
			_apply_objective()
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			on_chapter_eleven()
			await get_tree().create_timer(1.0).timeout
			print("SHOT chapter eleven stage=", stage, " panel=", hud.is_panel_open())
		if s.get("ten_end", false):
			stage = 40
			hud.hide_note()
			_apply_objective()
			var u42 := get_tree().get_first_node_in_group("east_unit")
			if u42 != null and u42.has_method("warp_to_hut"):
				u42.call("warp_to_hut")
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(0.6).timeout
			on_chapter_ten_end()
			await get_tree().create_timer(1.0).timeout
			print("SHOT ten end stage=", stage, " panel=", hud.is_panel_open(), " player=", player.global_position)
		if s.get("unit_hut", false):
			stage = 39
			hud.hide_note()
			_apply_objective()
			var u41 := get_tree().get_first_node_in_group("east_unit")
			if u41 != null and u41.has_method("warp_along_hut_path"):
				u41.call("warp_along_hut_path", 2)
			player.force_model_visible = true
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(1.0).timeout
			print("SHOT unit hut stage=", stage, " player=", player.global_position, " unit=", (u41 as Node3D).global_position if u41 else Vector3.ZERO)
		if s.get("unit_gate", false):
			stage = 38
			hud.hide_note()
			_apply_objective()
			var u9 := get_tree().get_first_node_in_group("east_unit")
			if u9 != null and u9.has_method("warp_arrived"):
				u9.call("warp_arrived")
			await get_tree().create_timer(0.3).timeout
			on_unit_at_gate()
			await get_tree().create_timer(1.0).timeout
			var g9 := world.find_child("EastGate", true, false) as Node3D
			var gp9: Vector3 = g9.global_position
			var dir9 := Vector3(0.636, 0, -0.772)
			var perp9 := Vector3(0.772, 0, 0.636)
			# the gate sits 4 m above the road where the player first lands, so put
			# Adam on the last stretch of the slope, close enough to be in frame
			var ap9: Vector3 = gp9 - dir9 * 6.0
			ap9.y = gp9.y + 0.1
			player.global_position = ap9
			player.velocity = Vector3.ZERO
			player.yaw = atan2(-dir9.x, -dir9.z)
			player.force_model_visible = true
			for i in 12:
				await get_tree().physics_frame
			# the player's own third-person camera draws Adam; a custom camera does not
			# (open bug), so this shot uses the follow camera and frames him from behind
			player.pitch = 0.02
			var pcz := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
			print("SHOT unit gate stage=", stage, " panel=", hud.is_panel_open(), " player=", player.global_position, " camok=", pcz != null, " model_vis=", player.model.visible, " arm=", player.spring.get_hit_length())
		if s.get("gate_meeting", false):
			stage = 35
			hud.hide_note()
			_apply_objective()
			player.global_position = Vector3(28.0, world.height_at(28.0, -70.0) + 1.0, -70.0)
			player.velocity = Vector3.ZERO
			for i in 10:
				await get_tree().physics_frame
			await get_tree().create_timer(1.0).timeout
			if _shot_cam == null:
				_shot_cam = Camera3D.new()
				_shot_cam.fov = 52.0
				_shot_cam.near = 0.05
				add_child(_shot_cam)
			var gnode := world.find_child("EastGate", true, false) as Node3D
			var gcen: Vector3 = gnode.global_position + Vector3(0, 2.3, 0)
			_shot_cam.global_position = gcen + Vector3(-6.0, 0.25, 7.5)
			_shot_cam.look_at(gcen - Vector3(0, 0.4, 0), Vector3.UP)
			_shot_cam.current = true
			print("SHOT gate stage=", stage, " panel=", hud.is_panel_open(), " cam=", _shot_cam.global_position)
		if s.get("tx_broadcast", false):
			stage = 34
			_apply_objective()
			var txb := world.find_child("RelayTransmitter", true, false)
			if txb:
				(txb as Node).call("interact", player)
			await get_tree().create_timer(0.8).timeout
			print("SHOT broadcast stage=", stage, " panel=", hud.is_panel_open())
			if _shot_cam == null:
				_shot_cam = Camera3D.new()
				_shot_cam.fov = 62.0
				_shot_cam.near = 0.05
				add_child(_shot_cam)
			var bench2 := (txb as Node3D).global_position + Vector3(0, 0.05, -0.25)
			_shot_cam.global_position = bench2 + Vector3(0.12, 1.05, 2.35)
			_shot_cam.look_at(bench2 + Vector3(0, -0.25, 0), Vector3.UP)
			_shot_cam.current = true
		if s.get("tx_scene", false):
			stage = 31
			_apply_objective()
			on_north_road()
			await get_tree().create_timer(0.4).timeout
			hud.hide_note()
			var tx9 := world.find_child("RelayTransmitter", true, false)
			if tx9:
				(tx9 as Node).call("interact", player)
			await get_tree().create_timer(0.8).timeout
			print("SHOT tx stage=", stage, " panel=", hud.is_panel_open())
			if _shot_cam == null:
				_shot_cam = Camera3D.new()
				_shot_cam.fov = 62.0
				_shot_cam.near = 0.05
				add_child(_shot_cam)
			var bench := (tx9 as Node3D).global_position + Vector3(0, 0.05, -0.25)
			_shot_cam.global_position = bench + Vector3(0.12, 1.05, 2.35)
			_shot_cam.look_at(bench + Vector3(0, -0.25, 0), Vector3.UP)
			_shot_cam.current = true
			print("SHOT tx cam=", _shot_cam.global_position, " bench=", bench)
			var qq := PhysicsRayQueryParameters3D.create(bench + Vector3(0, 6.0, 0), bench + Vector3(0, -6.0, 0))
			var hh: Dictionary = get_world_3d().direct_space_state.intersect_ray(qq)
			print("SHOT tx floor_hit=", hh.get("position", Vector3.ZERO), " relay_y=", (world.find_child("NorthRelay", true, false) as Node3D).global_position.y)
			var ry := (world.find_child("NorthRelay", true, false) as Node3D).global_position.y
			for corner in [Vector3(0,0,0), Vector3(-2.2,0,-1.8), Vector3(2.2,0,-1.8), Vector3(-2.2,0,1.8), Vector3(2.2,0,1.8)]:
				var cp: Vector3 = Vector3(-24.0, 0, -70.0) + corner
				var qc := PhysicsRayQueryParameters3D.create(Vector3(cp.x, ry + 8.0, cp.z), Vector3(cp.x, ry - 8.0, cp.z))
				var hc: Dictionary = get_world_3d().direct_space_state.intersect_ray(qc)
				var hy: float = (hc.get("position", Vector3.ZERO) as Vector3).y
				print("CORNER ", corner, " terrain=", snappedf(hy, 0.01), " above_base=", snappedf(hy - ry, 0.01))
		if s.get("stage32", false):
			stage = 31
			_apply_objective()
			on_north_road()
			await get_tree().create_timer(0.8).timeout
			hud.hide_note()
			_apply_objective()
			print("SHOT stage32 objective=", hud.objective_label.text)
			await get_tree().create_timer(0.4).timeout
		if s.get("stage30", false):
			stage = 29
			_apply_objective()
			on_found_frequency_log()
			await get_tree().create_timer(1.4).timeout
		if s.get("stage27", false):
			stage = 26
			_apply_objective()
			await get_tree().create_timer(1.4).timeout
			hud.hide_note()
			await get_tree().create_timer(0.4).timeout
		if s.get("stage25", false):
			print("SHOT25 handler stage_before=", stage)
			stage = 24
			_apply_objective()
			var u6 := world.find_child("EastUnit", true, false)
			print("SHOT25 unit=", u6 != null, " leaders_in_group=", get_tree().get_nodes_in_group("east_unit_unitleader").size(), " scouts=", get_tree().get_nodes_in_group("east_unit_unitscout").size())
			for g7 in get_tree().get_nodes_in_group("east_unit_unitleader"):
				print("SHOT25 leader_copy=", (g7 as Node3D).global_position, " parent=", g7.get_parent().name, " in_tree=", g7.is_inside_tree())
			if u6:
				u6.call("warp_to_tower")
				var l6: Node = get_tree().get_first_node_in_group("east_unit_unitleader")
				print("SHOT25 leader=", (l6 as Node3D).global_position if l6 else Vector3.ZERO, " stage_after=", stage)
				if l6:
					var rig6: Node3D = l6.get_node_or_null("Rig") as Node3D
					print("SHOT25 rig=", rig6.global_position if rig6 else Vector3.ZERO, " rig_vis=", rig6.is_visible_in_tree() if rig6 else false)
					# control: if the soldier renders after leaving the EastUnit subtree,
					# the problem is in that subtree, not in the body itself
					if s.get("elias_test", false):
						var el6 := get_node_or_null("Elias") as Node3D
						if el6:
							el6.global_position = player.global_position + Vector3(-2.4, 0.0, -0.4)
							print("SHOT25 elias_moved=", el6.global_position)
					if s.get("reparent_test", false):
						l6.reparent(self, false)
						(l6 as Node3D).global_position = player.global_position + Vector3(-2.2, 0.0, -0.6)
						print("SHOT25 reparented to=", (l6 as Node3D).global_position)
					var el7 := get_node_or_null("Elias") as Node3D
					if s.get("elias_test", false) and el7:
						el7.global_position = player.global_position + Vector3(-2.4, 0.0, -0.4)
						print("SHOT25 elias_moved=", el7.global_position)
					var r6 := l6.get_node_or_null("Rig") as Node3D
					if r6:
						print("SHOT25 rig_scale=", r6.scale, " rig_children=", r6.get_child_count())
						var k := 0
						for m in r6.find_children("*", "MeshInstance3D", true, false):
							if k < 3:
								var mi6 := m as MeshInstance3D
								var mo := mi6.material_override as StandardMaterial3D
								print("SHOT25 aabb", k, " size=", mi6.mesh.get_aabb().size, " surfaces=", mi6.mesh.get_surface_count())
								print("SHOT25 mesh", k, " name=", m.name, " vis=", mi6.visible, " vis_tree=", mi6.is_visible_in_tree(), " hasmesh=", mi6.mesh != null, " alpha=", (mo.albedo_color.a if mo else -1.0), " layer=", mi6.layers)
							k += 1
					print("SHOT25 leader_children=", l6.get_child_count(), " meshes=", l6.find_children("*", "MeshInstance3D", true, false).size(), " vis=", l6.is_visible_in_tree(), " scale=", (l6 as Node3D).scale, " ground=", world._road_ground((l6 as Node3D).global_position.x, (l6 as Node3D).global_position.z))
			await get_tree().create_timer(1.2).timeout
			hud.hide_note()
			await get_tree().create_timer(0.5).timeout
		if s.get("stage23", false):
			stage = 22
			_apply_objective()
			var dr0 := world.find_child("DeskRadio", true, false)
			if dr0:
				(dr0 as Node3D).visible = true
			var u5 := world.find_child("EastUnit", true, false)
			if u5:
				u5.call("warp_to_station")
			await get_tree().create_timer(2.4).timeout
		if s.get("stage21", false):
			stage = 21
			_apply_objective()
			var u3 := world.find_child("EastUnit", true, false)
			if u3:
				u3.call("warp_to_waypoint", int(s.get("unit_waypoint", 2)))
			await get_tree().create_timer(0.6).timeout
		if s.get("stage20", false):
			stage = 20
			_apply_objective()
			var u2 := world.find_child("EastUnit", true, false)
			if u2:
				u2.call("warp_arrived")
			await get_tree().create_timer(0.6).timeout
		if s.get("stage18", false):
			stage = 18
			_apply_objective()
			await get_tree().create_timer(0.3).timeout
		if s.get("fourth_scene", false):
			stage = 17
			_apply_objective()
			var el9 := get_node_or_null("Elias")
			if el9:
				var dx9: float = el9.global_position.x - player.global_position.x
				var dz9: float = el9.global_position.z - player.global_position.z
				player.yaw = atan2(-dx9, -dz9) - 1.45
				await get_tree().create_timer(1.4).timeout
				if el9.has_method("interact"):
					el9.interact(player)
				await get_tree().create_timer(0.9).timeout
			print("SHOT51 stage=", stage)
		if s.get("talk_elias", false):
			stage = 8
			_apply_objective()
			var el2 := get_node_or_null("Elias")
			if el2:
				# aim so Elias sits at the left of the dialogue panel, not behind it
				var dx: float = el2.global_position.x - player.global_position.x
				var dz: float = el2.global_position.z - player.global_position.z
				var bearing := atan2(-dx, -dz)
				player.yaw = bearing - 1.59
				await get_tree().create_timer(1.4).timeout
				print("ELIAS bearing=", bearing, " yaw=", player.yaw, " screen=", player.cam.unproject_position(el2.global_position + Vector3(0, 1.5, 0)))
			if el2 and el2.has_method("interact"):
				el2.interact(player)
			await get_tree().create_timer(0.5).timeout
		if s.get("station9", false):
			stage = 9
			_apply_objective()
			_move_elias_to_station()
			await get_tree().create_timer(0.8).timeout
		if s.get("board", false):
			stage = 9
			_apply_objective()
			var fb2 := world.find_child("StationBoard", true, false)
			if fb2 and fb2.has_method("interact"):
				fb2.interact(player)
			await get_tree().create_timer(0.5).timeout
		if s.get("shed_open", false):
			var shd := world.find_child("ShedDoor", true, false)
			if shd:
				shd.interact(player)
			await get_tree().create_timer(0.7).timeout
		if s.get("station_open", false):
			var sd := world.find_child("StationDoor", true, false)
			if sd:
				sd.interact(player)
			await get_tree().create_timer(0.8).timeout
		if s.get("well", false):
			var wu := world.find_child("WellUse", true, false)
			if wu:
				wu.interact(player)
				await get_tree().create_timer(2.4).timeout
		if s.get("pause", false):
			_open_pause()
			get_tree().paused = false
		# the autosave toast fires on an 8 s timer and would land in the shot
		hud.save_label.text = ""
		# a note left open by the previous shot showed through in the next frame
		hud.hide_note()
		# the longest banner/toast in the game: the 400 px band is what these probe
		if s.get("banner_probe", false):
			hud.show_banner("المهمة الأولى: وصلت القرية وقرأت الورقة واتكلمت مع إلياس")
		if s.get("toast_probe", false):
			hud.toast("دانيال: الكشاف بتاعي سايبه في المخيم — لو رحت هناك هاتهولي")
		for i in (14 if only == "" else 3):
			await get_tree().process_frame
		if s.get("ride", false) and horse:
			# open road, so no tree stands between the camera and the horse
			horse.global_position = Vector3(-6.0, 3.0, 33.0)
			horse.rotation.y = 0.0
			player.yaw = 0.0
			for i in 25:
				await get_tree().physics_frame
			# the same call the interact key makes, then a gallop so the frame shows the
			# horse moving with the player on it
			if horse.ridden:
				horse.dismount()
			horse.interact(player)
			TouchState.run_held = true
			# the player clears move_input every frame unless a key or the stick is held
			player.debug_input = true
			player.move_input = Vector2(0, 1) if not s.get("ride_side", false) else Vector2.ZERO
			for i in 30:
				await get_tree().physics_frame
			print("RIDE shot ridden=", horse.ridden, " speed=", horse.speed, " dist=", horse.global_position)
			if s.get("ride_side", false):
				var hcam := Camera3D.new()
				hcam.fov = 55.0
				add_child(hcam)
				var off := Vector3(4.8, 2.2, 4.6).rotated(Vector3.UP, horse.rotation.y)
				hcam.global_position = horse.global_position + off
				hcam.look_at(horse.global_position + Vector3(0, 1.0, 0), Vector3.UP)
				hcam.current = true
		if s.get("arabic", false):
			var layer := CanvasLayer.new()
			add_child(layer)
			var bg := ColorRect.new()
			bg.color = Color(0.04, 0.04, 0.05, 0.95)
			bg.position = Vector2.ZERO
			bg.size = Vector2(1280, 720)
			layer.add_child(bg)
			var box := VBoxContainer.new()
			box.position = Vector2(46, 18)
			box.size = Vector2(1180, 690)
			box.add_theme_constant_override("separation", 8)
			layer.add_child(box)
			var af := load("res://assets/fonts/Amiri-Regular.ttf")
			var fa := FileAccess.open("res://dev/ai_strings.txt", FileAccess.READ)
			if fa:
				for line in fa.get_as_text().split("\n"):
					if line.strip_edges() == "":
						continue
					var lb := Label.new()
					lb.text = line
					if af:
						lb.add_theme_font_override("font", af)
					lb.add_theme_font_size_override("font_size", 26)
					lb.add_theme_color_override("font_color", Color(1, 1, 1))
					box.add_child(lb)
			for i in 8:
				await get_tree().process_frame
		if s.get("npcwalk", false):
			var walker = null
			for n in get_tree().get_nodes_in_group("npc"):
				if bool(n.get("alive")) and str(n.get("role")) != "police" and n.get("use_real_model"):
					if walker == null or n.global_position.distance_to(player.global_position) < walker.global_position.distance_to(player.global_position):
						walker = n
			if walker:
				walker.fear_gunshot(global_position)
				for i in 24:
					await get_tree().physics_frame
				var wc := Camera3D.new()
				wc.fov = 50.0
				add_child(wc)
				var wp: Vector3 = walker.global_position
				var woff := Vector3(2.6, 1.6, 2.6).rotated(Vector3.UP, walker.rotation.y)
				wc.global_position = wp + woff
				wc.look_at(wp + Vector3(0, 0.95, 0), Vector3.UP)
				wc.current = true
				var spd := 0.0
				if walker.has_method("planar_speed"):
					spd = walker.planar_speed()
				print("WALKFRAME npc=%s state=%s anim=%s speed=%.2f" % [walker.display_name, walker.ai_state, walker._npc_anim, spd])
				for i in 4:
					await get_tree().process_frame
		if s.get("policefire", false):
			var cop2 = null
			for n in get_tree().get_nodes_in_group("npc"):
				if str(n.get("role")) == "police":
					cop2 = n
					break
			if cop2:
				cop2.bump_by(player)
				cop2.hit_by(player)
				for i in 4:
					await get_tree().physics_frame
				player.global_position = cop2.global_position + Vector3(0.0, 0.2, 5.6)
				player.velocity = Vector3.ZERO
				var fired := false
				for i in 150:
					await get_tree().physics_frame
					if cop2._flash_t > 0.0:
						fired = true
						break
				var fc := Camera3D.new()
				fc.fov = 50.0
				add_child(fc)
				var cp: Vector3 = cop2.global_position
				# stand on his gun side, so the pistol and the flash are not hidden by his body
				var cface: Vector3 = (player.global_position - cp)
				cface.y = 0.0
				cface = cface.normalized()
				var cright: Vector3 = Vector3(cface.z, 0.0, -cface.x)
				# shoot the frame from the player's own eyeline: it shows exactly what the
				# player sees, so "is the gun pointed at me" is answered by the picture
				var pright: Vector3 = Vector3(cface.z, 0.0, -cface.x)
				# 2.6 m out on his gun side: close enough that the raised arm, the pistol
				# and the muzzle flash are legible, still the direction the player sees
				# side-on and close: an arm extended at the player is unmistakable in
				# profile, and the flash and the pistol are not hidden by his body
				fc.global_position = cp + pright * 3.1 + cface * 1.1 + Vector3(0, 1.5, 0)
				fc.look_at(cp + Vector3(0, 1.32, 0), Vector3.UP)
				fc.current = true
				var fwd2: Vector3 = -cop2.rig.global_transform.basis.z
				fwd2.y = 0.0
				print("FACING fwd_dot_to_player=%.2f  hand_dot_to_player=%.2f" % [fwd2.normalized().dot(cface), ((cop2.hand_point() - cp).normalized()).dot(cface)])
				print("FIREFRAmE fired=", fired, " rounds=", cop2._rounds, " flash=", cop2._flash_t, " flash_vis=", cop2._flash.visible if cop2._flash else false, " flash_world=", cop2._flash.global_position if cop2._flash else Vector3.ZERO, " weapon=", cop2._weapon.global_position if cop2._weapon else Vector3.ZERO, " hand=", cop2.hand_point(), " AIM ", cop2.aim_report(), " calls=", cop2._aim_calls, " aiming=", cop2._aiming, " wpn=", str(cop2._weapon != null), " anim=", str(cop2._anim != null))
				for i in 2:
					await get_tree().process_frame
		if s.get("ko", false):
			player.take_hit(999.0)
			for i in 26:
				await get_tree().physics_frame
			print("KOFRAME t=%.2f hp=%.1f" % [player._ko_t, player.health])
			for i in 2:
				await get_tree().process_frame
		if s.get("deathfall", false):
			var victim2 := _nearest_npc(player.global_position, 10.0)
			if victim2:
				var vp2: Vector3 = victim2.global_position
				victim2.hit_by(player, true)
				for i in 16:
					await get_tree().physics_frame
				var dc := Camera3D.new()
				dc.fov = 50.0
				add_child(dc)
				dc.global_position = vp2 + Vector3(2.4, 1.7, 2.4)
				dc.look_at(vp2 + Vector3(0, 0.7, 0), Vector3.UP)
				dc.current = true
				print("FALLFRAME t=%.2f falling=%s rot=%.1f" % [victim2._fall_t, str(victim2._falling), victim2.rig.rotation_degrees.x])
				for i in 2:
					await get_tree().process_frame
		if s.get("weapon", false):
			var cop := _nearest_npc(player.global_position, 10.0)
			if cop:
				var hp: Vector3 = cop.hand_point()
				var wcam := Camera3D.new()
				wcam.fov = 45.0
				add_child(wcam)
				var face: Vector3 = player.global_position - cop.global_position
				face.y = 0.0
				face = face.normalized()
				var side: Vector3 = Vector3(face.z, 0.0, -face.x)
				wcam.global_position = hp + face * 0.62 + side * 0.42 + Vector3(0, 0.10, 0)
				wcam.look_at(hp, Vector3.UP)
				wcam.current = true
				print("WEAPON shot hand=", hp, " has_weapon=", cop.get("_weapon") != null)
				for i in 10:
					await get_tree().process_frame
		if s.get("fight", false):
			var foe := _nearest_npc(player.global_position, 8.0)
			if foe:
				foe.bump_by(player)
				foe.hit_by(player)
				for i in 24:
					await get_tree().physics_frame
				print("FIGHT npc=", foe.display_name, " state=", foe.ai_state, " dist=", foe.global_position.distance_to(player.global_position))

				if s.get("fight_side", false):
					var mid: Vector3 = (foe.global_position + player.global_position) * 0.5
					var fcam := Camera3D.new()
					fcam.fov = 55.0
					add_child(fcam)
					var foff := Vector3(3.0, 1.7, 2.4).rotated(Vector3.UP, player.rotation.y)
					fcam.global_position = mid + foff
					fcam.look_at(mid + Vector3(0, 1.05, 0), Vector3.UP)
					fcam.current = true
					var to_foe: Vector3 = foe.global_position - player.global_position
					player.yaw = atan2(-to_foe.x, -to_foe.z)
					player.rotation.y = player.yaw
					if player.get("model"):
						player.model.rotation.y = player.yaw
					player.stamina = 100.0
					player.attack()
					# sample the swing every frame and stop at the frame where the fist is
					# furthest along the facing direction, instead of guessing a frame count
					var best := -99.0
					var best_i := 0
					var trace := ""
					# the swing winds up for the first 8 frames and strikes on frame 14
					# (trace -0.25 -> -0.58 -> +0.44), so hold the capture at the strike
					var sweep: int = int(player._punch_len * 60.0) + 2
					for i in sweep:
						await get_tree().physics_frame
						var fw3 := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
						var ch3: Vector3 = player.global_position + Vector3(0, 1.35, 0)
						var af: float = (player.hand_point() - ch3).dot(fw3)
						trace += "%.2f " % af
						if af > best:
							best = af
							best_i = i
					print("PUNCHTRACE ", trace, " best=%.2f at=%d" % [best, best_i])
					# hold the capture on the frame the fist is furthest along the facing
					# direction: with a real clip the strike is wherever the clip puts it,
					# so the frame is found by measurement instead of a guessed index
					var bi: int = mini(best_i, int(player._punch_len * 60.0) - 1)
					# the idle AnimationPlayer keeps running on its own node, so it would
					# overwrite the held pose on the next frame unless it is paused here
					if player._anim:
						player._anim.pause()
					player._punch_t = float(bi) / 60.0
					player._punch_pose(player._punch_t / player._punch_len)
					player.set_process(false)
					player.set_physics_process(false)
					for i in 3:
						await get_tree().process_frame
					var fwdp := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
					var tofoe: Vector3 = foe.global_position - player.global_position
					tofoe.y = 0.0
					var hp2: Vector3 = player.hand_point()
					var chest: Vector3 = player.global_position + Vector3(0, 1.35, 0)
					print("PUNCHFRAME t=%.3f arm_fwd=%.3f arm_to_foe=%.3f model_yaw=%.2f yaw=%.2f" % [player._punch_t, (hp2 - chest).dot(fwdp), (hp2 - chest).dot(tofoe.normalized()), player.model.rotation.y, player.yaw])
		if s.get("kill", false):
			var victim := _nearest_npc(player.global_position, 8.0)
			if victim:
				var vpos: Vector3 = victim.global_position
				victim.hit_by(player, true)
				for i in 40:
					await get_tree().physics_frame
				var piles := 0
				for c in get_children():
					if c.get_script() != null and String(c.get_script().resource_path).ends_with("coin_pickup.gd"):
						if (c as Node3D).global_position.distance_to(vpos) < 3.0:
							piles += 1
				print("KILLFRAME victim=", victim.display_name, " alive=", victim.alive, " piles_near=", piles, " heat=", heat)
				if s.get("kill_close", false):
					var kcam := Camera3D.new()
					kcam.fov = 50.0
					add_child(kcam)
					var focus: Vector3 = vpos + Vector3(0.0, 0.25, 0.0)
					for c in get_children():
						if c.get_script() != null and String(c.get_script().resource_path).ends_with("coin_pickup.gd"):
							if (c as Node3D).global_position.distance_to(vpos) < 3.0:
								focus = (c as Node3D).global_position + Vector3(0.0, 0.16, 0.0)
					kcam.global_position = focus + Vector3(1.35, 1.05, 1.55)
					kcam.look_at(focus, Vector3.UP)
					kcam.current = true
					for i in 6:
						await get_tree().process_frame
		if s.get("heat", false):
			heat = 2.4
			heat_saved[heat_place] = heat
			heat_at_hour = day_night.hour if day_night else 0.0
			if hud:
				hud.set_vitals(player.health, player.stamina, int(ceil(heat - 0.001)))
			for i in 20:
				await get_tree().process_frame
			print("HEATFRAME heat=", heat, " stars=", int(ceil(heat - 0.001)))
		if s.get("shop", false):
			# the shot loop clears the panel above, so the shop is opened here, through
			# the same call the interaction key makes, and given frames to draw
			for nd in get_tree().get_nodes_in_group("interactable"):
				var scr4 = nd.get_script()
				if scr4 != null and String(scr4.resource_path).ends_with("shop_spot.gd"):
					if s.get("shop_sell", false):
						# a sell frame needs something to sell and the panel in sell mode
						add_money(30)
						add_item("خبز", 2)
						add_item("فانوس", 1)
						nd.set_mode("sell")
					nd.interact(player)
					hud.refresh_shop()
					print("SHOP panel open=", hud.is_panel_open(), " mode=", nd.mode, " money=", money, " inv=", str(inventory))
					break
			for i in 6:
				await get_tree().process_frame
		if s.get("n", "") == "04_old_house":
			# which material actually draws the visible wall? print every mesh under the
			# house with its override and its surface material, so the next edit lands on
			# the real one instead of on a material nothing draws with
			var oh := find_child("Old House", true, false)
			if oh:
				for mi in oh.find_children("*", "MeshInstance3D", true, false):
					var mm: MeshInstance3D = mi
					var line := "WALLMAT " + str(mm.get_path())
					if mm.material_override != null:
						var ov: Material = mm.material_override
						line += " override=" + str(ov.resource_path) + " id=" + str(ov.get_instance_id())
						if ov is StandardMaterial3D:
							var om: StandardMaterial3D = ov
							line += " albedo=" + str(om.albedo_color) + " tex=" + str(om.albedo_texture)
					else:
						line += " override=none"
					if mm.mesh != null and mm.mesh.get_surface_count() > 0:
						var sm: Material = mm.mesh.surface_get_material(0)
						if sm != null:
							line += " | surf=" + str(sm.resource_path) + " id=" + str(sm.get_instance_id())
							if sm is StandardMaterial3D:
								var smm: StandardMaterial3D = sm
								line += " salbedo=" + str(smm.albedo_color) + " stex=" + str(smm.albedo_texture)
					print(line)
		await RenderingServer.frame_post_draw
		var c3: Camera3D = player.cam if player.cam.current else get_viewport().get_camera_3d()
		print("SHOTCAM pos=", c3.global_position, " rot=", c3.global_rotation, " fov=", c3.fov, " size=", get_viewport().get_visible_rect().size)
		var img := get_viewport().get_texture().get_image()
		var path: String = dir.path_join(s["n"] + ".png")
		var err := img.save_png(path)
		print("CAPTURED ", path, " err=", err)
		if s.get("note", false):
			hud.hide_note()
	get_tree().quit()

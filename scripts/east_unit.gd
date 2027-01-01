extends Node3D
## The eastern unit: two figures walk up the road to the gate once Adam has
## sent his signal from it (stage 20). They stop just outside the gate and the
## leader is the one Adam talks to, which opens chapter five.

const DIR := Vector3(0.479, 0.0, -0.878)      # along the eastern road, towards the gate
const GATE := Vector3(28.0, 0.0, -70.0)
const SPEED := 2.0
const LEADER_SIDE := 1.4
const SCOUT_SIDE := -1.3
const START_D := 16.0                          # how far beyond the gate they come from
const STOP_D := 3.0                            # where they stop, outside the gate

var world: Node = null
var leader: Area3D = null
var scout: Area3D = null

var _walking := false
var _done := false
var _marching := false
var _village := false
var _station := false
var _tower := false
var _leg := "village"
var _far_time := 0.0
var _chasing := false
var _path: Array = []
var _wp := 0
var _hold := false
var _hut := false

func _ready() -> void:
	add_to_group("east_unit")
	# the two soldiers are spawned by game.gd the same way the village NPCs are,
	# so they are built exactly like the figures that already render
	_ensure()
	_set_d(START_D)

func _ensure() -> bool:
	if leader == null:
		leader = get_tree().get_first_node_in_group("east_unit_unitleader") as Area3D
	if scout == null:
		scout = get_tree().get_first_node_in_group("east_unit_unitscout") as Area3D
	return leader != null and scout != null

func _make(n: String, who: String, col: Color, side: float) -> Area3D:
	var npc := Area3D.new()
	npc.name = n
	npc.set_script(load("res://scripts/npc.gd"))
	npc.set("display_name", who)
	npc.set("coat_color", col)
	npc.set("hat", false)
	npc.set("use_real_model", true)
	npc.set("model_set", "swat")
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 2.0
	cs.shape = sp
	cs.position = Vector3(0, 1.0, 0)
	npc.add_child(cs)
	# build them on the scene root, the same way the village NPCs are built,
	# instead of inside this node while the world is still being assembled
	add_child(npc)
	npc.set_meta("side", side)
	npc.add_to_group("east_unit_" + n.to_lower())
	return npc

func _at_ground(x: float, z: float) -> Vector3:
	var y := 0.0
	if world != null and world.has_method("_road_ground"):
		y = float(world.call("_road_ground", x, z))
	return Vector3(x, y, z)

func _perp() -> Vector3:
	return Vector3(-DIR.z, 0.0, DIR.x)

func _at(d: float, side: float) -> Vector3:
	var p := GATE + DIR * d + _perp() * side
	var y := 0.0
	if world != null and world.has_method("_road_ground"):
		y = float(world.call("_road_ground", p.x, p.z))
	return Vector3(p.x, y, p.z)

func _set_d(d: float) -> void:
	if not _ensure():
		return
	var ls: float = LEADER_SIDE
	var ss: float = SCOUT_SIDE
	leader.global_position = _at(d, ls)
	scout.global_position = _at(d + 1.5, ss)
	var yaw := atan2(-DIR.x, -DIR.z)
	leader.rotation.y = yaw
	scout.rotation.y = yaw

func _process(delta: float) -> void:
	if not _ensure():
		return
	var game := get_tree().get_first_node_in_group("game")
	var st := 0
	if game != null and game.get("stage") != null:
		st = int(game.get("stage"))
	if st < 20:
		return
	# chapter five: once Adam has talked to the leader, the unit walks back to
	# the village along the eastern road, waiting whenever Adam falls behind
	if st >= 21 and _done and not _marching and not _village:
		_begin_march()
	# chapter five, second leg: from the village up to the station door
	if st >= 22 and _village and not _marching and not _station:
		_begin_station_march()
	# third leg: the radio sends them to the tower on the second hill
	if st >= 24 and _station and not _marching and not _tower:
		_begin_tower_march()
	# chapter six: they come back down to the station to send the report
	if st >= 26 and _tower and not _marching:
		_tower = false
		_station = true
		leader.global_position = _at_ground(-5.0, -52.6)
		scout.global_position = _at_ground(-7.2, -52.9)
		leader.rotation.y = 0.0
		scout.rotation.y = 0.0
		print("TEST east unit back at station for the report")
	if _marching:
		_march(delta)
		return
	if _done:
		return
	if not _walking:
		_walking = true
	var target := _at(STOP_D, LEADER_SIDE)
	var here := leader.global_position
	var flat_target := Vector3(target.x, here.y, target.z)
	var to := flat_target - here
	var dist := to.length()
	if dist <= 0.12:
		_done = true
		_walking = false
		print("TEST east unit arrived at gate")
		return
	var step := minf(SPEED * delta, dist)
	var nxt := here + to.normalized() * step
	nxt.y = target.y
	leader.global_position = nxt
	scout.global_position = _at(STOP_D + 1.5, SCOUT_SIDE)

func _begin_station_march() -> void:
	_leg = "station"
	_marching = true
	_wp = 0
	_hold = false
	_path.clear()
	var pts := [Vector3(1.0, 0, 9.5), Vector3(0.0, 0, -4.0), Vector3(-2.0, 0, -18.0),
		Vector3(-4.0, 0, -30.0), Vector3(-6.0, 0, -40.0), Vector3(-6.0, 0, -47.0),
		Vector3(-6.0, 0, -50.5)]
	for p in pts:
		var v: Vector3 = p
		var y := 0.0
		if world != null and world.has_method("_road_ground"):
			y = float(world.call("_road_ground", v.x, v.z))
		_path.append(Vector3(v.x, y, v.z))
	print("TEST east unit station march started waypoints=", _path.size())

func _begin_tower_march() -> void:
	_leg = "tower"
	_marching = true
	_wp = 0
	_hold = false
	_path.clear()
	var pts := [Vector3(-6.0, 0, -50.5), Vector3(-6.0, 0, -44.0), Vector3(0.0, 0, -38.0),
		Vector3(12.0, 0, -38.0), Vector3(24.0, 0, -42.0), Vector3(34.0, 0, -46.0),
		Vector3(41.0, 0, -49.0)]
	for p in pts:
		var v: Vector3 = p
		var y := 0.0
		if world != null and world.has_method("_road_ground"):
			y = float(world.call("_road_ground", v.x, v.z))
		_path.append(Vector3(v.x, y, v.z))
	print("TEST east unit tower march started waypoints=", _path.size())

func _begin_march() -> void:
	_leg = "village"
	_marching = true
	_wp = 0
	_path.clear()
	var pts := [Vector3(26.5, 0, -67.6), Vector3(24.4, 0, -63.4), Vector3(16.0, 0, -63.4),
		Vector3(7.6, 0, -63.4), Vector3(7.6, 0, -58.0), Vector3(6.0, 0, -50.0),
		Vector3(2.0, 0, -38.0), Vector3(-2.0, 0, -24.0), Vector3(-4.0, 0, -10.0),
		Vector3(0.5, 0, 6.0), Vector3(1.0, 0, 9.5)]
	for p in pts:
		var v: Vector3 = p
		var y := 0.0
		if world != null and world.has_method("_road_ground"):
			y = float(world.call("_road_ground", v.x, v.z))
		# over the river the road is a plank bridge, not terrain: the terrain
		# height there is the riverbed, which would put the unit under the deck
		if v.x > 9.0 and v.x < 23.0 and absf(v.z + 63.4) < 2.5:
			y = maxf(y, -0.09)
		_path.append(Vector3(v.x, y, v.z))
	print("TEST east unit march started waypoints=", _path.size())

func _march(delta: float) -> void:
	if _hold:
		return
	if _wp >= _path.size():
		_finish_march()
		return
	var player := get_tree().get_first_node_in_group("player")
	var target: Vector3 = _path[_wp]
	var chasing := false
	# wait for Adam instead of leaving him behind
	if player != null:
		var gap: float = (player as Node3D).global_position.distance_to(leader.global_position)
		if gap > 9.0:
			_far_time += delta
			if _far_time < 12.0:
				var yaw_wait := atan2(-(target.x - leader.global_position.x), -(target.z - leader.global_position.z))
				leader.rotation.y = yaw_wait
				return
			# he has been far away for a while: walk to him instead of standing
			# still in the middle of the road, so the unit can never be lost
			if not _chasing:
				_chasing = true
				print("TEST east unit chasing player")
			target = (player as Node3D).global_position
			chasing = true
		else:
			_far_time = 0.0
			_chasing = false
	var to := target - leader.global_position
	to.y = 0.0
	var dist := to.length()
	if dist <= 0.35:
		if chasing:
			_chasing = false
			_far_time = 0.0
			return
		_wp += 1
		if _wp >= _path.size():
			_finish_march()
		return
	var step := minf(SPEED * delta, dist)
	var nxt := leader.global_position + to.normalized() * step
	nxt.y = target.y if chasing else target.y
	leader.global_position = nxt
	leader.rotation.y = atan2(-to.normalized().x, -to.normalized().z)
	var back := leader.global_position - to.normalized() * 1.5
	back.y = target.y
	scout.global_position = back
	scout.rotation.y = leader.rotation.y

func _finish_march() -> void:
	_marching = false
	var player := get_tree().get_first_node_in_group("player")
	var game := get_tree().get_first_node_in_group("game")
	if _leg == "tower":
		if _tower:
			return
		_tower = true
		print("TEST east unit reached tower")
		# the soldiers stand at the foot of the mast, in the same frame as Adam,
		# so the scene at the tower shows all of them looking up at the boom
		# stand them where Adam is standing, so they are on the same ground he is
		var ppos := Vector3(41.0, 0.0, -52.0)
		if player != null:
			ppos = (player as Node3D).global_position
		leader.global_position = _at_ground(ppos.x - 3.4, ppos.z + 1.4)
		leader.rotation.y = deg_to_rad(35.0)
		scout.global_position = _at_ground(ppos.x - 4.6, ppos.z + 2.4)
		scout.rotation.y = deg_to_rad(25.0)
		if player != null and (player as Node3D).global_position.distance_to(leader.global_position) <= 16.0:
			if game != null and game.has_method("on_unit_reached_tower"):
				game.call("on_unit_reached_tower")
		return
	if _leg == "hut":
		if _hut:
			return
		_hut = true
		# the last waypoint is the hut itself: standing on it put the leader inside
		# the building, so he waits outside the door where the scene can see him
		leader.global_position = _at_ground(-20.2, -67.2)
		leader.rotation.y = deg_to_rad(215.0)
		scout.global_position = _at_ground(-18.8, -66.2)
		scout.rotation.y = deg_to_rad(205.0)
		print("TEST east unit reached the north hut")
		if player != null and (player as Node3D).global_position.distance_to(leader.global_position) <= 20.0:
			if game != null and game.has_method("on_unit_at_hut"):
				game.call("on_unit_at_hut")
		return
	if _leg == "station":
		if _station:
			return
		_station = true
		print("TEST east unit reached station")
		if player != null and (player as Node3D).global_position.distance_to(leader.global_position) <= 16.0:
			if game != null and game.has_method("on_unit_reached_station"):
				game.call("on_unit_reached_station")
		return
	if _village:
		return
	_village = true
	print("TEST east unit reached village")
	if player == null:
		return
	if (player as Node3D).global_position.distance_to(leader.global_position) <= 16.0:
		if game != null and game.has_method("on_unit_reached_village"):
			game.call("on_unit_reached_village")

## Chapter ten: the unit walks with Adam from the east gate to the north hut.
func follow_to_hut() -> void:
	if not _ensure():
		return
	if _marching or _hut:
		return
	_leg = "hut"
	_marching = true
	_wp = 0
	_hold = false
	_chasing = false
	_far_time = 0.0
	_done = false
	_walking = true
	_village = true
	_station = true
	_tower = true
	_path.clear()
	# the walk keeps south of the station: the first version cut straight through
	# the building and the unit walked out of its far wall
	var pts := [Vector3(24.0, 0, -67.5), Vector3(17.0, 0, -66.0), Vector3(8.0, 0, -64.0),
		Vector3(0.0, 0, -62.5), Vector3(-8.0, 0, -63.5), Vector3(-15.0, 0, -65.5),
		Vector3(-20.0, 0, -68.0), Vector3(-24.0, 0, -70.0)]
	for p in pts:
		var v: Vector3 = p
		var y := 0.0
		if world != null and world.has_method("_road_ground"):
			y = float(world.call("_road_ground", v.x, v.z))
		_path.append(Vector3(v.x, y, v.z))
	print("TEST east unit following Adam to the hut waypoints=", _path.size())

## Test hook: put the unit at the tower.
func warp_to_tower() -> void:
	if leader == null:
		return
	_begin_tower_march()
	_hold = true
	var last: Vector3 = _path[_path.size() - 1]
	leader.global_position = last
	scout.global_position = last + Vector3(1.2, 0, 1.0)
	_station = true
	_finish_march()

## Test hook: put the unit at the station door.
func warp_to_station() -> void:
	if leader == null:
		return
	_begin_station_march()
	_hold = true
	var last: Vector3 = _path[_path.size() - 1]
	leader.global_position = last
	scout.global_position = last + Vector3(1.1, 0, 1.2)
	_village = true
	_finish_march()

## Test hook: park the unit on a march waypoint (used for screenshots).
func warp_to_waypoint(i: int) -> void:
	if leader == null:
		return
	if _path.is_empty():
		_begin_march()
	var idx := clampi(i, 0, _path.size() - 1)
	var p: Vector3 = _path[idx]
	leader.global_position = p
	var yaw := atan2(-DIR.x, -DIR.z)
	leader.rotation.y = yaw
	var back := p - DIR * 1.5
	scout.global_position = back
	scout.rotation.y = yaw
	_marching = true
	_hold = true
	_done = true

## Test hook: put the unit at the village end of the march.
func warp_to_village() -> void:
	if leader == null:
		return
	if _path.is_empty():
		_begin_march()
	var last: Vector3 = _path[_path.size() - 1]
	leader.global_position = last
	scout.global_position = last + Vector3(0.9, 0, 1.4)
	_marching = false
	_finish_march()

## Test hook: put the unit at the gate without waiting for the walk.
## Test hook: park the unit on a point of the hut walk.
func warp_along_hut_path(i: int) -> void:
	if not _ensure():
		return
	_marching = false
	_hold = false
	_hut = false
	follow_to_hut()
	_hold = true
	var idx := clampi(i, 0, _path.size() - 1)
	var p: Vector3 = _path[idx]
	leader.global_position = p
	leader.rotation.y = atan2(24.0, 11.0)
	scout.global_position = p + Vector3(1.3, 0, 1.1)
	scout.rotation.y = leader.rotation.y

## Test hook: put the unit at the north hut.
func warp_to_hut() -> void:
	if not _ensure():
		return
	# the chain can reach here while another march is still running, which would
	# make follow_to_hut() return without doing anything
	_marching = false
	_hold = false
	_hut = false
	follow_to_hut()
	_hold = true
	var last: Vector3 = _path[_path.size() - 1]
	leader.global_position = last + Vector3(1.6, 0, 1.2)
	scout.global_position = last + Vector3(2.8, 0, 2.0)
	_finish_march()

func warp_arrived() -> void:
	if leader == null:
		return
	_set_d(STOP_D)
	_done = true
	_walking = false

## Chapter ten: the unit comes back up the road to the gate in the morning.
func march_to_gate() -> void:
	if not _ensure():
		return
	_marching = false
	_hold = false
	_chasing = false
	_done = false
	_walking = true
	# close the earlier legs, or the stage checks in _process start a station or
	# tower march over the top of this one
	_village = true
	_station = true
	_tower = true
	_set_d(START_D)
	print("TEST east unit marching to the gate for chapter ten")

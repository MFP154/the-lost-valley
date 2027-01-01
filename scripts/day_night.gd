extends Node
var _dbg_once := false
## Day/night cycle for THE LOST VALLEY.
##
## One in-game day is DAY_SECONDS of real time (24 real minutes = 24 in-game hours,
## so one real second is one in-game minute). The sun swings from sunrise to sunset,
## the sky gradient, ambient light and fog follow it, and a cool moon takes over
## once the sun is down. Sleep jumps the clock to the next morning.
##
## Everything is driven by one number: `hour` (0..24). Nothing else in the game
## has to know what time it is unless it asks.

signal hour_changed(hour: float)

const DAY_SECONDS := 1440.0
const SUNRISE := 6.0
const SUNSET := 19.5
const MORNING := 7.0

var hour := 9.0
var running := true
var time_scale := 1.0
var base_ambient := 0.95
# the sky re-bakes its radiance when any of these change, so the update is throttled
# to a step of the clock instead of running every frame
var _applied_at := -99.0

var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var env: Environment
var night_material: ShaderMaterial = null

# hour, sky top, sky horizon, ground horizon, ground bottom, fog,
# sun colour, sun energy, ambient scale
const KEYS := [
	[0.0,  Color(0.030, 0.040, 0.085), Color(0.072, 0.086, 0.140), Color(0.035, 0.040, 0.058), Color(0.012, 0.014, 0.022), Color(0.070, 0.085, 0.130), Color(0.55, 0.65, 0.95), 0.00, 0.34],
	[4.5,  Color(0.075, 0.100, 0.180), Color(0.250, 0.230, 0.265), Color(0.120, 0.115, 0.110), Color(0.030, 0.032, 0.038), Color(0.150, 0.158, 0.205), Color(0.80, 0.62, 0.70), 0.00, 0.44],
	[6.0,  Color(0.260, 0.340, 0.520), Color(0.950, 0.620, 0.400), Color(0.520, 0.400, 0.320), Color(0.140, 0.120, 0.100), Color(0.620, 0.550, 0.500), Color(1.00, 0.62, 0.36), 1.20, 0.64],
	[8.0,  Color(0.300, 0.450, 0.660), Color(0.850, 0.870, 0.850), Color(0.540, 0.550, 0.480), Color(0.180, 0.190, 0.160), Color(0.760, 0.800, 0.810), Color(1.00, 0.93, 0.82), 2.20, 1.00],
	[12.0, Color(0.280, 0.440, 0.680), Color(0.880, 0.900, 0.900), Color(0.560, 0.570, 0.500), Color(0.180, 0.190, 0.160), Color(0.780, 0.820, 0.830), Color(1.00, 0.97, 0.90), 2.60, 1.06],
	[17.0, Color(0.300, 0.440, 0.650), Color(0.880, 0.860, 0.800), Color(0.560, 0.530, 0.460), Color(0.180, 0.180, 0.150), Color(0.780, 0.780, 0.760), Color(1.00, 0.92, 0.78), 2.20, 1.00],
	[19.5, Color(0.240, 0.280, 0.460), Color(0.950, 0.550, 0.320), Color(0.480, 0.360, 0.280), Color(0.140, 0.110, 0.090), Color(0.640, 0.500, 0.440), Color(1.00, 0.55, 0.30), 0.90, 0.60],
	[21.0, Color(0.080, 0.100, 0.185), Color(0.190, 0.175, 0.250), Color(0.085, 0.085, 0.108), Color(0.024, 0.026, 0.034), Color(0.125, 0.135, 0.190), Color(0.70, 0.70, 0.95), 0.00, 0.38],
	[24.0, Color(0.030, 0.040, 0.085), Color(0.072, 0.086, 0.140), Color(0.035, 0.040, 0.058), Color(0.012, 0.014, 0.022), Color(0.070, 0.085, 0.130), Color(0.55, 0.65, 0.95), 0.00, 0.34],
]

func setup() -> void:
	add_to_group("day_night")
	apply()

func _process(delta: float) -> void:
	if not _dbg_once:
		_dbg_once = true
		print("NODE1 day_night")
	if not running:
		return
	var before := hour
	hour = fmod(hour + delta * time_scale * 24.0 / DAY_SECONDS, 24.0)
	if hour < 0.0:
		hour += 24.0
	if int(before) != int(hour):
		hour_changed.emit(hour)
	if absf(hour - _applied_at) >= 0.02:
		apply()

func is_night() -> bool:
	return hour < SUNRISE or hour > SUNSET

## Sun elevation in degrees: 0 on the horizon, 90 overhead, negative below it.
func sun_elevation() -> float:
	var ang := (hour - 6.0) / 24.0 * TAU
	return rad_to_deg(asin(clampf(sin(ang), -1.0, 1.0)))

## 12-hour clock, the way the player reads it: 12 at noon, 5 at sunset, 1 at night.
func clock_text() -> String:
	var h := int(floor(hour)) % 12
	if h == 0:
		h = 12
	var m := int(floor((hour - floor(hour)) * 60.0))
	return "%d:%02d" % [h, m]

## Jump the clock forward to `target` on the next day (or today if it is still ahead).
func sleep_until(target: float = MORNING) -> void:
	hour = fmod(target, 24.0)
	hour_changed.emit(hour)
	apply()

func _sample(h: float) -> Array:
	for i in range(KEYS.size() - 1):
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h >= float(a[0]) and h <= float(b[0]):
			var span: float = maxf(0.0001, float(b[0]) - float(a[0]))
			var t: float = clampf((h - float(a[0])) / span, 0.0, 1.0)
			# smoothstep so dawn and dusk do not snap
			t = t * t * (3.0 - 2.0 * t)
			var out: Array = [h]
			for k in range(1, 6):
				out.append((a[k] as Color).lerp(b[k] as Color, t))
			out.append((a[6] as Color).lerp(b[6] as Color, t))
			out.append(lerpf(float(a[7]), float(b[7]), t))
			out.append(lerpf(float(a[8]), float(b[8]), t))
			return out
	return KEYS[0]

func apply() -> void:
	if sky_mat == null or env == null or sun == null:
		return
	_applied_at = hour
	var k := _sample(hour)
	sky_mat.sky_top_color = k[1]
	sky_mat.sky_horizon_color = k[2]
	sky_mat.ground_horizon_color = k[3]
	sky_mat.ground_bottom_color = k[4]
	env.fog_light_color = k[5]
	env.ambient_light_energy = base_ambient * float(k[8])
	sun.light_color = k[6]
	sun.light_energy = float(k[7])
	if night_material:
		# windows come on through the last hour of daylight and go off after sunrise
		var lit := 0.0
		if hour > SUNSET - 1.2 or hour < SUNRISE - 0.4:
			lit = 1.0
		elif hour > SUNSET - 2.2:
			lit = clampf((hour - (SUNSET - 2.2)) / 1.0, 0.0, 1.0)
		night_material.set_shader_parameter("night_mix", lit)

	# the sun travels a full circle: east at 6:00, overhead at 12:00, west at 18:00
	var ang := (hour - 6.0) / 24.0 * TAU
	var dir := Vector3(-cos(ang), -sin(ang), 0.34).normalized()
	if sun.global_position.distance_to(sun.global_position + dir) > 0.001:
		sun.look_at(sun.global_position + dir, Vector3.UP)
	sun.visible = float(k[7]) > 0.02
	if moon:
		moon.light_energy = 0.85 if sun_elevation() < 2.0 else 0.0
		moon.visible = moon.light_energy > 0.01
		if moon.visible:
			var mdir := Vector3(cos(ang), sin(ang), 0.42).normalized()
			moon.look_at(moon.global_position + mdir, Vector3.UP)

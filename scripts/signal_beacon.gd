extends Node3D
## The trace of mission two: a mast on the far hill with a warning lamp and a low hum.
## It stays dark and silent until the station report is read.

const HUM_PATH := "res://audio/signal_hum.wav"

var active := false
var _lamp: OmniLight3D
var _bulb: MeshInstance3D
var _sound: AudioStreamPlayer3D
var _t := 0.0

func _ready() -> void:
	add_to_group("signal_beacon")
	_lamp = get_node_or_null("Lamp") as OmniLight3D
	_bulb = get_node_or_null("Bulb") as MeshInstance3D
	_sound = get_node_or_null("Hum") as AudioStreamPlayer3D
	_set_lit(false)

func activate() -> void:
	if active:
		return
	active = true
	_set_lit(true)
	if _sound and _sound.stream and not _sound.playing:
		_sound.play()

func antenna_up() -> void:
	# with the boom up the mast is broadcasting again: the hum drops and steadies
	if _sound and _sound.stream and not _sound.playing:
		_sound.play()
	if _sound:
		var tw := create_tween()
		tw.tween_property(_sound, "pitch_scale", 0.74, 2.0)
	if _lamp:
		_lamp.visible = true
	if _bulb:
		_bulb.visible = true

func _set_lit(on: bool) -> void:
	if _lamp:
		_lamp.visible = on
		_lamp.light_energy = 0.0
	if _bulb:
		_bulb.visible = on

func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	var p := 0.5 + 0.5 * sin(_t * 2.1)
	if _lamp:
		_lamp.light_energy = 1.1 + 2.9 * p
	if _bulb and _bulb.material_override is StandardMaterial3D:
		var m: StandardMaterial3D = _bulb.material_override
		m.emission_energy_multiplier = 0.9 + 1.4 * p

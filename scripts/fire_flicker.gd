extends Node3D
## A camp fire is not a lamp: nudge the light energy every tenth of a second.

var _t := 0.0
var _lights: Array[OmniLight3D] = []
var _base: Array[float] = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	for n in get_children():
		if n is OmniLight3D:
			_lights.append(n as OmniLight3D)
			_base.append((n as OmniLight3D).light_energy)

func _process(delta: float) -> void:
	_t += delta
	if _t < 0.1:
		return
	_t = 0.0
	for i in _lights.size():
		var f := 1.0 + _rng.randf_range(-0.14, 0.12)
		_lights[i].light_energy = _base[i] * f

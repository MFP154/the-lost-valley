extends Node
## Boot guard: shows something on screen immediately and, if the game never
## starts, shows a readable message instead of a black screen.

var layer: CanvasLayer
var label: Label
var _started := false

func _ready() -> void:
	layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.10)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_CENTER)
	label.position = Vector2(-360, -80)
	label.size = Vector2(720, 160)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	label.text = "الوادي المفقود\nجاري التحميل..."
	layer.add_child(label)
	var t := Timer.new()
	t.wait_time = 12.0
	t.one_shot = true
	t.timeout.connect(_still_loading)
	add_child(t)
	t.start()

func game_ready() -> void:
	_started = true
	if layer:
		layer.queue_free()

func _still_loading() -> void:
	if _started:
		return
	label.text = "اللعبة اتأخرت في التشغيل على الجهاز ده.\n\nإصدار المحرك: " + str(Engine.get_version_info().get("string", "?")) + "\nالشاشة: " + str(DisplayServer.window_get_size()) + "\nالمعالج: " + OS.get_processor_name() + "\n\nابعت الصورة دي وأنا هعرف المشكلة منين."
	label.add_theme_font_size_override("font_size", 22)

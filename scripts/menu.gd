extends Control
## Main menu: new game, continue, quit. Built in code, Arabic first.

var font: FontFile

func _ready() -> void:
	var path := "res://assets/fonts/Amiri-Regular.ttf"
	if ResourceLoader.exists(path):
		font = load(path)
	_build()
	var boot := get_node_or_null("/root/Boot")
	if boot:
		boot.game_ready()
	if OS.get_environment("LV_CAPTURE") != "":
		_capture()

func _capture() -> void:
	var dir := OS.get_environment("LV_CAPTURE")
	DirAccess.make_dir_recursive_absolute(dir)
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := dir.path_join("00_menu.png")
	print("CAPTURED ", path, " err=", img.save_png(path))
	get_tree().quit()

func _styled_button(text: String, size := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 68)
	b.add_theme_font_size_override("font_size", size)
	if font:
		b.add_theme_font_override("font", font)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.13, 0.86)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.72, 0.64, 0.45, 0.85)
	sb.set_content_margin_all(12)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	return b

func _save_summary() -> String:
	var cfg := ConfigFile.new()
	if cfg.load("user://save.cfg") != OK:
		return "مفيش حفظ لسه — ابدأ لعبة جديدة"
	var when := str(cfg.get_value("meta", "saved_at", ""))
	var st := int(cfg.get_value("game", "stage", 1))
	var where := "الطريق للقرية"
	if st >= 6:
		where = "بعد ما رجعت الدفتر"
	elif st == 5:
		where = "عند المخيم"
	elif st >= 2:
		where = "عند القرية"
	var progress := "المهمة الأولى — خطوة " + str(clampi(st, 1, 5)) + " من 5"
	if st >= 6:
		progress = "المهمة الأولى اكتملت"
	return "آخر حفظ: " + (when if when != "" else "من شوية") + " — " + where + " · " + progress

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.10)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title := Label.new()
	title.text = "الوادي المفقود"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.93, 0.87, 0.70))
	if font:
		title.add_theme_font_override("font", font)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-400, 120)
	title.size = Vector2(800, 90)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)

	var sub := Label.new()
	sub.text = "THE LOST VALLEY"
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color(0.72, 0.70, 0.62))
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.position = Vector2(-400, 210)
	sub.size = Vector2(800, 40)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-180, -40)
	box.add_theme_constant_override("separation", 18)
	add_child(box)

	var b_new := _styled_button("لعبة جديدة")
	b_new.pressed.connect(func():
		get_node("/root/GameState").new_game()
		get_tree().change_scene_to_file("res://scenes/main.tscn"))
	box.add_child(b_new)

	var has_save := FileAccess.file_exists("user://save.cfg")
	var b_cont := _styled_button("كمّل من آخر حفظ")
	b_cont.disabled = not has_save
	b_cont.pressed.connect(func():
		get_node("/root/GameState").continue_game()
		get_tree().change_scene_to_file("res://scenes/main.tscn"))
	box.add_child(b_cont)

	var save_note := Label.new()
	save_note.text = _save_summary()
	save_note.add_theme_font_size_override("font_size", 18)
	save_note.add_theme_color_override("font_color", Color(0.74, 0.72, 0.64))
	if font:
		save_note.add_theme_font_override("font", font)
	save_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(save_note)

	var b_quit := _styled_button("خروج")
	b_quit.pressed.connect(func(): get_tree().quit())
	box.add_child(b_quit)

	var hint := Label.new()
	hint.text = "WASD أو الأسهم للمشي · Shift للجري · Space للنط · E للتفاعل · Esc للقائمة"
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.70, 0.70, 0.66))
	if font:
		hint.add_theme_font_override("font", font)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.position = Vector2(0, -60)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)

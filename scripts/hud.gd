extends CanvasLayer
var _dbg_once := false
## HUD + touch controls + document panel. Built in code so the scene tree stays small.

var font: FontFile
var objective_label: Label
var side_label: Label
var prompt_label: Label
var panel: PanelContainer
var panel_title: Label
var panel_body: Label
var interact_button: Button
var run_button: Button
var jump_button: Button
var joystick: Control
var toast_label: Label
var save_label: Label
var clock_label: Label
# --- the AI round: one strip along the bottom ---
var strip: Control
var hp_fill: ColorRect
var st_fill: ColorRect
var stars_label: Label
var map_button: Button
var attack_button: Button
var shoot_button: Button
var map_layer: Control
var _strip_idle := 99.0
var _last_v := Vector3(-1, -1, -1)
var money_label: Label
var _save_time := 0.0

var _joy_index := -1
var _look_index := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _last_look := Vector2.ZERO
var _panel_open := false
var _toast_time := 0.0
var shop: Node = null
var shop_layer: Control
var shop_panel: PanelContainer
var shop_title: Label
var shop_money: Label
var shop_rows_box: VBoxContainer
var shop_row_idx: Array = []
var shop_mode_box: HBoxContainer
var shop_buy_tab: Button
var shop_sell_tab: Button

func _ready() -> void:
	add_to_group("hud")
	layer = 100
	_load_font()
	_build()

func _load_font() -> void:
	var path := "res://assets/fonts/Amiri-Regular.ttf"
	if ResourceLoader.exists(path):
		font = load(path)

func _styled(l: Label, size: int, color := Color(0.96, 0.94, 0.88)) -> Label:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	if font:
		l.add_theme_font_override("font", font)
	return l

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# a soft dark band behind the objective text: the white letters were washing out
	# where bright station geometry (a lit ceiling panel) sat right behind them
	# one vertical gradient instead of a flat band: a flat rect left a hard horizontal
	# edge across the sky at its bottom border, which read as a seam in every frame
	var grad := Gradient.new()
	grad.set_color(0, Color(0.03, 0.04, 0.05, 0.62))
	grad.set_color(1, Color(0.03, 0.04, 0.05, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.0, 0.0)
	gt.fill_to = Vector2(0.0, 1.0)
	gt.width = 8
	gt.height = 256
	var band := TextureRect.new()
	band.texture = gt
	band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	band.offset_left = 0.0
	band.offset_right = 0.0
	band.offset_top = 0.0
	band.offset_bottom = 160.0
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(band)

	objective_label = _styled(Label.new(), 26)
	objective_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	objective_label.position = Vector2(28, 22)
	objective_label.size = Vector2(1224, 70)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Arabic reads right to left: a left-aligned line leaves a hole on the right
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	objective_label.text_direction = Control.TEXT_DIRECTION_RTL
	root.add_child(objective_label)
	side_label = _styled(Label.new(), 19, Color(0.86, 0.82, 0.62))
	side_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	side_label.position = Vector2(28, 96)
	side_label.size = Vector2(760, 40)
	side_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(side_label)

	toast_label = _styled(Label.new(), 22, Color(0.95, 0.85, 0.6))
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	# 500 wide, not 400: the longest banner in the game measured 459 px and spilled out of
	# the band even though nothing was clipped
	toast_label.position = Vector2(-250, 96)
	toast_label.size = Vector2(500, 40)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toast_label)

	save_label = _styled(Label.new(), 21, Color(0.88, 0.94, 0.88))
	save_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	save_label.position = Vector2(-300, -44)
	save_label.size = Vector2(260, 30)
	save_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(save_label)

	money_label = _styled(Label.new(), 23, Color(0.92, 0.84, 0.55))
	money_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	money_label.position = Vector2(22, 44)
	money_label.size = Vector2(220, 32)
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	money_label.text = ""
	root.add_child(money_label)

	clock_label = _styled(Label.new(), 25, Color(0.96, 0.92, 0.78))
	clock_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	clock_label.position = Vector2(22, 10)
	clock_label.size = Vector2(160, 34)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(clock_label)

	prompt_label = _styled(Label.new(), 24)
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(-260, -170)
	prompt_label.size = Vector2(520, 40)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt_label)

	joystick = Control.new()
	joystick.set_anchors_preset(Control.PRESET_FULL_RECT)
	joystick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joystick.draw.connect(_draw_joystick)
	root.add_child(joystick)

	interact_button = _touch_button("تفاعل", Vector2(-190, -190), Vector2(150, 150))
	interact_button.visible = false
	root.add_child(interact_button)

	run_button = _touch_button("جري", Vector2(-360, -150), Vector2(120, 120))
	root.add_child(run_button)

	jump_button = _touch_button("نط", Vector2(-150, -370), Vector2(120, 120))
	root.add_child(jump_button)

	attack_button = _touch_button("هجوم", Vector2(-150, -240), Vector2(120, 120))
	root.add_child(attack_button)
	shoot_button = _touch_button("طلقة", Vector2(-330, -290), Vector2(110, 110))
	root.add_child(shoot_button)

	_build_strip(root)
	_build_map(root)
	_build_panel(root)
	_build_shop(root)

func _touch_button(text: String, offset: Vector2, size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.position = offset
	b.size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	if font:
		b.add_theme_font_override("font", font)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.14, 0.55)
	sb.set_corner_radius_all(90)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.95, 0.93, 0.85, 0.5)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	b.button_down.connect(func():
		if b == interact_button:
			TouchState.interact_pressed = true
		elif b == run_button:
			TouchState.run_held = true
		elif b == attack_button:
			TouchState.attack_pressed = true
		elif b == shoot_button:
			TouchState.shoot_pressed = true
		else:
			TouchState.jump_held = true)
	b.button_up.connect(func():
		if b == interact_button:
			TouchState.interact_pressed = false
		elif b == run_button:
			TouchState.run_held = false
		elif b == attack_button:
			TouchState.attack_pressed = false
		elif b == shoot_button:
			TouchState.shoot_pressed = false
		else:
			TouchState.jump_held = false)
	return b

var _pages: Array = []
var _page_i := 0
var _lh := 26.0
var _lines_per_page := 4
var next_button: Button

func _build_strip(root: Control) -> void:
	strip = Control.new()
	strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -78.0
	strip.offset_bottom = 0.0
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.modulate.a = 0.0
	root.add_child(strip)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08, 0.62)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(bg)

	map_button = Button.new()
	map_button.text = "الخريطة"
	map_button.position = Vector2(18, 14)
	map_button.size = Vector2(130, 50)
	map_button.focus_mode = Control.FOCUS_NONE
	map_button.add_theme_font_size_override("font_size", 21)
	if font:
		map_button.add_theme_font_override("font", font)
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.12, 0.14, 0.17, 0.85)
	msb.set_corner_radius_all(8)
	msb.set_border_width_all(1)
	msb.border_color = Color(0.85, 0.78, 0.55, 0.6)
	for st in ["normal", "hover", "pressed", "focus"]:
		map_button.add_theme_stylebox_override(st, msb)
	map_button.pressed.connect(func():
		if map_layer.visible:
			map_layer.visible = false
		else:
			map_layer.visible = true
			_strip_idle = 0.0)
	strip.add_child(map_button)

	# health over stamina, the same order as the strip reads left to right
	var hb := ColorRect.new()
	hb.color = Color(0.18, 0.12, 0.12, 0.9)
	hb.position = Vector2(166, 16)
	hb.size = Vector2(220, 16)
	strip.add_child(hb)
	hp_fill = ColorRect.new()
	hp_fill.color = Color(0.78, 0.24, 0.20)
	hp_fill.position = Vector2(0, 0)
	hp_fill.size = Vector2(220, 16)
	hb.add_child(hp_fill)

	var sb2 := ColorRect.new()
	sb2.color = Color(0.12, 0.16, 0.13, 0.9)
	sb2.position = Vector2(166, 42)
	sb2.size = Vector2(220, 12)
	strip.add_child(sb2)
	st_fill = ColorRect.new()
	st_fill.color = Color(0.42, 0.72, 0.36)
	st_fill.size = Vector2(220, 12)
	sb2.add_child(st_fill)

	stars_label = _styled(Label.new(), 30, Color(0.98, 0.86, 0.35))
	stars_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	stars_label.position = Vector2(-250, 12)
	stars_label.size = Vector2(230, 46)
	stars_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stars_label.text_direction = Control.TEXT_DIRECTION_LTR
	strip.add_child(stars_label)

func _build_map(root: Control) -> void:
	map_layer = Control.new()
	map_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_layer.visible = false
	map_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(map_layer)
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-250, -180)
	box.custom_minimum_size = Vector2(500, 340)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.12, 0.96)
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.75, 0.66, 0.45, 0.85)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 18.0
	box.add_theme_stylebox_override("panel", sb)
	map_layer.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	box.add_child(v)
	var title := _styled(Label.new(), 28, Color(0.93, 0.87, 0.70))
	title.text = "الخريطة"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title.text_direction = Control.TEXT_DIRECTION_RTL
	v.add_child(title)
	var body := _styled(Label.new(), 22, Color(0.90, 0.88, 0.82))
	body.name = "MapBody"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body.text_direction = Control.TEXT_DIRECTION_RTL
	v.add_child(body)
	var close := Button.new()
	close.text = "قفل"
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_font_size_override("font_size", 22)
	if font:
		close.add_theme_font_override("font", font)
	close.pressed.connect(func(): map_layer.visible = false)
	v.add_child(close)

func set_map_text(text: String) -> void:
	if map_layer == null:
		return
	var b := map_layer.find_child("MapBody", true, false)
	if b is Label:
		(b as Label).text = text

## health 0..100, stamina 0..100, stars 0..3. The strip fades itself out when calm.
func set_vitals(hp: float, st: float, stars: int) -> void:
	if strip == null:
		return
	if hp_fill:
		hp_fill.size.x = 220.0 * clampf(hp / 100.0, 0.0, 1.0)
	if st_fill:
		st_fill.size.x = 220.0 * clampf(st / 100.0, 0.0, 1.0)
	var txt := ""
	for i in 3:
		txt += "★" if i < stars else "☆"
	if stars_label:
		stars_label.text = txt
	var v := Vector3(hp, st, float(stars))
	if v != _last_v:
		_last_v = v
		_strip_idle = 0.0

func _build_panel(root: Control) -> void:
	panel = PanelContainer.new()
	# a bottom band, not a centred box: the middle of the frame is where the
	# speaker is, and a centred panel covered exactly that
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 56.0
	panel.offset_right = -56.0
	panel.offset_bottom = -22.0
	panel.offset_top = -232.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.custom_minimum_size = Vector2(0, 0)
	panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.12, 1.0)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.75, 0.66, 0.45, 0.8)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", sb)
	# tapping the band turns the page, like the button does
	panel.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch and ev.pressed:
			_advance_page()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_advance_page())
	root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	# title and close button share one row so the band keeps its height for text
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)

	# one button does both jobs: turn the page, then close on the last one
	next_button = Button.new()
	next_button.text = "أغلق"
	next_button.custom_minimum_size = Vector2(120, 34)
	next_button.add_theme_font_size_override("font_size", 19)
	if font:
		next_button.add_theme_font_override("font", font)
	next_button.pressed.connect(_advance_page)
	# in a right-to-left layout the action sits on the left
	head.add_child(next_button)

	panel_title = _styled(Label.new(), 30, Color(1.0, 0.86, 0.55))
	panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(panel_title)

	# balances the button so the title stays centred on the band
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(120, 34)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)

	# a Label, not a RichTextLabel: the rich one sizes itself to its content and
	# then alignment has nothing to move against, so the Arabic body stayed left
	panel_body = Label.new()
	panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_body.text_direction = Control.TEXT_DIRECTION_RTL
	panel_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_body.custom_minimum_size = Vector2(1100, 0)
	panel_body.add_theme_font_size_override("font_size", 19)
	panel_body.add_theme_color_override("font_color", Color(0.97, 0.96, 0.92))
	panel_body.add_theme_constant_override("line_spacing", 4)
	if font:
		panel_body.add_theme_font_override("font", font)
	panel_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(panel_body)


# ------------------------------------------------------------ public API
func set_objective(text: String) -> void:
	objective_label.text = "المهمة: " + text

func set_side(text: String) -> void:
	side_label.text = "" if text == "" else "مهمة جانبية: " + text

func set_money(amount: int) -> void:
	if money_label:
		money_label.text = "%d $" % amount

func set_clock(text: String) -> void:
	if clock_label and clock_label.text != text:
		clock_label.text = text

func show_message(text: String) -> void:
	toast_label.text = text
	_toast_time = 4.0

func set_prompt(text: String) -> void:
	prompt_label.text = text
	# the shop owns the screen while it is open: the prompt and its button stay hidden
	# even though the player is still standing in the shop's trigger
	interact_button.visible = text != "" and not _panel_open and not is_shop_open()

func show_banner(text: String) -> void:
	toast_label.text = "✔ " + text
	_toast_time = 5.0

func show_save() -> void:
	save_label.text = "✓ تم الحفظ"
	_save_time = 1.6

func show_load() -> void:
	save_label.text = "✓ رجعت لآخر حفظ"
	_save_time = 2.4

func toast(text: String) -> void:
	toast_label.text = text
	_toast_time = 2.6

func _style_shop_button(b: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.18, 0.21, 1.0)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.75, 0.66, 0.45, 0.55)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	var hov := sb.duplicate()
	hov.bg_color = Color(0.24, 0.26, 0.30, 1.0)
	var press := sb.duplicate()
	press.bg_color = Color(0.30, 0.27, 0.18, 1.0)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("focus", hov)
	if font:
		b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))

func _build_shop(root: Control) -> void:
	# a full-screen catcher behind the panel: a tap outside the box closes the shop,
	# which is the only way out on a phone
	shop_layer = Control.new()
	shop_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	shop_layer.visible = false
	shop_layer.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch and ev.pressed:
			hide_shop()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			hide_shop())
	root.add_child(shop_layer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop_layer.add_child(center)

	shop_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.12, 0.97)
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.75, 0.66, 0.45, 0.85)
	sb.content_margin_left = 26.0
	sb.content_margin_right = 26.0
	sb.content_margin_top = 22.0
	sb.content_margin_bottom = 22.0
	shop_panel.add_theme_stylebox_override("panel", sb)
	shop_panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(shop_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	shop_panel.add_child(v)

	shop_title = _styled(Label.new(), 32, Color(0.96, 0.92, 0.78))
	shop_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(shop_title)

	shop_money = _styled(Label.new(), 25, Color(0.92, 0.86, 0.60))
	shop_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(shop_money)

	shop_mode_box = HBoxContainer.new()
	shop_mode_box.add_theme_constant_override("separation", 10)
	v.add_child(shop_mode_box)
	shop_buy_tab = Button.new()
	shop_buy_tab.text = "شراء"
	shop_buy_tab.custom_minimum_size = Vector2(0, 52)
	shop_buy_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_shop_button(shop_buy_tab)
	shop_buy_tab.pressed.connect(func() -> void: _set_shop_mode("buy"))
	shop_mode_box.add_child(shop_buy_tab)
	shop_sell_tab = Button.new()
	shop_sell_tab.text = "بيع"
	shop_sell_tab.custom_minimum_size = Vector2(0, 52)
	shop_sell_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_shop_button(shop_sell_tab)
	shop_sell_tab.pressed.connect(func() -> void: _set_shop_mode("sell"))
	shop_mode_box.add_child(shop_sell_tab)

	var sep := HSeparator.new()
	v.add_child(sep)

	shop_rows_box = VBoxContainer.new()
	shop_rows_box.add_theme_constant_override("separation", 12)
	v.add_child(shop_rows_box)

	var close := Button.new()
	close.text = "إغلاق"
	close.custom_minimum_size = Vector2(0, 56)
	_style_shop_button(close)
	close.pressed.connect(hide_shop)
	v.add_child(close)

func show_shop(shop_node: Node, title: String, _body: String = "") -> void:
	shop = shop_node
	shop_title.text = title
	refresh_shop("")
	shop_layer.visible = true
	run_button.visible = false
	jump_button.visible = false
	interact_button.visible = false
	prompt_label.text = ""
	var p := get_tree().get_first_node_in_group("player")
	if p:
		p.input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func hide_shop() -> void:
	shop_layer.visible = false
	shop = null
	run_button.visible = true
	jump_button.visible = true
	var p := get_tree().get_first_node_in_group("player")
	if p:
		p.input_locked = false

func is_shop_open() -> bool:
	return shop_layer != null and shop_layer.visible

## the price rows are buttons, so a tap on the row is the purchase: a phone has no
## number keys, and the panel has to be usable there without a keyboard
func _set_shop_mode(m: String) -> void:
	if shop == null:
		return
	shop.set_mode(m)
	refresh_shop()

func _activate_row(pos: int) -> void:
	if shop == null or pos < 0 or pos >= shop_row_idx.size():
		return
	shop.activate(int(shop_row_idx[pos]))
	refresh_shop()

## the price rows are buttons, so a tap on the row is the transaction: a phone has no
## number keys, and the panel has to be usable there without a keyboard
func refresh_shop(_body: String = "") -> void:
	if shop == null:
		return
	for c in shop_rows_box.get_children():
		c.queue_free()
	shop_row_idx.clear()
	shop_money.text = "معاك: %d $" % shop.money_of()
	var selling: bool = String(shop.mode) == "sell"
	shop_buy_tab.modulate = Color(1, 1, 1) if not selling else Color(0.62, 0.62, 0.62)
	shop_sell_tab.modulate = Color(1, 1, 1) if selling else Color(0.62, 0.62, 0.62)
	var list: Array = shop.rows()
	if list.is_empty():
		var empty := _styled(Label.new(), 24, Color(0.85, 0.82, 0.74))
		empty.text = "مفيش حاجة تتبيع"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size = Vector2(540, 60)
		shop_rows_box.add_child(empty)
	for r in range(list.size()):
		var row: Dictionary = list[r]
		shop_row_idx.append(int(row.idx))
		var b := Button.new()
		b.text = String(row.label)
		b.custom_minimum_size = Vector2(540, 64)
		b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_style_shop_button(b)
		var pos := r
		b.pressed.connect(func() -> void: _activate_row(pos))
		shop_rows_box.add_child(b)

func show_note(title: String, body: String) -> void:
	var sfx := get_node_or_null("/root/SFX")
	if sfx:
		sfx.duck(2.8)
	# a live toast would sit behind the panel and ghost through the title
	toast_label.text = ""
	_toast_time = 0.0
	panel_title.text = title
	# size the panel to the text, but never taller than the screen: measure the laid-out
	# text and fall back to a scrolling box only when it really does not fit
	panel_body.custom_minimum_size = Vector2(1100, 0)
	_paginate(body)
	_page_i = 0
	_show_page()
	panel.visible = true
	_panel_open = true
	run_button.visible = false
	prompt_label.text = ""
	interact_button.visible = false
	var p := get_tree().get_first_node_in_group("player")
	if p:
		p.input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# pages, not a scrollbox: a thumb scrolling inside a box while the other thumb
# walks the player is a bad deal on a phone. every page shows whole lines only.
const NOTE_MAX_H := 176.0
const NOTE_PAD := 16.0

func _note_metrics() -> void:
	var f: Font = panel_body.get_theme_font("font")
	if f == null:
		f = ThemeDB.fallback_font
	_lh = f.get_height(19) + 4.0
	if _lh < 20.0:
		_lh = 26.0
	_lines_per_page = maxi(2, int((NOTE_MAX_H - NOTE_PAD) / _lh))

func _line_cost(f: Font, line: String) -> int:
	if line.strip_edges() == "":
		return 1
	var w := f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	return maxi(1, int(ceil(w / 1080.0)))

func _paginate(body: String) -> void:
	_note_metrics()
	var f: Font = panel_body.get_theme_font("font")
	if f == null:
		f = ThemeDB.fallback_font
	_pages = []
	var cur: Array = []
	var used := 0
	for line in body.split("\n"):
		var c := _line_cost(f, line)
		if used + c > _lines_per_page and cur.size() > 0:
			_pages.append(cur)
			cur = []
			used = 0
			if line.strip_edges() == "":
				continue
		cur.append(line)
		used += c
	if cur.size() > 0:
		_pages.append(cur)
	if _pages.is_empty():
		_pages = [[""]]

func _page_cost(i: int) -> int:
	var f: Font = panel_body.get_theme_font("font")
	if f == null:
		f = ThemeDB.fallback_font
	var t := 0
	for line in _pages[i]:
		t += _line_cost(f, line)
	return t

func _show_page() -> void:
	var lines: Array = _pages[_page_i]
	# Arabic body text: right aligned, with any literal bracket escaped for bbcode
	panel_body.text = "\n".join(lines)
	var h := float(_page_cost(_page_i)) * _lh + NOTE_PAD
	if _pages.size() > 1:
		# a page turn should not resize the band under the reader's thumb
		h = float(_lines_per_page) * _lh + NOTE_PAD
	h = maxf(h, 44.0)
	panel_body.custom_minimum_size = Vector2(1100, h)
	panel.offset_top = -(h + 74.0)
	if _pages.size() > 1 and _page_i < _pages.size() - 1:
		next_button.text = "التالي ▸ %d/%d" % [_page_i + 1, _pages.size()]
	else:
		next_button.text = "أغلق"

func _advance_page() -> void:
	if _page_i < _pages.size() - 1:
		_page_i += 1
		_show_page()
	else:
		hide_note()

func hide_note() -> void:
	panel.visible = false
	_panel_open = false
	shop = null
	run_button.visible = true
	var p := get_tree().get_first_node_in_group("player")
	if p:
		p.input_locked = false

func is_panel_open() -> bool:
	return _panel_open or is_shop_open()

# ------------------------------------------------------------ touch input
func _input(event: InputEvent) -> void:
	# while the shop list is open the number keys buy; Esc closes it
	if shop != null and event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k >= KEY_1 and k <= KEY_9:
			_activate_row(k - KEY_1)
			get_viewport().set_input_as_handled()
			return
		if k == KEY_ESCAPE:
			hide_shop()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < get_viewport().get_visible_rect().size.x * 0.45 and _joy_index == -1 and not _panel_open:
				_joy_index = event.index
				_joy_origin = event.position
				_joy_vec = Vector2.ZERO
			elif _look_index == -1 and not _panel_open:
				_look_index = event.index
				_last_look = event.position
		else:
			if event.index == _joy_index:
				_joy_index = -1
				_joy_vec = Vector2.ZERO
			if event.index == _look_index:
				_look_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_index:
			var d: Vector2 = (event.position - _joy_origin) / 90.0
			_joy_vec = d.limit_length(1.0)
		elif event.index == _look_index:
			var delta: Vector2 = event.position - _last_look
			_last_look = event.position
			var p := get_tree().get_first_node_in_group("player")
			if p:
				p.look_input += delta

func _process(delta: float) -> void:
	if not _dbg_once:
		_dbg_once = true
		print("NODE1 hud")
	TouchState.touch_active = _joy_index != -1
	var p := get_tree().get_first_node_in_group("player")
	if p:
		if _joy_index != -1:
			p.move_input = Vector2(_joy_vec.x, -_joy_vec.y)
		elif not _panel_open:
			pass
		if p.target and not _panel_open:
			var text: String = p.target.prompt() if p.target.has_method("prompt") else ""
			set_prompt("[ E ] " + text)
		elif not _panel_open:
			set_prompt("")
	if _save_time > 0.0:
		_save_time -= delta
		if _save_time <= 0.0:
			save_label.text = ""
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			toast_label.text = ""
	joystick.queue_redraw()
	_strip_idle += delta
	if strip != null:
		var want := 0.0
		if _last_v.z > 0.0 or _last_v.x < 99.5 or _last_v.y < 99.0 or _strip_idle < 5.0 or map_layer.visible:
			want = 1.0
		strip.modulate.a = lerpf(strip.modulate.a, want, clampf(delta * 4.0, 0.0, 1.0))

func _draw_joystick() -> void:
	if _joy_index == -1:
		return
	var c := _joy_origin
	joystick.draw_circle(c, 92.0, Color(1, 1, 1, 0.10))
	joystick.draw_arc(c, 92.0, 0, TAU, 40, Color(1, 1, 1, 0.35), 3.0)
	joystick.draw_circle(c + _joy_vec * 70.0, 38.0, Color(1, 1, 1, 0.30))

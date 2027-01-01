extends Area3D
## Broadcasting from the old eastern gate: the beat that closes stage 19.

const TITLE := "الراديو — البوابة الشرقية"
const BODY := """آدم بيرفع الراديو ويدوس على الزرار.

«الوحدة الشرقية، هنا آدم من الوادي. أنا عند البوابة الشرقية، ورا المحطة.»

تشويش. بعدين صوت بيدخل في النص:

«سمعناك. إحنا قريبين.»

«استنى مكانك. متتحركش.»

الراديو بيسيب صوت واطي، وآدم بيقعد على حجر البوابة."""

var sent := false

func _ready() -> void:
	collision_layer = 1
	collision_mask = 3
	_refresh()

func _process(_delta: float) -> void:
	_refresh()

func _refresh() -> void:
	var g := get_tree().get_first_node_in_group("game")
	var st := 0
	if g != null and g.get("stage") != null:
		st = int(g.get("stage"))
	var want := st == 19 and not sent
	if want and not is_in_group("interactable"):
		add_to_group("interactable")
	elif not want and is_in_group("interactable"):
		remove_from_group("interactable")

func prompt() -> String:
	return "ابعت الإشارة"

func interact(_player: Node) -> void:
	if sent:
		return
	sent = true
	remove_from_group("interactable")
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_broadcast_east"):
		game.on_broadcast_east()

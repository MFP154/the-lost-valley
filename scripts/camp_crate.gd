extends Area3D
## The camp crate: the lid comes up and there is one thing inside it.

var opened := false

const TITLE := "صندوق المخيم"
const BODY := """الصندوق مقفول بحزام جلد، والحزام مش مربوط — متلوي بس.

آدم رفع الغطا. جوه: خرطوشة فاضية، وعليها ورق مطوي فيه جدول مواعيد قطر.

المواعيد مكتوبة بإيد واحدة، ونفس الإيد كتبت على الدفتر. يعني اللي ساب المخيم كان لسه بيكتب قبل ما يمشي بساعات."""

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "الصندوق مفتوح" if opened else "افتح الصندوق"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if opened:
		if hud:
			hud.toast("الصندوق فاضي. الخرطوشة والورق معاك.")
		return
	opened = true
	var lid := get_node_or_null("Lid")
	if lid:
		var tw := create_tween()
		tw.tween_property(lid, "rotation_degrees:x", -104.0, 0.45)
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_camp_crate"):
		game.on_camp_crate()

extends Area3D
## The station gate: chained shut. The first thing that says the hill is closed.

const TITLE := "بوابة المحطة"
const BODY := """البوابة متسلسلة من جوه. والسلسلة لامعة، مش صدا زي الحديد اللي حوالين المكان.

النور اللي فوق لسه شغال. وفيه دندنة خفيفة جاية من جوه، زي مولد بعيد شغال لوحده.

على السلسلة لوحة صغيرة: «المحطة مقفولة بأمر الإدارة. ممنوع الدخول.»

الطريق القديم في الغابة هو السكة التانية اللي تطلع لفوق."""

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "جرّب البوابة"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_station_gate"):
		game.on_station_gate()

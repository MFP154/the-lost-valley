extends Area3D
## The frequency wall behind the desks: what Elias came up here to see.

const TITLE := "الحيطة ورا المكاتب"
const BODY := """أرقام مكتوبة بالقلم وبالطباشير، بعضها فوق بعض، ومكتوب بينها كلام:

٤٫٧٤٠ — كل ليلة ٢٣:٣٠
«الوحدة الشرقية بترد؟»
«مفيش رد من ١١ يوم.»
«التردد اتغير، الجديد تحت.»

وتحت، بخط كبير آخر سطر:
٥٫١٢٥ — مين سامع؟

الحيطة مليانة أرقام مشطوبة. آخر رقم، اللي مكتوب بالقلم الجاف ولسه طري، هو الوحيد اللي مش عليه شخط."""

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "اقرا الحيطة"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_station_board"):
		game.on_station_board()

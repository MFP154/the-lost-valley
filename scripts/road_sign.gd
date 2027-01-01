extends Area3D
## Second findable in the forest: a leaning wooden sign on the old road.

const TITLE := "علامة خشب — الطريق القديم"
const BODY := """الطريق ده كان بيطلع من الغابة ناحية التل، أيام ما المحطة كانت شغالة. دلوقتي الشجر قافله من ناحيتين.

الكلام القديم اتأكل من المطر، بس اللي محفور تحت لسه باين:

«اللي بيرجع من فوق بيبقى ساكت. لو سمعت حد بينده باسمك، متبصش ورا.»

وجنب الكلام سهم لفوق، ومكتوب تحته رقم: ٦.

الرقم ده نفس خط الدفتر اللي في المخيم."""

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "اقرا العلامة"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_road_sign"):
		game.on_road_sign()

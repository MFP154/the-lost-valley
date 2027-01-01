extends Area3D
## The sign where the eastern road leaves the station yard.

const TITLE := "لافتة الطريق الشرقي"
const BODY := """لوح خشب قديم، والحروف محفورة بالإيد:

«الطريق الشرقي — المحطة الشرقية»

وتحتيه، بخط أصغر وأحدث:

«آخر واحد عدّى من هنا كان قبل سنتين. رجع بعد يومين.»"""

func _ready() -> void:
	add_to_group("interactable")

func prompt() -> String:
	return "اقرا اللافتة"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)

extends Area3D
## Second document: the missing notebook in the forest camp.

const TITLE := "دفتر ناقص — مخيم الغابة"
const BODY := """وصلت المخيم. الناس اللي كانوا هنا سابوه بسرعة، حتى القهوة لسه في الكوباية.

الدفتر ده بتاع واحد من المحطة. الصفحات اللي فيها أرقام اتقطعت، والباقي بيقول حاجة واحدة: المحطة ما قفلتش بسبب عطل. القفل جه من جوه.

في خريطة مطبوعة تحت الكرسي، وعليها علامة على الطريق القديم اللي بيطلع من الغابة ناحية التل. لو مشيت عليه هتوصل للبوابة الخلفية.

خد الدفتر معاك. إلياس لازم يشوفه.

— صفحة أخيرة بخط صغير"""

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "اقرا الدفتر"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_camp_note"):
		game.on_camp_note()

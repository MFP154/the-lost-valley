extends Area3D
## The paper on the bench inside the beacon shed: what the night sound is.

const TITLE := "ورقة على الترابيزة — الشيد"
const BODY := """مكتوبة بسرعة، وحبر قلم جاف:

«الجهاز ده مش مولد. ده مرسل. شغال على بطارية، وبيرسل على تردد واحد كل ليلة من الساعة ١١ ونص لحد الفجر.

اللي بيسمعه في الوادي بيحسبه صوت الوادي. هو مش صوت الوادي.

مفيش حد بيرد على الإرسال. إحنا بس بنسيب الجهاز شغال عشان لو حد رد.»

وتحت، بخط تاني أصغر: «أنا قفلت الشيد ومشيت. لو الجهاز فصل، اللي جاي مش هيلاقي حاجة.»"""

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "اقرا الورقة"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_shed_note"):
		game.on_shed_note()

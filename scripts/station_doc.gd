extends Area3D
## The document on the station desk: it opens the second mission.

const TITLE := "تقرير داخلي — محطة الوادي"
const BODY := """التاريخ ممسوح من الورقة، بس الختم لسه باين.

«انقطاع الاتصال بالوحدة الشرقية. الفريق اللي طلع يسترجع الأجهزة مرجعش. الباب الخلفي اتقفل من جوه ومحدش فتحه تاني.

الملفات الورقية اتأمر بإتلافها. الأجهزة سايبة تشتغل لحد ما القرار يجي من فوق.»

وتحت، بخط إيد مختلف: «اللي بيسمع الصوت بالليل مش المولد. المولد جنب الباب، والصوت جاي من ناحية التل التاني.»"""

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 2

func prompt() -> String:
	return "اقرا التقرير"

func interact(_player: Node) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_note(TITLE, BODY)
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("on_station_doc"):
		game.on_station_doc()

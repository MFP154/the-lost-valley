extends Area3D
## The first readable document of the story, on the table in the old house.

const TITLE := "ورقة قديمة — البيت المهجور"
const BODY := """لو لقيت الورقة دي، يبقى أنت وصلت أبعد من أي حد من سنين.

الوادي ده كان فيه بيوت وشغل وزرع، وفوق التل كانت محطة أبحاث. في ليلة واحدة المحطة قفلت، والناس سابت بيوتها زي ما هي وسابت المواعيد في الحيط.

أنا رجعت آخد حاجتي وبس. اللي في التل لسه شغال، والأضواء اللي بتتحرك بالليل مش نجوم.

ماتفضلش هنا كتير.

— من سكان الوادي القدام"""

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
	if game and game.has_method("on_document_read"):
		game.on_document_read()

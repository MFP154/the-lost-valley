extends Area3D
## The radio on the station desk once the first reply comes back.

const TITLE := "الراديو — مكتب المحطة"
const BODY := """الراديو بيعمل تشويش، وبعدين صوت بعيد بيبان من جواه:

«…الوحدة الشرقية بترد. مين معايا؟»

سكوت. بعدين الصوت بيرجع أهدى، كأنه بيكلّم نفسه:

«إحنا سامعين البرج من أسبوعين. لو فيه حد هناك، قولوا لنا إنتو مين.»

وبعدين بيقطع."""

const TITLE2 := "الراديو — الرد الكامل"
const BODY2 := """الصوت جاي نضيف المرة دي، مفيش تقطيع:

«البرج شغال. إحنا بنسمعكم من ساعتين.»

«الوحدة الشرقية على بعد يومين. لو الوادي محتاج حد، إحنا جايين.»

«بس لازم حد من أهل الوادي يقول إنه عايزنا.»

وبعد كده الصوت بيقطع."""

const TITLE3 := "الراديو — المستوطنة الجنوبية"
const BODY3 := """الصوت جاي من ناحية تانية خالص، من الجنوب مش من الشرق:

«الجهاز اللي في الكوخ قفل؟ حسّينا بيه من هنا. التردد بقى نضيف من نص ساعة.»

«إحنا تلاتين واحد على بعد يوم منكم، ومعانا ماية وشبكة. الوادي ده كان بيبعت لنا سنين، وإحنا فاكرينه مهجور وميت.»

«لو تحبوا نطلع لكم بكرة. بس عايزين نعرف حاجة واحدة: مين اللي بيفتح الباب؟»"""

var heard_stage := -1

func _ready() -> void:
	collision_layer = 1
	collision_mask = 2
	_refresh()

func _process(_delta: float) -> void:
	_refresh()

func _refresh() -> void:
	var g := get_tree().get_first_node_in_group("game")
	var st := 0
	if g != null and g.get("stage") != null:
		st = int(g.get("stage"))
	var want := (st == 13 or st == 16 or st == 45) and heard_stage != st
	if want and not is_in_group("interactable"):
		add_to_group("interactable")
	elif not want and is_in_group("interactable"):
		remove_from_group("interactable")

func prompt() -> String:
	var g := get_tree().get_first_node_in_group("game")
	var st := 0
	if g != null and g.get("stage") != null:
		st = int(g.get("stage"))
	if st == 45:
		return "اسمعه"
	return "شغّل الراديو" if st == 13 else "رد على الراديو"

func interact(_player: Node) -> void:
	var game := get_tree().get_first_node_in_group("game")
	var st := 0
	if game != null and game.get("stage") != null:
		st = int(game.get("stage"))
	if heard_stage == st:
		return
	heard_stage = st
	remove_from_group("interactable")
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		if st == 45:
			hud.show_note(TITLE3, BODY3)
		elif st == 16:
			hud.show_note(TITLE2, BODY2)
		else:
			hud.show_note(TITLE, BODY)
	if game and game.has_method("on_radio_reply"):
		game.on_radio_reply()

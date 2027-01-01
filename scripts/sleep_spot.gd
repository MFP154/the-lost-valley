extends Area3D
## A bed the player can sleep in: press E and the clock jumps to the next morning.

var label_text := "نم في الخيمة لحد الصبح"
var target_hour := 7.0

func prompt() -> String:
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn and dn.is_night():
		return label_text
	return "استريح شوية"

func interact(_player: Node) -> void:
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn == null:
		return
	dn.sleep_until(target_hour)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("show_message"):
		hud.show_message("نمت لحد الصبح — الساعة " + dn.clock_text())
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("_save_state"):
		game._save_state()

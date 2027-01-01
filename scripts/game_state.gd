extends Node
## Tiny global for the flow between menu and game.

var start_mode := "continue"   # "new" | "continue"

func new_game() -> void:
	start_mode = "new"
	if FileAccess.file_exists("user://save.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.cfg"))

func continue_game() -> void:
	start_mode = "continue"

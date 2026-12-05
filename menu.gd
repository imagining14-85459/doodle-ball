extends Control


func _ready() -> void:
	update_court_button()


func _on_court_button_pressed() -> void:
	Sfx.play("click")
	Global.court_mode = Global.next_court(Global.court_mode)
	update_court_button()


func update_court_button() -> void:
	$Buttons/CourtButton.text = "COURT: " + Global.COURT_NAMES[Global.court_mode]


func _on_pvp_button_pressed() -> void:
	Sfx.play("click")
	Global.vs_cpu = false
	Transition.start_match(get_viewport().get_mouse_position())


func _on_cpu_button_pressed() -> void:
	Sfx.play("click")
	Global.vs_cpu = true
	Transition.start_match(get_viewport().get_mouse_position())


func _on_skins_button_pressed() -> void:
	Sfx.play("click")
	get_tree().change_scene_to_file("res://scenes/skins.tscn")


func _on_how_to_play_button_pressed() -> void:
	Sfx.play("click")
	get_tree().change_scene_to_file("res://scenes/how_to_play.tscn")

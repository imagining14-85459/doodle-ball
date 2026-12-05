extends Control


func _on_back_button_pressed() -> void:
	Sfx.play("click")
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

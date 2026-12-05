extends Control
@onready var p1_preview: TextureRect = $Player1/Preview
@onready var p1_name: Label = $Player1/SkinName
@onready var p2_preview: TextureRect = $Player2/Preview
@onready var p2_name: Label = $Player2/SkinName
var cropped_textures := {}


func cropped(texture_path: String) -> Texture2D:
	if cropped_textures.has(texture_path):
		return cropped_textures[texture_path]
	var full_texture: Texture2D = load(texture_path)
	var atlas_texture := AtlasTexture.new()
	atlas_texture.atlas = full_texture
	atlas_texture.region = Rect2(full_texture.get_image().get_used_rect())
	cropped_textures[texture_path] = atlas_texture
	return atlas_texture

func _ready() -> void:
	update_previews()


func update_previews() -> void:
	p1_preview.texture = cropped(Global.skin_path(Global.p1_skin, "reach"))
	p1_name.text = Global.p1_skin.capitalize()
	var first_ability_key: String = Global.ability_of(Global.p1_skin)
	$Player1/AbilityName.text = Global.ability_name(first_ability_key)
	$Player1/AbilityName.add_theme_color_override("font_color", Global.ability_color(first_ability_key).darkened(0.25))
	$Player1/AbilityTip.text = Global.ABILITIES[first_ability_key]["tip"]
	p2_preview.texture = cropped(Global.skin_path(Global.p2_skin, "reach"))
	p2_name.text = Global.p2_skin.capitalize()
	var second_ability_key: String = Global.ability_of(Global.p2_skin)
	$Player2/AbilityName.text = Global.ability_name(second_ability_key)
	$Player2/AbilityName.add_theme_color_override("font_color", Global.ability_color(second_ability_key).darkened(0.25))
	$Player2/AbilityTip.text = Global.ABILITIES[second_ability_key]["tip"]


func _on_p1_left_button_pressed() -> void:
	Sfx.play("click")
	Global.p1_skin = Global.next_skin(Global.p1_skin, -1)
	update_previews()


func _on_p1_right_button_pressed() -> void:
	Sfx.play("click")
	Global.p1_skin = Global.next_skin(Global.p1_skin, 1)
	update_previews()


func _on_p2_left_button_pressed() -> void:
	Sfx.play("click")
	Global.p2_skin = Global.next_skin(Global.p2_skin, -1)
	update_previews()


func _on_p2_right_button_pressed() -> void:
	Sfx.play("click")
	Global.p2_skin = Global.next_skin(Global.p2_skin, 1)
	update_previews()


func _on_back_button_pressed() -> void:
	Sfx.play("click")
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

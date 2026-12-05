extends CanvasLayer

const SCREEN := Vector2(1280.0, 720.0)
const MAX_RADIUS := 1560.0

const IRIS_SHADER := """
shader_type canvas_item;
uniform vec2 center = vec2(640.0, 360.0);
uniform float radius = 0.0;
uniform vec2 screen_size = vec2(1280.0, 720.0);
uniform float ring = 9.0;
void fragment() {
	vec2 d = UV * screen_size - center;
	float a = atan(d.y, d.x);
	float tick = floor(TIME * 8.0);
	float wobble = sin(a * 6.0 + tick * 1.7) * 7.0 + sin(a * 11.0 - tick * 2.3) * 3.5;
	float r = length(d) - (radius + wobble);
	if (radius < 1.0 || r > 0.0) {
		COLOR = vec4(0.0);
	} else if (r > -ring) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		COLOR = vec4(1.0);
	}
}
"""

var is_busy := false
var overlay: Control
var iris_material: ShaderMaterial
var content: Control
var cropped_textures := {}


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func start_match(button_position: Vector2) -> void:
	if is_busy:
		return
	is_busy = true
	build_overlay(button_position)

	var open_tween := create_tween()
	open_tween.tween_method(set_radius, 0.0, MAX_RADIUS, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await open_tween.finished

	await play_versus()

	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	iris_material.set_shader_parameter("center", SCREEN / 2.0)
	var close_tween := create_tween().set_parallel(true)
	close_tween.tween_property(content, "modulate:a", 0.0, 0.25)
	close_tween.tween_method(set_radius, MAX_RADIUS, 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await close_tween.finished
	overlay.queue_free()
	is_busy = false


func set_radius(value: float) -> void:
	iris_material.set_shader_parameter("radius", value)


func build_overlay(button_position: Vector2) -> void:
	overlay = Control.new()
	overlay.size = SCREEN
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var iris_shader := Shader.new()
	iris_shader.code = IRIS_SHADER
	iris_material = ShaderMaterial.new()
	iris_material.shader = iris_shader
	iris_material.set_shader_parameter("center", button_position)
	iris_material.set_shader_parameter("radius", 0.0)
	var iris_rect := ColorRect.new()
	iris_rect.size = SCREEN
	iris_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	iris_rect.material = iris_material
	overlay.add_child(iris_rect)

	content = Control.new()
	content.size = SCREEN
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.modulate.a = 0.0
	overlay.add_child(content)


func play_versus() -> void:
	var first_player_box := make_player_box(Global.p1_skin, "PLAYER 1", false)
	var second_player_box := make_player_box(Global.p2_skin, "CPU" if Global.vs_cpu else "PLAYER 2", true)
	var versus_label := Label.new()
	versus_label.text = "VS"
	versus_label.size = Vector2(300.0, 180.0)
	versus_label.position = Vector2(490.0, 250.0)
	versus_label.pivot_offset = versus_label.size / 2.0
	versus_label.scale = Vector2.ZERO
	versus_label.add_theme_font_size_override("font_size", 150)
	versus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var first_box_end := Vector2(130.0, 90.0)
	var second_box_end := Vector2(790.0, 90.0)
	first_player_box.position = first_box_end + Vector2(-800.0, 0.0)
	second_player_box.position = second_box_end + Vector2(800.0, 0.0)
	content.add_child(first_player_box)
	content.add_child(second_player_box)
	content.add_child(versus_label)
	content.modulate.a = 1.0

	var slide_tween := create_tween().set_parallel(true)
	slide_tween.tween_property(first_player_box, "position", first_box_end, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	slide_tween.tween_property(second_player_box, "position", second_box_end, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	slide_tween.tween_property(versus_label, "scale", Vector2.ONE, 0.45).set_delay(0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(0.4).timeout.connect(func(): Sfx.play("ding", 0.8))
	await slide_tween.finished
	await get_tree().create_timer(1.3).timeout


func make_player_box(skin: String, title_text: String, flip_horizontally: bool) -> Control:
	var player_box := Control.new()
	player_box.size = Vector2(360.0, 540.0)
	player_box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var skin_picture := TextureRect.new()
	skin_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skin_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skin_picture.texture = cropped(Global.skin_path(skin, "idle"))
	skin_picture.position = Vector2.ZERO
	skin_picture.size = Vector2(360.0, 450.0)
	skin_picture.flip_h = flip_horizontally
	var warp_material := ShaderMaterial.new()
	warp_material.shader = load("res://shaders/doodle_warp.gdshader")
	skin_picture.material = warp_material
	player_box.add_child(skin_picture)

	var name_label := Label.new()
	name_label.text = title_text
	name_label.position = Vector2(0.0, 460.0)
	name_label.size = Vector2(360.0, 70.0)
	name_label.add_theme_font_size_override("font_size", 48)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_box.add_child(name_label)
	return player_box


func cropped(texture_path: String) -> Texture2D:
	if cropped_textures.has(texture_path):
		return cropped_textures[texture_path]
	var full_texture: Texture2D = load(texture_path)
	var atlas_texture := AtlasTexture.new()
	atlas_texture.atlas = full_texture
	atlas_texture.region = Rect2(full_texture.get_image().get_used_rect())
	cropped_textures[texture_path] = atlas_texture
	return atlas_texture

extends Node

const FPS := 8.0
const FRAMES := 3
const MARGIN := 24.0

var styles := {"normal": [], "hover": [], "pressed": []}
var tracked: Array[Control] = []
var last_jitter := {}
var tick_timer := 0.0
var tick_step := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for state in styles:
		for frame_index in FRAMES:
			styles[state].append(make_style(load("res://art/ui/button_%s_%d.png" % [state, frame_index])))
	get_tree().node_added.connect(_on_node_added)


func make_style(button_texture: Texture2D) -> StyleBoxTexture:
	var style_box := StyleBoxTexture.new()
	style_box.texture = button_texture
	style_box.texture_margin_left = MARGIN
	style_box.texture_margin_top = MARGIN
	style_box.texture_margin_right = MARGIN
	style_box.texture_margin_bottom = MARGIN
	style_box.content_margin_left = 14.0
	style_box.content_margin_right = 14.0
	style_box.content_margin_top = 6.0
	style_box.content_margin_bottom = 6.0
	return style_box


func _on_node_added(node: Node) -> void:
	if node is Button or node is Label or node.get_class() == "Panel":
		tracked.append(node)
		node.tree_exited.connect(_forget.bind(node))
		apply(node)


func _forget(node: Node) -> void:
	tracked.erase(node)
	last_jitter.erase(node.get_instance_id())


func _process(delta: float) -> void:
	tick_timer += delta
	if tick_timer < 1.0 / FPS:
		return
	tick_timer = 0.0
	tick_step += 1
	for tracked_control in tracked:
		apply(tracked_control)


func apply(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree() or not control.is_visible_in_tree():
		return
	var control_id := control.get_instance_id()
	var frame_phase := (tick_step + control_id) % FRAMES

	if control is Button:
		control.add_theme_stylebox_override("normal", styles["normal"][frame_phase])
		control.add_theme_stylebox_override("hover", styles["hover"][frame_phase])
		control.add_theme_stylebox_override("pressed", styles["pressed"][frame_phase])
	elif control is Panel:
		control.add_theme_stylebox_override("panel", styles["normal"][frame_phase])
		return

	var control_width: float = control.get_minimum_size().x if control is Label else control.size.x
	var wobble_amount := clampf(2.2 / maxf(control_width * 0.5, 40.0), 0.004, 0.02)
	if control is Button:
		wobble_amount = minf(wobble_amount, 0.012)
	var wobble_jitter := randf_range(-1.0, 1.0) * wobble_amount
	control.pivot_offset = control.size / 2.0
	control.rotation += wobble_jitter - float(last_jitter.get(control_id, 0.0))
	last_jitter[control_id] = wobble_jitter

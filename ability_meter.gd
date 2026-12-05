extends Control

@onready var charge_label: Label = $Label
@onready var charge_bar: ProgressBar = $Bar

var fill_style_box: StyleBoxFlat
var pop_tween: Tween
var is_pulsing := false


func _ready() -> void:
	fill_style_box = (charge_bar.get_theme_stylebox("fill") as StyleBoxFlat).duplicate()
	charge_bar.add_theme_stylebox_override("fill", fill_style_box)
	pivot_offset = size / 2.0


func show_state(fill_fraction: float, label_text: String, opacity: float, fill_color: Color, should_pulse: bool) -> void:
	charge_bar.value = fill_fraction
	charge_label.text = label_text
	fill_style_box.bg_color = fill_color
	modulate = Color(1, 1, 1, opacity)
	is_pulsing = should_pulse
	if not should_pulse and (pop_tween == null or not pop_tween.is_running()):
		scale = Vector2.ONE


func _process(_delta: float) -> void:
	if is_pulsing and (pop_tween == null or not pop_tween.is_running()):
		scale = Vector2.ONE * (1.0 + 0.035 * sin(Time.get_ticks_msec() / 1000.0 * 9.0))


func pop() -> void:
	if pop_tween:
		pop_tween.kill()
	scale = Vector2(1.08, 1.25)
	pop_tween = create_tween()
	pop_tween.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func align_right() -> void:
	charge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	charge_bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN

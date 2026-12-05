extends Node2D

const UNIT := 40.0
const FADE_DELAY := 2.5
const FADE_TIME := 1.5
const PEN_P1 := Color(0.12, 0.25, 0.85)
const PEN_P2 := Color(0.85, 0.15, 0.15)

var game
var ball
var active_line: Line2D = null
var active_label: Label = null


func _ready() -> void:
	ball = game.ball


func trace_shot(player: Player, start: Vector2, velocity: Vector2, gravity: float) -> void:
	finish_trace()
	if absf(velocity.x) < 1.0:
		return
	var pen_color := PEN_P1 if player.player_number == 1 else PEN_P2

	var line := Line2D.new()
	line.width = 5.0
	line.default_color = pen_color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(line)
	active_line = line

	var quadratic_coefficient := -0.5 * gravity * UNIT / (velocity.x * velocity.x)
	var linear_coefficient := -velocity.y / velocity.x
	var equation_text := "y = %.2fx^2 %s %.2fx" % [quadratic_coefficient, "+" if linear_coefficient >= 0.0 else "-", absf(linear_coefficient)]

	var seconds_to_apex := maxf(-velocity.y / gravity, 0.0)
	var apex := start + Vector2(velocity.x * seconds_to_apex, velocity.y * seconds_to_apex + 0.5 * gravity * seconds_to_apex * seconds_to_apex)

	var label := Label.new()
	label.text = equation_text
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", pen_color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(320.0, 40.0)
	label.position = Vector2(clampf(apex.x - 160.0, 0.0, 960.0), clampf(apex.y - 70.0, 70.0, 560.0))
	add_child(label)
	active_label = label


func _physics_process(_delta: float) -> void:
	if active_line == null:
		return
	if ball.in_flight or ball.launch_velocity != null:
		var ball_position: Vector2 = ball.global_position
		var point_count := active_line.get_point_count()
		if point_count == 0 or active_line.get_point_position(point_count - 1).distance_to(ball_position) > 5.0:
			active_line.add_point(ball_position)
	else:
		finish_trace()


func finish_trace() -> void:
	if active_line == null:
		return
	var line := active_line
	var label := active_label
	active_line = null
	active_label = null
	var fade_tween := create_tween()
	fade_tween.tween_interval(FADE_DELAY)
	fade_tween.tween_property(line, "modulate:a", 0.0, FADE_TIME)
	fade_tween.parallel().tween_property(label, "modulate:a", 0.0, FADE_TIME)
	fade_tween.tween_callback(line.queue_free)
	fade_tween.tween_callback(label.queue_free)

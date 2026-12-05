extends Node2D

var mode := "graph"
var label_font: Font = load("res://art/fonts/PatrickHand-Regular.ttf")

const ORIGIN := Vector2(640.0, 605.0)
const SQUARE := 40.0


func _ready() -> void:
	var blend_material := CanvasItemMaterial.new()
	blend_material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	material = blend_material


func _draw() -> void:
	if mode == "graph":
		draw_graph()
	else:
		draw_notebook()


func draw_graph() -> void:
	var minor := Color(0.80, 0.88, 0.98)
	var major := Color(0.58, 0.72, 0.94)
	var axis := Color(0.35, 0.48, 0.85)

	for line_index in range(-17, 17):
		var line_x := ORIGIN.x + line_index * SQUARE
		var line_color := minor
		var line_width := 1.5
		if line_index == 0:
			line_color = axis
			line_width = 3.0
		elif line_index % 5 == 0:
			line_color = major
			line_width = 2.0
		draw_line(Vector2(line_x, 0.0), Vector2(line_x, 720.0), line_color, line_width)

	for line_index in range(-4, 16):
		var line_y := ORIGIN.y - line_index * SQUARE
		var line_color := minor
		var line_width := 1.5
		if line_index == 0:
			line_color = axis
			line_width = 3.0
		elif line_index % 5 == 0:
			line_color = major
			line_width = 2.0
		draw_line(Vector2(0.0, line_y), Vector2(1280.0, line_y), line_color, line_width)

	var notes := [
		["y = 2x + 1", Vector2(150, 120), -0.06],
		["a^2 + b^2 = c^2", Vector2(470, 70), 0.03],
		["f(x) = x^2", Vector2(900, 130), -0.04],
		["dy/dx = 2x", Vector2(330, 200), 0.05],
		["E = mc^2", Vector2(1000, 60), 0.06],
		["pi r^2", Vector2(740, 210), -0.05],
	]
	for note in notes:
		draw_set_transform(note[1], note[2], Vector2.ONE)
		draw_string(label_font, Vector2.ZERO, note[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.50, 0.58, 0.88))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func draw_notebook() -> void:
	var rule := Color(0.62, 0.76, 0.95)
	var rule_y := 100.0
	while rule_y < 720.0:
		draw_line(Vector2(0.0, rule_y), Vector2(1280.0, rule_y), rule, 2.0)
		rule_y += 36.0

	var margin := Color(0.96, 0.58, 0.58)
	draw_line(Vector2(96.0, 0.0), Vector2(96.0, 720.0), margin, 2.5)
	draw_line(Vector2(102.0, 0.0), Vector2(102.0, 720.0), margin, 2.5)
	for hole_y in [110.0, 360.0, 610.0]:
		draw_circle(Vector2(22.0, hole_y), 11.0, Color(0.40, 0.42, 0.50))

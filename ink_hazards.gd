extends Node2D

const FLOOR_Y := 605.0
const FIRST_DROP := 4.0
const GAP_MIN := 5.0
const GAP_MAX := 9.0
const WARN_TIME := 1.0
const FALL_TIME := 0.4
const PUDDLE_TIME := 9.0
const FADE_TIME := 1.5
const PUDDLE_RADIUS := 70.0
const MAX_PUDDLES := 3
const SPLAT_STUN := 0.6
const SLIP_FALL_CHANCE := 0.75
const SLIP_FALL_STUN := 0.9
const INK := Color(0.06, 0.08, 0.22)

var game
var drops: Array = []
var puddles: Array = []
var next_drop_timer := FIRST_DROP


func start() -> void:
	game.first_player.landed.connect(_on_landed)
	game.second_player.landed.connect(_on_landed)


func _physics_process(delta: float) -> void:
	queue_redraw()
	for each_player in [game.first_player, game.second_player]:
		each_player.slippery = (not game.waiting) and is_in_ink(each_player)
	if game.waiting or game.abilities.is_time_stopped():
		return

	next_drop_timer -= delta
	if next_drop_timer <= 0.0:
		next_drop_timer = randf_range(GAP_MIN, GAP_MAX)
		spawn_drop()

	for drop in drops.duplicate():
		drop["t"] += delta
		if drop["state"] == "warn" and drop["t"] >= WARN_TIME:
			drop["state"] = "fall"
			drop["t"] = 0.0
		elif drop["state"] == "fall" and drop["t"] >= FALL_TIME:
			drops.erase(drop)
			splat(drop["x"])

	for puddle in puddles.duplicate():
		puddle["age"] += delta
		if puddle["age"] >= PUDDLE_TIME + FADE_TIME:
			puddles.erase(puddle)


func spawn_drop() -> void:
	var target_player: Player = game.first_player if randf() < 0.5 else game.second_player
	var drop_x := clampf(target_player.global_position.x + randf_range(-140.0, 140.0), 140.0, 1140.0)
	drops.append({"x": drop_x, "t": 0.0, "state": "warn"})
	Sfx.play("ding", 2.0, -12.0)


func splat(splat_x: float) -> void:
	Sfx.play("land", 0.7, -2.0)
	game.burst(Vector2(splat_x, FLOOR_Y - 6.0), 16, 320.0, INK, 70.0)
	game.shake(0.2)

	for each_player in [game.first_player, game.second_player]:
		if absf(each_player.global_position.x - splat_x) < PUDDLE_RADIUS * 0.8 and each_player.global_position.y > FLOOR_Y - 150.0 and each_player.stun_time <= 0.0:
			each_player.stun(SPLAT_STUN)
			each_player.pop(Vector2(1.5, 0.55))
			game.show_message("SPLAT!")

	if puddles.size() >= MAX_PUDDLES:
		puddles.pop_front()
	var blob := PackedVector2Array()
	for blob_index in 18:
		var blob_angle := TAU * blob_index / 18.0
		blob.append(Vector2(cos(blob_angle) * PUDDLE_RADIUS * randf_range(0.8, 1.15), sin(blob_angle) * 11.0 * randf_range(0.8, 1.2)))
	var puddle_dots := []
	for blob_index in 6:
		puddle_dots.append(Vector2(randf_range(-1.3, 1.3) * PUDDLE_RADIUS, randf_range(-14.0, -4.0)))
	puddles.append({"x": splat_x, "age": 0.0, "blob": blob, "puddle_dots": puddle_dots})


func is_in_ink(player_to_check: Player) -> bool:
	for puddle in puddles:
		if puddle["age"] < PUDDLE_TIME + FADE_TIME * 0.5 and absf(player_to_check.global_position.x - puddle["x"]) < PUDDLE_RADIUS:
			return true
	return false


func _on_landed(player: Player, _impact: float) -> void:
	if game.waiting or player.stun_time > 0.0:
		return
	if is_in_ink(player) and randf() < SLIP_FALL_CHANCE:
		player.stun(SLIP_FALL_STUN)
		player.pop(Vector2(1.5, 0.5))
		Sfx.play("ankle")
		game.show_message("SLIPPED!")
		game.shake(0.3)


func _draw() -> void:
	for puddle in puddles:
		var puddle_alpha := clampf((PUDDLE_TIME + FADE_TIME - puddle["age"]) / FADE_TIME, 0.0, 1.0)
		var puddle_position := Vector2(puddle["x"], FLOOR_Y - 3.0)
		var puddle_points := PackedVector2Array()
		for blob_point in puddle["blob"]:
			puddle_points.append(blob_point + puddle_position)
		draw_colored_polygon(puddle_points, Color(INK, 0.9 * puddle_alpha))
		for puddle_dot in puddle["puddle_dots"]:
			draw_circle(puddle_dot + puddle_position, 3.0, Color(INK, 0.9 * puddle_alpha))
		draw_circle(puddle_position + Vector2(-PUDDLE_RADIUS * 0.3, -3.0), 5.0, Color(0.40, 0.45, 0.75, 0.6 * puddle_alpha))

	for drop in drops:
		var drop_x: float = drop["x"]
		var drop_time: float = drop["t"]
		if drop["state"] == "warn":
			var warning_pulse: float = 0.45 + 0.35 * sin(drop_time * 16.0)
			draw_set_transform(Vector2(drop_x, FLOOR_Y - 3.0), 0.0, Vector2(1.0, 0.16))
			draw_arc(Vector2.ZERO, PUDDLE_RADIUS * 0.9, 0.0, TAU, 40, Color(INK, warning_pulse), 10.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_circle(Vector2(drop_x, 10.0), 6.0 + 12.0 * drop_time / WARN_TIME, INK)
		else:
			var fall_progress: float = drop_time / FALL_TIME
			var drop_y := lerpf(10.0, FLOOR_Y - 10.0, fall_progress * fall_progress)
			draw_circle(Vector2(drop_x, drop_y), 14.0, INK)
			draw_colored_polygon(PackedVector2Array([Vector2(drop_x - 12.0, drop_y - 4.0), Vector2(drop_x + 12.0, drop_y - 4.0), Vector2(drop_x, drop_y - 40.0)]), INK)

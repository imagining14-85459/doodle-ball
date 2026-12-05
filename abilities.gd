class_name Abilities
extends Node2D

const MeterScene := preload("res://scenes/ability_meter.tscn")
const FONT = preload("res://art/fonts/PatrickHand-Regular.ttf")
const CIRCUS_TEX := preload("res://art/ability/circus.png")
const STAR_TEX = preload("res://art/ability/star.png")
const JOJO = preload("res://art/ability/jojo.png")

# every ability is in this file; the circus and star use the pngs in art/ability
#NEXT STEP IS TOO ADD JOJO ABILITY. Its been preloaded in const alr
const PASSIVE_FILL_TIME := 30.0
const CHARGE_STEAL = 0.20
const CHARGE_BLOCK := 0.25
const CHARGE_BUCKET = 0.15
const CHARGE_ANKLES := 0.30

const SPEED_TIME := 6.0
const SPEED_MULT = 1.45
const GREEN_MULT := 5

const CIRCUS_FALL := 0.50
const CIRCUS_TIME = 4.0
const CIRCUS_HALF_W := 190.0
const CIRCUS_SLOW := 0.28
const CIRCUS_JUMP = 0.6

const PIPE_TIME := 9.0
const PIPE_X := [86.0, 1194.0]
const PIPE_H = 110.0
const PIPE_ZONE := 58.0

const GIANT_TIME := 7.0
const GIANT_SIZE = 2.0

const FLOOD_TIME := 5.0
const FLOOD_SLOW = 0.4
const FLOOD_JUMP := 0.5

const STAR_RISE := 0.5
const STAR_CHARGE := 3.0
const STAR_LOCK := 0.15
const STAR_BEAM := 1.2
const STAR_STUN := 2.0
const STAR_Y := 125.0
const STAR_HIT := 75.0

const STRETCH_SPEED := 2900.0
const STRETCH_MAX = 1500.0
const STRETCH_PULL := 2100.0
const STRETCH_STUN := 2.0
const WALL_L := 62.0
const WALL_R = 1218.0
const CEIL_Y := 18.0

const BARRIER_TIME := 3.0
const BARRIER_RADIUS := 175.0     # how far around the sorcerer the enemy is kept out
const BARRIER_WALL_L := 85.0      # the enemy is never pushed into a wall
const BARRIER_WALL_R := 1195.0
const BARRIER_COLOR := Color(0.45, 0.35, 1.0)

const TIMESTOP_TIME := 2.0
const TIMESTOP_BUBBLE := 170.0   # radius of the colour bubble around Jojo while the world is grey

# the screen turns grey, except for a bubble around Jojo (he is outside of time)
const TIMESTOP_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float invert_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec2 keep_uv = vec2(0.5, 0.5);
uniform float keep_radius = 170.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 stopped = vec3(g) * vec3(0.86, 0.9, 1.12);
	vec2 d = (SCREEN_UV - keep_uv) * vec2(1280.0, 720.0);
	float keep = 1.0 - smoothstep(keep_radius * 0.7, keep_radius, length(d));
	vec3 col = mix(c, mix(stopped, c, keep), amount);
	col = mix(col, vec3(1.0) - col, invert_flash);
	COLOR = vec4(col, 1.0);
}
"""

const FLOOR_Y := 605.0
const SCREEN := Vector2(1280.0, 720.0)
const INK = Color(0.07, 0.07, 0.09)

var game
var players: Array = []
var ability_meters = []
var charge_amounts := [0.0, 0.0]
var active_effects: Array = [null, null]
var no_shot_timers = [0.0, 0.0]
var speed_afterimages: Array = []
var ground_rings = []
var elapsed_time := 0.0
var boil_tick = 0
var back_layer: Layer
var front_layer: Layer


class Layer extends Node2D:
	var painter: Callable

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


func setup(first_player: Player, second_player: Player, ui_layer: CanvasLayer) -> void:
	players = [first_player, second_player]
	process_physics_priority = -10
	back_layer = Layer.new()
	back_layer.painter = _paint_back
	add_child(back_layer)
	front_layer = Layer.new()
	front_layer.painter = _paint_front
	front_layer.z_index = 1
	add_child(front_layer)
	for player_index in 2:
		var meter = MeterScene.instantiate()
		ui_layer.add_child(meter)
		ability_meters.append(meter)
		players[player_index].power.connect(_on_power)
		players[player_index].jumped.connect(_on_jumped)
		players[player_index].landed.connect(_on_landed)
	ability_meters[0].position = Vector2(14,44)
	ability_meters[1].position = Vector2(1280-14-270, 44)
	ability_meters[1].align_right()


func ability_id(player_index: int) -> String:
	return Global.ability_of(Global.p1_skin if player_index == 0 else Global.p2_skin)


func is_ready(player_index: int) -> bool:
	return active_effects[player_index] == null and charge_amounts[player_index] >= 1.0 and not game.waiting


func add_charge(player: Player, amount: float) -> void:
	var player_index = players.find(player)
	if player_index < 0 or active_effects[player_index] != null: return
	var charge_before: float = charge_amounts[player_index]
	charge_amounts[player_index] = minf(charge_amounts[player_index] + amount, 1.0)
	ability_meters[player_index].pop()
	if charge_amounts[player_index] >= 1.0 and charge_before < 1.0:
		Sfx.play("ready", 1.0, -4.0)


# ---------- THE WORLD (Jojo): stop time ----------

func is_time_stopper(player: Player) -> bool:
	var player_index := players.find(player)
	return player_index >= 0 and active_effects[player_index] != null and active_effects[player_index]["ability_key"] == "double"


func is_time_stopped() -> bool:
	return is_time_stopper(players[0]) or is_time_stopper(players[1])


# true while a plumber is hopping into, travelling through, or rising out of a pipe (they cannot be touched)
func is_warping(player: Player) -> bool:
	var player_index := players.find(player)
	return player_index >= 0 and active_effects[player_index] != null and active_effects[player_index]["ability_key"] == "pipes" and active_effects[player_index]["warp"] != null


# true for the player whose time is stopped (the one who did NOT use the ability)
func time_stopped_for(player_index: int) -> bool:
	return is_time_stopper(players[1 - player_index])


func start_timestop(effect: Dictionary, player: Player) -> void:
	var opponent: Player = players[1 - effect["player_index"]]
	var ball = game.ball
	effect["opponent_was_frozen"] = opponent.frozen
	effect["opponent_velocity"] = opponent.velocity
	effect["tick_timer"] = 0.5
	opponent.frozen = true
	opponent.charging = false    # a shot they were charging is cancelled, so they never get stuck mid-charge
	# a loose or flying ball freezes too; a held ball just stays in its holder's hand
	effect["ball_frozen"] = ball.holder == null
	effect["ball_velocity"] = ball.linear_velocity
	effect["ball_gravity"] = ball.gravity_scale
	if effect["ball_frozen"]:
		ball.gravity_scale = 0.0
		ball.linear_velocity = Vector2.ZERO

	Sfx.play("timestop")
	game.shake(0.8)
	game.punch_zoom(0.07)
	var music_tween := create_tween()
	music_tween.tween_property(Global.music, "pitch_scale", 0.6, 0.15)

	# grey world + colour bubble around Jojo
	var layer := CanvasLayer.new()
	layer.layer = 50
	game.add_child(layer)
	var shade := ColorRect.new()
	shade.size = SCREEN
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade_mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = TIMESTOP_SHADER
	shade_mat.shader = shader
	shade_mat.set_shader_parameter("invert_flash", 1.0)
	shade_mat.set_shader_parameter("keep_radius", TIMESTOP_BUBBLE)
	shade.material = shade_mat
	layer.add_child(shade)
	effect["layer"] = layer
	effect["shade_mat"] = shade_mat
	var shade_tween := create_tween().set_parallel(true)
	shade_tween.tween_method(func(value: float): shade_mat.set_shader_parameter("invert_flash", value), 1.0, 0.0, 0.3)
	shade_tween.tween_method(func(value: float): shade_mat.set_shader_parameter("amount", value), 0.0, 1.0, 0.2)

	# cut in
	var splash := Control.new()
	splash.size = SCREEN
	splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(splash)
	var portrait_texture := AtlasTexture.new()
	portrait_texture.atlas = JOJO
	portrait_texture.region = Rect2(482.0, 5.0, 520.0, 702.0)
	var portrait := TextureRect.new()
	portrait.texture = portrait_texture
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	portrait.size = Vector2(390.0, 526.0)
	portrait.position = Vector2(-420.0, 100.0)
	portrait.modulate.a = 0.0
	splash.add_child(portrait)
	var title := Label.new()
	title.text = "ドンッ!"
	title.size = Vector2(700.0, 150.0)
	title.position = Vector2(520.0, 230.0)
	title.pivot_offset = title.size / 2.0
	title.scale = Vector2(2.4, 2.4)
	title.modulate.a = 0.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 110)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	title.add_theme_color_override("font_outline_color", INK)
	title.add_theme_constant_override("outline_size", 16)
	splash.add_child(title)
	var splash_tween := create_tween().set_parallel(true)
	splash_tween.tween_property(portrait, "position:x", 110.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	splash_tween.tween_property(portrait, "modulate:a", 1.0, 0.12)
	splash_tween.tween_property(title, "scale", Vector2.ONE, 0.2).set_delay(0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	splash_tween.tween_property(title, "modulate:a", 1.0, 0.1).set_delay(0.18)
	splash_tween.chain().tween_interval(0.55)
	splash_tween.chain().tween_property(splash, "modulate:a", 0.0, 0.3)


func update_timestop(effect: Dictionary, delta: float) -> void:
	var player: Player = players[effect["player_index"]]
	var opponent: Player = players[1 - effect["player_index"]]
	var ball = game.ball
	effect["elapsed_time"] += delta
	effect["remaining_fraction"] = clampf(1.0 - effect["elapsed_time"] / TIMESTOP_TIME, 0.0, 1.0)
	opponent.frozen = true     # keep them stopped even if something else un-froze them
	if effect["ball_frozen"]:
		if ball.holder == null:
			ball.linear_velocity = Vector2.ZERO
			ball.angular_velocity = 0.0
		else:
			# Jojo grabbed it: time flows for the ball again
			ball.gravity_scale = effect["ball_gravity"]
			effect["ball_frozen"] = false

	effect["tick_timer"] -= delta
	if effect["tick_timer"] <= 0.0:
		effect["tick_timer"] = 0.5
		Sfx.play("tick", 1.0, -8.0)

	var screen_position: Vector2 = game.get_viewport().get_canvas_transform() * player.global_position
	(effect["shade_mat"] as ShaderMaterial).set_shader_parameter("keep_uv", screen_position / SCREEN)

	if effect["elapsed_time"] >= TIMESTOP_TIME or effect["force_end"]:
		finish_effect(effect["player_index"])


func finish_timestop(effect: Dictionary) -> void:
	var opponent: Player = players[1 - effect["player_index"]]
	var ball = game.ball
	opponent.frozen = effect["opponent_was_frozen"]
	if not game.waiting and not effect["opponent_was_frozen"]:
		opponent.velocity = effect["opponent_velocity"]    # they carry on mid-jump
	if effect["ball_frozen"]:
		ball.gravity_scale = effect["ball_gravity"]
		if not game.waiting and ball.holder == null:
			ball.linear_velocity = effect["ball_velocity"]
		effect["ball_frozen"] = false

	Sfx.play("timeresume")
	game.shake(0.3)
	var music_tween := create_tween()
	music_tween.tween_property(Global.music, "pitch_scale", 1.0, 0.25)
	var layer: CanvasLayer = effect["layer"]
	var shade_mat: ShaderMaterial = effect["shade_mat"]
	var fade := create_tween()
	fade.tween_method(func(value: float): shade_mat.set_shader_parameter("amount", value), 1.0, 0.0, 0.3)
	fade.tween_callback(layer.queue_free)


func _exit_tree() -> void:
	Global.music.pitch_scale = 1.0    # never leave the menu music slowed down


# INFINITY (sorcerer): a barrier enemy cannot enter 

# the circle pops open, stays at full size, then closes over the last 0.3 seconds
func barrier_radius(effect: Dictionary) -> float:
	var opening := ease_out(clampf(effect["elapsed_time"] / 0.25, 0.0, 1.0))
	var closing := clampf((BARRIER_TIME - effect["elapsed_time"]) / 0.3, 0.0, 1.0)
	return BARRIER_RADIUS * opening * closing


func update_barrier(effect: Dictionary, delta: float) -> void:
	var player: Player = players[effect["player_index"]]
	var opponent: Player = players[1 - effect["player_index"]]
	effect["elapsed_time"] += delta
	effect["remaining_fraction"] = clampf(1.0 - effect["elapsed_time"] / BARRIER_TIME, 0.0, 1.0)
	effect["hit_timer"] = maxf(effect["hit_timer"] - delta, 0.0)

	var radius := barrier_radius(effect)
	var offset := opponent.global_position - player.global_position
	if offset.length() < radius and not opponent.frozen:
		# they got inside (jumped in, spun in, or the circle opened on them): push them back out sideways
		var side := signf(offset.x)
		if side == 0.0:
			side = float(player.facing)
		var reach := sqrt(maxf(radius * radius - offset.y * offset.y, 0.0))
		var new_x := player.global_position.x + side * reach
		if new_x < BARRIER_WALL_L or new_x > BARRIER_WALL_R:
			side = -side     # no room against the wall: end up on the other side instead of stuck inside it
			new_x = player.global_position.x + side * reach
		opponent.global_position.x = new_x
		if signf(opponent.velocity.x) == -side:
			opponent.velocity.x = 0.0
		if effect["hit_timer"] <= 0.0:
			effect["hit_timer"] = 0.3
			Sfx.play("barrier_hit", randf_range(0.9, 1.15), -4.0)
			game.shake(0.12)
			game.burst(player.global_position + Vector2(side * radius, offset.y), 8, 240.0, BARRIER_COLOR, 70.0)

	if effect["elapsed_time"] >= BARRIER_TIME or effect["force_end"]:
		finish_effect(effect["player_index"])


func paint_barrier_fill(canvas: CanvasItem, effect: Dictionary) -> void:
	var player: Player = players[effect["player_index"]]
	canvas.draw_circle(player.global_position, barrier_radius(effect), Color(BARRIER_COLOR, 0.14))


func paint_barrier_ring(canvas: CanvasItem, effect: Dictionary) -> void:
	var player: Player = players[effect["player_index"]]
	var radius := barrier_radius(effect)
	var center := player.global_position
	var alpha := 1.0
	if effect["elapsed_time"] > BARRIER_TIME - 0.7:
		alpha = 0.55 + 0.45 * sin(elapsed_time * 30.0)     # blinks just before it closes

	# hand-drawn wobbly outline
	var ring_points := PackedVector2Array()
	var segment_count := 40
	for segment_index in segment_count + 1:
		var angle := TAU * float(segment_index) / float(segment_count)
		ring_points.append(center + Vector2(cos(angle), sin(angle)) * radius + boil_wobble(900 + segment_index) * 3.0)
	canvas.draw_polyline(ring_points, Color(BARRIER_COLOR, 0.9 * alpha), 8.0, true)
	canvas.draw_polyline(ring_points, Color(INK, 0.75 * alpha), 3.0, true)

	# a thinner ring inside that slowly spins as a set of dashes
	for dash_index in 12:
		var dash_start := elapsed_time * 1.5 + dash_index * TAU / 12.0
		canvas.draw_arc(center, radius * 0.88, dash_start, dash_start + TAU / 24.0, 8, Color(0.78, 0.9, 1.0, 0.9 * alpha), 4.0)


func end_all() -> void:
	for effect in active_effects:
		if effect != null:
			effect["force_end"] = true


func _on_power(player: Player) -> void:
	var player_index = players.find(player)
	if player_index < 0 or not is_ready(player_index) or player.stun_time > 0.0 or player.frozen:
		return
	charge_amounts[player_index] = 0.0
	start_effect(player_index)


func start_effect(player_index: int) -> void:
	var ability_key = ability_id(player_index)
	var player: Player = players[player_index]
	var opponent: Player = players[1 - player_index]
	var effect := {"ability_key": ability_key, "player_index": player_index, "elapsed_time": 0.0, "remaining_fraction": 1.0, "force_end": false}
	active_effects[player_index] = effect
	game.show_message("%s %s!" % [game.name_of(player), Global.ability_name(ability_key)])
	Sfx.play("powerup")
	game.shake(0.5)
	game.punch_zoom(0.04)
	player.pop(Vector2(1.5, 0.65))
	game.burst(player.global_position, 26, 430.0, Global.ability_color(ability_key))
	match ability_key:
		"speed":
			effect["ghost_timer"] = 0.0
		"circus":
			start_circus(effect, player)
		"pipes":
			effect["state"] = "rise"
			effect["rise"] = 0.0
			effect["warp"] = null
			effect["cooldown"] = 0.0
			Sfx.play("thud", 1.4, -6.0)
		"giant":
			effect["state"] = "grow"
			effect["state_time"] = 0.0
			effect["tween"] = create_tween()
			effect["tween"].tween_property(player, "size_mult", GIANT_SIZE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			Sfx.play("grow")
			add_ring(player.global_position.x, 230.0)
			game.burst(Vector2(player.global_position.x, FLOOR_Y - 6.0), 24, 360.0, Color(0.55, 0.5, 0.42), 90.0)
		"flood":
			start_flood(effect)
		"star":
			effect["state"] = "rise"
			effect["state_time"] = 0.0
			effect["star_x"] = clampf(player.global_position.x, 120.0, SCREEN.x - 120.0)
			effect["star_start_y"] = player.global_position.y - 100.0
			effect["aim"] = opponent.global_position
			effect["locked"] = false
			effect["hit"] = false
			Sfx.play("grow", 1.7)
		"stretch":
			start_stretch(effect, player)
		"double":
			start_timestop(effect, player)
		"infinity":
			effect["hit_timer"] = 0.0
			Sfx.play("barrier")


func finish_effect(player_index: int) -> void:
	var effect: Dictionary = active_effects[player_index]
	var player: Player = players[player_index]
	match effect["ability_key"]:
		"giant":
			if effect["tween"]:
				effect["tween"].kill()
			player.size_mult = 1.0
		"pipes":
			if effect["warp"] != null:
				cancel_warp(effect, player)
		"stretch":
			player.frozen = false
			player.set_collision_layer_value(2, true)
		"double":
			finish_timestop(effect)
	active_effects[player_index] = null


func _on_landed(player: Player, _impact: float) -> void:
	if player.size_mult > 1.5:
		game.shake(0.3)
		add_ring(player.global_position.x, 150.0)
		game.burst(Vector2(player.global_position.x, FLOOR_Y - 6.0), 12, 260.0, Color(0.55, 0.5, 0.42), 80.0)


func add_ring(ring_x: float, ring_width: float) -> void:
	ground_rings.append({"x": ring_x, "elapsed_time": 0.0, "max_width": ring_width})


func _process(delta: float) -> void:
	elapsed_time += delta
	boil_tick = int(elapsed_time * 8.0)
	back_layer.queue_redraw()
	front_layer.queue_redraw()


func _physics_process(delta: float) -> void:
	for player_index in 2:
		if active_effects[player_index] == null and not game.waiting and not time_stopped_for(player_index):
			var charge_before: float = charge_amounts[player_index]
			charge_amounts[player_index] = minf(charge_amounts[player_index] + delta/PASSIVE_FILL_TIME, 1.0)
			if charge_amounts[player_index] >= 1.0 and charge_before < 1.0:
				Sfx.play("ready", 1.0, -4.0)
				ability_meters[player_index].pop()
		no_shot_timers[player_index] = maxf(no_shot_timers[player_index] - delta, 0.0)

	for player_index in 2:
		var effect = active_effects[player_index]
		if effect == null or time_stopped_for(player_index):
			continue
		match effect["ability_key"]:
			"speed": update_speed(effect, delta)
			"circus": update_circus(effect, delta)
			"pipes": update_pipes(effect, delta)
			"giant": update_giant(effect, delta)
			"flood": update_flood(effect, delta)
			"star": update_star(effect, delta)
			"stretch": update_stretch(effect, delta)
			"double": update_timestop(effect, delta)
			"infinity": update_barrier(effect, delta)

	for afterimage in speed_afterimages.duplicate():
		afterimage["alpha"] -= delta * 4.5
		if afterimage["alpha"] <= 0.0:
			speed_afterimages.erase(afterimage)
	for ring in ground_rings.duplicate():
		ring["elapsed_time"] += delta
		if ring["elapsed_time"] > 0.55: ground_rings.erase(ring)

	apply_modifiers()
	update_meters()


# runs every frame and works out what the active abilities do to each player
func apply_modifiers() -> void:
	for player in players:
		player.speed_boost = 1.0
		player.jump_mult = 1.0
		player.green_mult = 1.0
		player.shoot_locked = false
		player.sprite.modulate = Color.WHITE
	for player_index in 2:
		var effect = active_effects[player_index]
		if effect == null or time_stopped_for(player_index):
			continue
		var player: Player = players[player_index]
		var opponent: Player = players[1 - player_index]
		match effect["ability_key"]:
			"speed":
				player.speed_boost *= SPEED_MULT
				player.green_mult *= GREEN_MULT
			"circus":
				if effect["state"] == "up" and circus_inside(effect, opponent):
					opponent.speed_boost *= CIRCUS_SLOW
					opponent.jump_mult *= CIRCUS_JUMP
					opponent.shoot_locked = true
					if opponent.has_ball and opponent.ctrl_pressed("shoot") and no_shot_timers[1 - player_index] <= 0.0:
						no_shot_timers[1 - player_index] = 0.6
						Sfx.play("nope")
			"flood":
				if effect["water_level_eased"] > 0.3:
					opponent.speed_boost *= FLOOD_SLOW
					opponent.jump_mult *= FLOOD_JUMP
					opponent.sprite.modulate = Color(0.72, 0.86, 1.0)
			"infinity":
				# walking into the barrier is impossible: the enemy just stops at its edge
				var barrier_gap := opponent.global_position.distance_to(player.global_position)
				var toward_sorcerer := signf(player.global_position.x - opponent.global_position.x)
				if barrier_gap < barrier_radius(effect) + 16.0 and signf(opponent.ctrl_axis()) == toward_sorcerer:
					opponent.speed_boost *= 0.0


func update_meters() -> void:
	for player_index in 2:
		var ability_key = ability_id(player_index)
		var ability_title = Global.ability_name(ability_key)
		var meter_color = Global.ability_color(ability_key)
		var key_label = "E" if player_index == 0 else "."
		var is_cpu_meter: bool = Global.vs_cpu and player_index == 1
		if active_effects[player_index] != null:
			ability_meters[player_index].show_state(clampf(active_effects[player_index]["remaining_fraction"], 0.0, 1.0), "%s ON!" % ability_title, 1.0, meter_color, false)
		elif charge_amounts[player_index] >= 1.0:
			var ready_text: String = ("%s READY!" % ability_title) if is_cpu_meter else ("%s READY! press %s" % [ability_title, key_label])
			ability_meters[player_index].show_state(1.0, ready_text, 1.0, meter_color, true)
		else:
			ability_meters[player_index].show_state(charge_amounts[player_index], "%s charging..." % ability_title, 0.8, meter_color, false)


func update_speed(effect: Dictionary, delta: float) -> void:
	var player: Player = players[effect["player_index"]]
	effect["elapsed_time"] += delta
	effect["remaining_fraction"] = 1.0 - effect["elapsed_time"]/SPEED_TIME
	effect["ghost_timer"] -= delta
	if effect["ghost_timer"] <= 0.0 and absf(player.velocity.x) > 60.0:
		effect["ghost_timer"] = 0.045
		speed_afterimages.append({
			"position": player.sprite.global_position, "texture": player.sprite.texture, "flip": player.sprite.flip_h,
			"scale": player.sprite.scale, "rotation": player.sprite.rotation, "alpha": 0.55})
	if effect["elapsed_time"] >= SPEED_TIME or effect["force_end"]:
		finish_effect(effect["player_index"])


func start_circus(effect: Dictionary, player: Player) -> void:
	effect["center_x"] = clampf(player.global_position.x, CIRCUS_HALF_W, SCREEN.x - CIRCUS_HALF_W)
	effect["state"] = "fall"
	effect["state_time"] = 0.0
	Sfx.play("honk")
	Sfx.play("whistle", 1.0, -8.0)


func circus_inside(effect: Dictionary, player: Player) -> bool:
	return absf(player.global_position.x - effect["center_x"]) < CIRCUS_HALF_W - 10.0 and player.global_position.y > FLOOR_Y - 330.0


func update_circus(effect: Dictionary, delta: float) -> void:
	effect["state_time"] += delta
	match effect["state"]:
		"fall":
			effect["remaining_fraction"] = 1.0
			var clown: Player = players[effect["player_index"]]
			effect["center_x"] = clampf(clown.global_position.x, CIRCUS_HALF_W, SCREEN.x - CIRCUS_HALF_W)
			if effect["force_end"]:
				finish_effect(effect["player_index"])
			elif effect["state_time"] >= CIRCUS_FALL:
				land_circus(effect)
		"up":
			effect["remaining_fraction"] = 1.0 - effect["state_time"]/CIRCUS_TIME
			if effect["state_time"] >= CIRCUS_TIME or effect["force_end"]:
				effect["state"] = "collapse"
				effect["state_time"] = 0.0
				Sfx.play("honk", 0.75, -6.0)
		"collapse":
			effect["remaining_fraction"] = 0.0
			if effect["state_time"] >= 0.4:
				confetti(Vector2(effect["center_x"], FLOOR_Y - 60.0), 1.0)
				Sfx.play("thud", 1.5, -8.0)
				finish_effect(effect["player_index"])


func land_circus(effect: Dictionary) -> void:
	effect["state"] = "up"
	effect["state_time"] = 0.0
	Sfx.play("thud")
	game.shake(0.6)
	game.hit_stop(0.06)
	add_ring(effect["center_x"], CIRCUS_HALF_W + 60.0)
	confetti(Vector2(effect["center_x"], FLOOR_Y - 10.0), 1.4)


func confetti(burst_position: Vector2, amount_scale: float) -> void:
	game.burst(burst_position, int(14 * amount_scale), 420.0, Color(0.93, 0.22, 0.24), 200.0)
	game.burst(burst_position, int(12*amount_scale), 380.0, Color(1.0, 0.85, 0.22), 200.0)
	game.burst(burst_position, int(12 * amount_scale), 340.0, Color(0.25, 0.65, 1.0), 200.0)


func pipes_up(player_index: int) -> bool:
	return active_effects[player_index] != null and active_effects[player_index]["ability_key"] == "pipes" and active_effects[player_index]["state"] == "up"


func pipe_far_from(current_x: float) -> float:
	return PIPE_X[0] if absf(PIPE_X[0] - current_x) > absf(PIPE_X[1] - current_x) else PIPE_X[1]


func update_pipes(effect: Dictionary, delta: float) -> void:
	var player_index: int = effect["player_index"]
	var player: Player = players[player_index]
	effect["elapsed_time"] += delta
	effect["cooldown"] -= delta
	if effect["force_end"] and effect["warp"] != null:
		cancel_warp(effect, player)
	if effect["warp"] != null:
		update_warp(effect, player, delta)
	match effect["state"]:
		"rise":
			effect["rise"] = minf(effect["rise"] + delta / 0.35, 1.0)
			if effect["force_end"]:
				effect["state"] = "leave"
			elif effect["rise"] >= 1.0:
				effect["state"] = "up"
		"up":
			effect["remaining_fraction"] = 1.0 - effect["elapsed_time"] / PIPE_TIME
			if (effect["elapsed_time"] >= PIPE_TIME or effect["force_end"]) and effect["warp"] == null:
				effect["state"] = "leave"
		"leave":
			effect["remaining_fraction"] = 0.0
			effect["rise"] = maxf(effect["rise"] - delta/0.4, 0.0)
			if effect["rise"] <= 0.0:
				finish_effect(effect["player_index"])


func _on_jumped(player: Player) -> void:
	var player_index = players.find(player)
	var effect = active_effects[player_index]
	if effect == null or effect["ability_key"] != "pipes" or effect["state"] != "up" or effect["warp"] != null or effect["cooldown"] > 0.0 or game.waiting:
		return
	for pipe_index in 2:
		if absf(player.global_position.x - PIPE_X[pipe_index]) < PIPE_ZONE:
			begin_warp(effect, player, pipe_index)
			return


func begin_warp(effect: Dictionary, player: Player, pipe_index: int) -> void:
	effect["warp"] = {"state": "hop", "elapsed_time": 0.0, "from_pipe": pipe_index, "to_pipe": 1 - pipe_index, "start_position": player.global_position}
	player.frozen = true
	player.charging = false
	player.velocity = Vector2.ZERO
	player.set_collision_layer_value(2, false)


func set_clip(player: Player, clip_y: float) -> void:
	(player.sprite.material as ShaderMaterial).set_shader_parameter("clip_y", clip_y)


func update_warp(effect: Dictionary, player: Player, delta: float) -> void:
	var warp: Dictionary = effect["warp"]
	warp["elapsed_time"] += delta
	var pipe_top_y = FLOOR_Y - PIPE_H
	var hop_body_y = pipe_top_y - 100.0
	var sunk_body_y = hop_body_y + 200.0
	var from_x: float = PIPE_X[warp["from_pipe"]]
	var to_x: float = PIPE_X[warp["to_pipe"]]
	match warp["state"]:
		"hop":
			var progress = minf(warp["elapsed_time"] / 0.2, 1.0)
			var start_position: Vector2 = warp["start_position"]
			player.global_position = Vector2(lerpf(start_position.x, from_x, ease_out(progress)), lerpf(start_position.y, hop_body_y, ease_out(progress)) - 40.0 * sin(PI*progress))
			if progress >= 1.0:
				warp["state"] = "sink"
				warp["elapsed_time"] = 0.0
				set_clip(player, pipe_top_y + 8.0)
				Sfx.play("warp")
		"sink":
			var progress := minf(warp["elapsed_time"] / 0.25, 1.0)
			player.global_position = Vector2(from_x, lerpf(hop_body_y, sunk_body_y, progress*progress))
			if progress >= 1.0:
				warp["state"] = "travel"
				warp["elapsed_time"] = 0.0
				player.sprite.visible = false
				player.name_label.visible = false
				if player.has_ball:
					game.ball.visible = false
		"travel":
			player.global_position = Vector2(to_x, sunk_body_y)
			if warp["elapsed_time"] >= 0.28:
				warp["state"] = "rise"
				warp["elapsed_time"] = 0.0
				player.sprite.visible = true
				player.name_label.visible = true
				game.ball.visible = true
				Sfx.play("warp", 1.3)
		"rise":
			var progress = minf(warp["elapsed_time"] / 0.3, 1.0)
			player.global_position = Vector2(to_x, lerpf(sunk_body_y, hop_body_y - 30.0, ease_out(progress)))
			if progress >= 1.0:
				set_clip(player, 100000.0)
				player.frozen = false
				player.set_collision_layer_value(2, true)
				player.velocity = Vector2(0.0, -650.0)
				player.facing = player.attack_dir
				player.pop(Vector2(0.78, 1.3))
				game.burst(Vector2(to_x, pipe_top_y), 14, 320.0, Color(0.2, 0.78, 0.3), 120.0)
				game.shake(0.2)
				effect["cooldown"] = 0.9
				effect["warp"] = null


func cancel_warp(effect: Dictionary, player: Player) -> void:
	var warp: Dictionary = effect["warp"]
	var return_x: float = PIPE_X[warp["from_pipe"]] if warp["state"] in ["hop", "sink", "travel"] else PIPE_X[warp["to_pipe"]]
	player.global_position = Vector2(return_x, 520.0)
	player.velocity = Vector2.ZERO
	player.frozen = false
	player.sprite.visible = true
	player.name_label.visible = true
	game.ball.visible = true
	player.set_collision_layer_value(2, true)
	set_clip(player, 100000.0)
	effect["warp"] = null


func update_giant(effect: Dictionary, delta: float) -> void:
	var player: Player = players[effect["player_index"]]
	effect["elapsed_time"] += delta
	effect["state_time"] += delta
	match effect["state"]:
		"grow":
			effect["remaining_fraction"] = 1.0 - effect["elapsed_time"]/GIANT_TIME
			if effect["elapsed_time"] >= GIANT_TIME or effect["force_end"]:
				effect["state"] = "shrink"
				effect["state_time"] = 0.0
				effect["tween"].kill()
				effect["tween"] = create_tween()
				effect["tween"].tween_property(player, "size_mult", 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				Sfx.play("snap", 0.7)
		"shrink":
			effect["remaining_fraction"] = 0.0
			if effect["state_time"] >= 0.4:
				finish_effect(effect["player_index"])


func start_flood(effect: Dictionary) -> void:
	effect["state"] = "rise"
	effect["water_level"] = 0.0
	effect["water_level_eased"] = 0.0
	effect["state_time"] = 0.0
	effect["bubbles"] = []
	effect["bubble_timer"] = 0.0
	var fish_colors = [Color(1.0, 0.55, 0.2), Color(1.0, 0.85, 0.25), Color(1.0, 0.5, 0.7)]
	effect["fish"] = []
	for fish_index in 3:
		effect["fish"].append({
			"x": randf_range(100.0, 1180.0), "y": randf_range(250.0, 540.0), "direction": 1.0 if fish_index % 2 == 0 else -1.0,
			"speed": randf_range(70.0, 120.0), "color": fish_colors[fish_index], "phase": randf() * 6.0})
	Sfx.play("splash")


func update_flood(effect: Dictionary, delta: float) -> void:
	var opponent: Player = players[1 - effect["player_index"]]
	effect["elapsed_time"] += delta
	effect["water_level_eased"] = smoothstep(0.0, 1.0, effect["water_level"])
	match effect["state"]:
		"rise":
			effect["remaining_fraction"] = 1.0
			effect["water_level"] = minf(effect["water_level"] + delta / 0.8, 1.0)
			if effect["force_end"]:
				effect["state"] = "drain"
			elif effect["water_level"] >= 1.0:
				effect["state"] = "hold"
				effect["state_time"] = 0.0
		"hold":
			effect["state_time"] += delta
			effect["remaining_fraction"] = 1.0 - effect["state_time"] / FLOOD_TIME
			if effect["state_time"] >= FLOOD_TIME or effect["force_end"]:
				effect["state"] = "drain"
		"drain":
			effect["remaining_fraction"] = 0.0
			effect["water_level"] = maxf(effect["water_level"] - delta/0.9, 0.0)
			if effect["water_level"] <= 0.0:
				finish_effect(effect["player_index"])
				return

	var water_surface_y = lerpf(SCREEN.y + 20.0, -30.0, effect["water_level_eased"])
	effect["bubble_timer"] -= delta
	if effect["bubble_timer"] <= 0.0 and effect["water_level_eased"] > 0.4 and effect["bubbles"].size() < 40:
		effect["bubble_timer"] = 0.12
		effect["bubbles"].append({"x": opponent.global_position.x + randf_range(-18.0, 18.0), "y": opponent.global_position.y - 70.0,
				"radius": randf_range(5.0, 10.0), "rise_speed": randf_range(50.0, 90.0), "phase": randf() * 6.0})
		effect["bubbles"].append({"x": randf_range(0.0, SCREEN.x), "y": randf_range(maxf(water_surface_y + 40.0, 100.0), 700.0),
			"radius": randf_range(6.0, 14.0), "rise_speed": randf_range(40.0, 80.0), "phase": randf() * 6.0})
		if randf() < 0.3:
			Sfx.play("bloop", randf_range(0.8, 1.3), -20.0)
	for bubble in effect["bubbles"].duplicate():
		bubble["y"] -= bubble["rise_speed"] * delta
		if bubble["y"] < water_surface_y:
			effect["bubbles"].erase(bubble)
	for fish in effect["fish"]:
		fish["x"] += fish["direction"] * fish["speed"] * delta
		if fish["x"] > SCREEN.x + 80.0:
			fish["x"] = -80.0
		elif fish["x"] < -80.0:
			fish["x"] = SCREEN.x + 80.0


func update_star(effect: Dictionary, delta: float) -> void:
	var opponent: Player = players[1 - effect["player_index"]]
	effect["elapsed_time"] += delta
	effect["state_time"] += delta
	effect["remaining_fraction"] = 1.0 - effect["elapsed_time"] / (STAR_RISE + STAR_CHARGE + STAR_BEAM)
	if effect["force_end"] and effect["state"] in ["rise", "charge"]:
		effect["state"] = "leave"
		effect["state_time"] = 0.0
	match effect["state"]:
		"rise":
			if effect["state_time"] >= STAR_RISE:
				effect["state"] = "charge"
				effect["state_time"] = 0.0
				Sfx.play("charge_up", 0.34, -4.0)
		"charge":
			if effect["state_time"] < STAR_CHARGE - STAR_LOCK:
				effect["aim"] = opponent.global_position
			elif not effect["locked"]:
				effect["locked"] = true
				Sfx.play("ding", 0.6, -4.0)
			if effect["state_time"] >= STAR_CHARGE:
				fire_star(effect, opponent)
		"fire":
			if effect["state_time"] >= STAR_BEAM:
				effect["state"] = "leave"
				effect["state_time"] = 0.0
		"leave":
			effect["remaining_fraction"] = 0.0
			if effect["state_time"] >= 0.45:
				finish_effect(effect["player_index"])


func star_pos(effect: Dictionary) -> Vector2:
	var player: Player = players[effect["player_index"]]
	match effect["state"]:
		"rise":
			var progress = ease_out(clampf(effect["state_time"] / STAR_RISE, 0.0, 1.0))
			return Vector2(lerpf(player.global_position.x, effect["star_x"], progress), lerpf(effect["star_start_y"], STAR_Y, progress))
		"leave":
			var progress = clampf(effect["state_time"]/0.45, 0.0, 1.0)
			return Vector2(effect["star_x"], lerpf(STAR_Y, -120.0, progress*progress))
	return Vector2(effect["star_x"], STAR_Y + sin(elapsed_time * 3.0) * 5.0)


func star_dir(effect: Dictionary) -> Vector2:
	return (effect["aim"] - Vector2(effect["star_x"], STAR_Y)).normalized()


func fire_star(effect: Dictionary, opponent: Player) -> void:
	effect["state"] = "fire"
	effect["state_time"] = 0.0
	var star_position = Vector2(effect["star_x"], STAR_Y)
	var beam_end = star_position + star_dir(effect) * 2000.0
	var closest_point = Geometry2D.get_closest_point_to_segment(opponent.global_position, star_position, beam_end)
	effect["hit"] = closest_point.distance_to(opponent.global_position) < STAR_HIT and not opponent.frozen
	Sfx.play("laser")
	game.shake(0.7)
	if effect["hit"]:
		opponent.stun(STAR_STUN)
		opponent.warp_flash(STAR_STUN)
		opponent.pop(Vector2(1.6, 0.5))
		game.show_message("STUNNED!")
		game.hit_stop(0.12)
		game.punch_zoom(0.05)
		game.burst(opponent.global_position, 30, 520.0, Color(0.85, 0.08, 0.1))
		game.burst(opponent.global_position, 14, 380.0, Color(0.05, 0.05, 0.06))
		Sfx.play("punch")
	else:
		game.show_message("DODGED!")
		game.burst(effect["aim"], 12, 300.0, Color(0.85, 0.08, 0.1))


func shoulder(player: Player) -> Vector2:
	return player.global_position + Vector2(player.facing * 3.0, -11.0)


func start_stretch(effect: Dictionary, player: Player) -> void:
	var facing_sign := 1.0 if player.facing >= 0 else -1.0
	var direction = Vector2(facing_sign, 0.0)
	if player.ctrl_pressed("jump"):
		direction = Vector2(facing_sign, -1.0).normalized()
	effect["direction"] = direction
	effect["arm_length"] = 0.0
	effect["state"] = "reach"
	effect["state_time"] = 0.0
	effect["anchor"] = Vector2.ZERO
	player.frozen = true
	player.charging = false
	player.velocity = Vector2.ZERO
	player.facing = int(facing_sign)
	Sfx.play("stretch")


func stretch_hits_player(test_point: Vector2, target_player: Player) -> bool:
	var size_scale = target_player.size_mult
	return absf(test_point.x - target_player.global_position.x) < 32.0 * size_scale \
		and test_point.y > target_player.global_position.y - 92.0 * size_scale \
		and test_point.y < target_player.global_position.y + 88.0


func update_stretch(effect: Dictionary, delta: float) -> void:
	var player: Player = players[effect["player_index"]]
	var opponent: Player = players[1 - effect["player_index"]]
	if effect["force_end"]:
		finish_effect(effect["player_index"])
		return
	effect["elapsed_time"] += delta
	effect["state_time"] += delta
	effect["remaining_fraction"] = clampf(1.0 - effect["elapsed_time"] / 1.3, 0.0, 1.0)
	player.steal_anim = 0.1
	var direction: Vector2 = effect["direction"]
	match effect["state"]:
		"reach":
			var previous_length: float = effect["arm_length"]
			var advance_distance = STRETCH_SPEED * delta
			var shoulder_position = shoulder(player)
			var step_count = int(ceil(advance_distance / 12.0))
			for step_index in range(1, step_count + 1):
				var test_length = previous_length + advance_distance * step_index / step_count
				var test_point = shoulder_position + direction * test_length
				if opponent.stun_time <= 0.0 and not opponent.frozen and stretch_hits_player(test_point, opponent):
					effect["arm_length"] = test_length
					stretch_enemy(effect, opponent, test_point)
					return
				if test_point.x <= WALL_L or test_point.x >= WALL_R or test_point.y <= CEIL_Y or test_length >= STRETCH_MAX:
					effect["arm_length"] = test_length
					stretch_wall(effect, player, test_point)
					return
			effect["arm_length"] = previous_length + advance_distance
		"retract":
			effect["arm_length"] = maxf(effect["arm_length"] - STRETCH_SPEED * 1.4 * delta, 0.0)
			if effect["arm_length"] <= 0.0:
				finish_effect(effect["player_index"])
		"pull":
			var wall_anchor: Vector2 = effect["anchor"]
			var pull_target = wall_anchor - direction * 42.0 - Vector2(player.facing * 3.0, -11.0)
			pull_target.x = clampf(pull_target.x, 80.0, 1200.0)
			pull_target.y = clampf(pull_target.y, 110.0, 520.0)
			player.global_position = player.global_position.move_toward(pull_target, STRETCH_PULL * delta)
			if player.global_position.distance_to(pull_target) < 4.0:
				effect["state"] = "stick"
				effect["state_time"] = 0.0
				Sfx.play("thud", 1.5, -6.0)
				game.shake(0.3)
				game.burst(wall_anchor, 14, 320.0, Color(1.0, 0.8, 0.6), 140.0)
		"stick":
			if effect["state_time"] >= 0.18:
				player.velocity = direction * 200.0 if direction.y < 0.0 else Vector2.ZERO
				finish_effect(effect["player_index"])


func stretch_enemy(effect: Dictionary, opponent: Player, hit_point: Vector2) -> void:
	effect["state"] = "retract"
	effect["state_time"] = 0.0
	opponent.stun(STRETCH_STUN)
	opponent.warp_flash(STRETCH_STUN)
	opponent.pop(Vector2(1.5, 0.55))
	game.show_message("GUM GUM STUN!")
	Sfx.play("punch")
	game.shake(0.8)
	game.hit_stop(0.1)
	game.punch_zoom(0.05)
	game.burst(hit_point, 26, 460.0, Color(1.0, 0.8, 0.6))


func stretch_wall(effect: Dictionary, player: Player, hit_point: Vector2) -> void:
	effect["state"] = "pull"
	effect["state_time"] = 0.0
	effect["anchor"] = hit_point
	player.set_collision_layer_value(2, false)
	Sfx.play("snap", 1.3)
	game.shake(0.25)
	game.burst(hit_point, 12, 300.0, Color(0.9, 0.9, 0.9), 120.0)


func ease_out(progress: float) -> float:
	return 1.0 - pow(1.0 - progress, 3.0)


func ease_out_back(progress: float) -> float:
	var overshoot = 1.70158
	return 1.0 + (overshoot+1.0) * pow(progress-1.0, 3.0) + overshoot * pow(progress-1.0, 2.0)


func boil_wobble(noise_seed: int) -> Vector2:
	var noise_x = sin(float(noise_seed) * 12.9898 + float(boil_tick) * 78.233) * 43758.5453
	var noise_y = sin(float(noise_seed) * 26.651 + float(boil_tick) * 37.719) * 24634.6345
	return Vector2(noise_x - floorf(noise_x), noise_y - floorf(noise_y)) * 2.0 - Vector2.ONE


func draw_doodle_polygon(canvas: CanvasItem, points: PackedVector2Array, fill_color: Color, line_width := 4.5, wobble_seed := 0, wobble_amount := 2.2, draw_outline := true) -> void:
	var wobbled_points := PackedVector2Array()
	for point_index in points.size():
		wobbled_points.append(points[point_index] + boil_wobble(wobble_seed + point_index) * wobble_amount)
	if fill_color.a > 0.0:
		canvas.draw_colored_polygon(wobbled_points, fill_color)
	if not draw_outline: return
	var closed_loop = wobbled_points.duplicate()
	closed_loop.append(wobbled_points[0])
	canvas.draw_polyline(closed_loop, INK, line_width, true)
	var second_pass_points = PackedVector2Array()
	for point_index in points.size():
		second_pass_points.append(points[point_index] + boil_wobble(wobble_seed + point_index + 57) * wobble_amount * 1.3)
	second_pass_points.append(second_pass_points[0])
	canvas.draw_polyline(second_pass_points, Color(INK, 0.5), line_width*0.5, true)


func ellipse_points(center: Vector2, radius_x: float, radius_y: float, segment_count := 16, start_angle := 0.0, end_angle := TAU) -> PackedVector2Array:
	var points = PackedVector2Array()
	for segment_index in segment_count + 1:
		var angle = lerpf(start_angle, end_angle, float(segment_index) / float(segment_count))
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	if is_equal_approx(end_angle - start_angle, TAU):
		points.remove_at(points.size() - 1)
	return points


func star_points(center: Vector2, outer_radius: float, inner_radius: float, rotation_angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point_index in 10:
		var radius = outer_radius if point_index % 2 == 0 else inner_radius
		var angle = rotation_angle + TAU * float(point_index)/10.0 - PI/2.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


func label_at(canvas: CanvasItem, text: String, label_position: Vector2, font_size: int, fill_color: Color) -> void:
	var text_width = 400.0
	var draw_position = label_position - Vector2(text_width/2.0, 0.0)
	canvas.draw_string_outline(FONT, draw_position, text, HORIZONTAL_ALIGNMENT_CENTER, text_width, font_size, 10, INK)
	canvas.draw_string(FONT, draw_position, text, HORIZONTAL_ALIGNMENT_CENTER, text_width, font_size, fill_color)


func reset_transform(canvas: CanvasItem) -> void:
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _paint_back(canvas: CanvasItem) -> void:
	for ring in ground_rings:
		var progress: float = ring["elapsed_time"] / 0.55
		canvas.draw_set_transform(Vector2(ring["x"], FLOOR_Y - 3.0), 0.0, Vector2(1.0, 0.18))
		canvas.draw_arc(Vector2.ZERO, lerpf(20.0, ring["max_width"], ease_out(progress)), 0.0, TAU, 40, Color(INK, 1.0 - progress), lerpf(10.0, 2.0, progress))
	reset_transform(canvas)

	for afterimage in speed_afterimages:
		var texture: Texture2D = afterimage["texture"]
		var afterimage_scale: Vector2 = afterimage["scale"]
		canvas.draw_set_transform(afterimage["position"], afterimage["rotation"], Vector2(-afterimage_scale.x if afterimage["flip"] else afterimage_scale.x, afterimage_scale.y))
		canvas.draw_texture(texture, -texture.get_size() * 0.5, Color(0.4, 1.0, 0.5, afterimage["alpha"]))
	reset_transform(canvas)

	for player_index in 2:
		var effect = active_effects[player_index]
		if effect == null: continue
		match effect["ability_key"]:
			"speed": paint_speed(canvas, effect)
			"circus": paint_circus(canvas, effect)
			"infinity": paint_barrier_fill(canvas, effect)


func paint_speed(canvas: CanvasItem, effect: Dictionary) -> void:
	var player: Player = players[effect["player_index"]]
	var feet_position = Vector2(player.global_position.x, minf(player.global_position.y + 85.0, FLOOR_Y) - 3.0)
	var pulse = 1.0 + 0.08*sin(elapsed_time * 12.0)
	canvas.draw_set_transform(feet_position, 0.0, Vector2(1.0, 0.2))
	canvas.draw_circle(Vector2.ZERO, 58.0 * pulse, Color(0.3, 0.9, 0.4, 0.45))
	canvas.draw_arc(Vector2.ZERO, 58.0 * pulse, 0.0, TAU, 32, INK, 8.0)
	reset_transform(canvas)
	if absf(player.velocity.x) > 60.0:
		var trail_direction = -signf(player.velocity.x)
		for line_index in 5:
			var line_wobble = boil_wobble(line_index*3 + effect["player_index"]*17)
			var line_y = player.global_position.y - 70.0 + line_index * 34.0 + line_wobble.y * 5.0
			var line_start_x = player.global_position.x + trail_direction * (34.0 + 18.0 * absf(line_wobble.x))
			var line_end_x = line_start_x + trail_direction * (46.0 + 36.0 * absf(boil_wobble(line_index + 40).x))
			canvas.draw_line(Vector2(line_start_x, line_y), Vector2(line_end_x, line_y + line_wobble.y * 3.0), INK, 4.5, true)


func paint_circus(canvas: CanvasItem, effect: Dictionary) -> void:
	var center_x: float = effect["center_x"]
	match effect["state"]:
		"fall":
			var fall_progress: float = clampf(effect["state_time"] / CIRCUS_FALL, 0.0, 1.0)
			canvas.draw_set_transform(Vector2(center_x, FLOOR_Y - 3.0), 0.0, Vector2(1.0, 0.16))
			var shadow_radius = CIRCUS_HALF_W * (0.45 + 0.55*fall_progress)
			canvas.draw_circle(Vector2.ZERO, shadow_radius, Color(INK, 0.1 + 0.18*fall_progress))
			for loop_index in 24:
				var dash_angle = TAU * loop_index / 24.0 + elapsed_time * 0.8
				canvas.draw_arc(Vector2.ZERO, shadow_radius, dash_angle, dash_angle + 0.17, 4, Color(INK, 0.55 + 0.35 * sin(elapsed_time * 16.0)), 10.0)
			reset_transform(canvas)
			var fall_offset_y = -840.0 * (1.0 - fall_progress*fall_progress)
			for loop_index in 3:
				var streak_x = center_x + (loop_index - 1) * 120.0 + boil_wobble(loop_index).x * 6.0
				var streak_top = FLOOR_Y + fall_offset_y - 400.0
				canvas.draw_line(Vector2(streak_x, streak_top - 40.0), Vector2(streak_x, streak_top - 150.0), Color(INK, 0.6), 5.0, true)
			draw_tent(canvas, center_x, fall_offset_y, 1.0, 1.0, sin(effect["state_time"] * 12.0) * 0.05 * (1.0 - fall_progress))
		"up":
			var squash_amount = 1.0 - 0.26 * exp(-7.0 * effect["state_time"]) * cos(22.0 * effect["state_time"])
			draw_tent(canvas, center_x, 0.0, clampf(1.0/squash_amount, 0.85, 1.25), squash_amount, 0.0)
		"collapse":
			var progress: float = clampf(effect["state_time"] / 0.4, 0.0, 1.0)
			draw_tent(canvas, center_x, 0.0, 1.0 + 0.25*progress, lerpf(1.0, 0.04, progress*progress), 0.0)


func draw_tent(canvas: CanvasItem, center_x: float, offset_y: float, scale_x: float, scale_y: float, rotation_angle: float) -> void:
	var tent_width = CIRCUS_HALF_W * 2.1
	var height = tent_width * float(CIRCUS_TEX.get_height()) / float(CIRCUS_TEX.get_width())
	var boil_offset = boil_wobble(77) * 1.6
	canvas.draw_set_transform(Vector2(center_x, FLOOR_Y + offset_y) + boil_offset, rotation_angle + boil_wobble(78).x * 0.01, Vector2(scale_x, scale_y))
	canvas.draw_texture_rect(CIRCUS_TEX, Rect2(-tent_width/2.0, -height, tent_width, height), false)
	reset_transform(canvas)


func _paint_front(canvas: CanvasItem) -> void:
	for player_index in 2:
		var effect = active_effects[player_index]
		if effect != null and effect["ability_key"] == "pipes":
			paint_pipes(canvas, effect)
	for player_index in 2:
		var effect = active_effects[player_index]
		if effect != null and effect["ability_key"] == "circus" and effect["state"] == "up" and circus_inside(effect, players[1 - player_index]):
			paint_stuck(canvas, players[1 - player_index])
	for player_index in 2:
		var effect = active_effects[player_index]
		if effect != null and effect["ability_key"] == "flood":
			paint_flood(canvas, effect)
	for player_index in 2:
		var effect = active_effects[player_index]
		if effect != null and effect["ability_key"] == "star":
			paint_star(canvas, effect)
		elif effect != null and effect["ability_key"] == "stretch":
			paint_stretch(canvas, effect)
	for player_index in 2:
		var effect = active_effects[player_index]
		if effect != null and effect["ability_key"] == "infinity":
			paint_barrier_ring(canvas, effect)
	for player_index in 2:
		if no_shot_timers[player_index] > 0.0:
			var player: Player = players[player_index]
			var text_jitter = boil_wobble(player_index + 7) * 3.0
			label_at(canvas, "NO SHOT!", player.global_position + Vector2(0.0, -150.0 - (0.6 - no_shot_timers[player_index]) * 30.0) + text_jitter, 40, Color(0.95, 0.2, 0.2))


func paint_stuck(canvas: CanvasItem, player: Player) -> void:
	for star_index in 3:
		var angle = elapsed_time*5.0 + star_index * TAU/3.0
		var sparkle_position = player.global_position + Vector2(cos(angle) * 36.0, -122.0 + sin(angle) * 9.0)
		draw_doodle_polygon(canvas, star_points(sparkle_position, 11.0, 5.0, angle * 2.0), Color(1.0, 0.85, 0.22), 3.0, 600 + star_index*11, 1.0)


func paint_star(canvas: CanvasItem, effect: Dictionary) -> void:
	var rage_red = Color(0.85, 0.08, 0.1)
	var star_center = star_pos(effect)
	var star_state: String = effect["state"]
	var charge_progress = 0.0
	if star_state == "charge":
		charge_progress = clampf(effect["state_time"] / STAR_CHARGE, 0.0, 1.0)
	elif star_state == "fire" or star_state == "leave":
		charge_progress = 1.0
	var star_radius = 44.0 * (1.0 + 0.4*charge_progress) * (1.0 + 0.06 * sin(elapsed_time * (8.0 + 20.0*charge_progress)))
	var star_origin = Vector2(effect["star_x"], STAR_Y)

	if star_state == "charge":
		var aim_locked: bool = effect["locked"]
		var aim_point: Vector2 = effect["aim"]
		var aim_alpha = 1.0 if aim_locked else 0.35
		var reticle_radius = 46.0 + (6.0 * sin(elapsed_time * 22.0) if aim_locked else 0.0)
		canvas.draw_arc(aim_point, reticle_radius, 0.0, TAU, 28, Color(rage_red, aim_alpha), 5.0 if aim_locked else 3.0, true)
		canvas.draw_arc(aim_point, reticle_radius * 0.5, 0.0, TAU, 20, Color(rage_red, aim_alpha), 3.0, true)
		for loop_index in 4:
			var tick_direction = Vector2.from_angle(loop_index * PI / 2.0)
			canvas.draw_line(aim_point + tick_direction * reticle_radius * 0.7, aim_point + tick_direction * reticle_radius * 1.45, Color(INK, aim_alpha), 4.0, true)
		if aim_locked:
			label_at(canvas, "RUN!", aim_point + Vector2(0.0, -78.0) + boil_wobble(3) * 3.0, 34, rage_red)
		var aim_direction = (aim_point - star_origin).normalized()
		var aim_distance = star_origin.distance_to(aim_point)
		var dash_start = 0.0
		while dash_start < aim_distance:
			canvas.draw_line(star_origin + aim_direction * dash_start, star_origin + aim_direction * minf(dash_start + 16.0, aim_distance), Color(rage_red, aim_alpha * 0.8), 3.0, true)
			dash_start += 32.0

	if star_state == "charge":
		for loop_index in 12:
			var suction_angle = loop_index * TAU / 12.0 + elapsed_time * 1.5
			var suction_distance = lerpf(260.0, 70.0, fposmod(elapsed_time * 1.6 + loop_index * 0.37, 1.0))
			canvas.draw_line(star_center + Vector2.from_angle(suction_angle) * suction_distance, star_center + Vector2.from_angle(suction_angle) * (suction_distance + 26.0), Color(rage_red, 0.4 + 0.5*charge_progress), 4.0, true)

	canvas.draw_circle(star_center, star_radius * (1.7 + 0.5*charge_progress), Color(rage_red, 0.12 + 0.12*charge_progress))
	var image_width = star_radius * 3.0
	var image_height = image_width * float(STAR_TEX.get_height()) / float(STAR_TEX.get_width())
	var shake_offset = boil_wobble(9) * (1.0 + 4.0 * charge_progress)
	canvas.draw_set_transform(star_center + shake_offset, boil_wobble(10).x * 0.04 * (1.0 + 2.0*charge_progress), Vector2.ONE)
	canvas.draw_texture_rect(STAR_TEX, Rect2(-image_width/2.0, -image_height/2.0, image_width, image_height), false)
	reset_transform(canvas)
	if star_state == "charge":
		canvas.draw_arc(star_center, star_radius * 1.55, -PI/2.0, -PI/2.0 + TAU*charge_progress, 40, INK, 11.0, true)
		canvas.draw_arc(star_center, star_radius * 1.55, -PI/2.0, -PI/2.0 + TAU*charge_progress, 40, rage_red, 6.0, true)

	if star_state == "fire":
		var beam_progress: float = clampf(effect["state_time"] / STAR_BEAM, 0.0, 1.0)
		var beam_fade = 1.0 if beam_progress < 0.6 else 1.0 - (beam_progress - 0.6) / 0.4
		var aim_direction = star_dir(effect)
		var side_vector = Vector2(-aim_direction.y, aim_direction.x)
		var points = PackedVector2Array()
		for segment_index in 25:
			var beam_distance = 2000.0 * segment_index / 24.0
			var jag_offset: float = boil_wobble(segment_index + 40).x * 7.0 if segment_index > 0 else 0.0
			points.append(star_origin + aim_direction * beam_distance + side_vector * jag_offset)
		canvas.draw_polyline(points, INK, 52.0 * beam_fade, true)
		canvas.draw_polyline(points, rage_red, 40.0 * beam_fade, true)
		canvas.draw_polyline(points, Color(1.0, 0.75, 0.75), 18.0 * beam_fade, true)
		canvas.draw_polyline(points, Color.WHITE, 7.0 * beam_fade, true)
		var target_point: Vector2 = effect["aim"]
		canvas.draw_circle(target_point, 52.0 * beam_fade, Color(rage_red, 0.9))
		canvas.draw_circle(target_point, 26.0 * beam_fade, Color.WHITE)


func paint_stretch(canvas: CanvasItem, effect: Dictionary) -> void:
	var player: Player = players[effect["player_index"]]
	var direction: Vector2 = effect["direction"]
	var shoulder_position = shoulder(player)
	var arm_end: Vector2
	if effect["state"] == "pull" or effect["state"] == "stick":
		arm_end = effect["anchor"]
	else:
		arm_end = shoulder_position + direction * float(effect["arm_length"])
	var arm_distance = shoulder_position.distance_to(arm_end)
	if arm_distance < 6.0:
		return
	var skin_color = Color(1.0, 0.8, 0.64)
	var edge_color = Color(0.62, 0.38, 0.28)
	var side_vector = Vector2(-direction.y, direction.x)
	var wave_amplitude = 4.0 if (effect["state"] == "reach" or effect["state"] == "retract") else 1.5
	var points = PackedVector2Array()
	var segment_count = 22
	for loop_index in segment_count + 1:
		var segment_fraction = float(loop_index) / float(segment_count)
		var wave_offset = sin(segment_fraction * 9.0 + elapsed_time * 14.0) * wave_amplitude * sin(segment_fraction * PI) + boil_wobble(loop_index + 120).y * 1.2
		points.append(shoulder_position.lerp(arm_end, segment_fraction) + side_vector * wave_offset)
	canvas.draw_polyline(points, edge_color, 15.0, true)
	canvas.draw_polyline(points, skin_color, 10.5, true)
	var fist_position: Vector2 = points[points.size() - 1]
	canvas.draw_circle(fist_position, 17.0, edge_color)
	canvas.draw_circle(fist_position, 14.5, skin_color)
	for loop_index in 3:
		var knuckle_position = fist_position + direction * 7.0 + side_vector * (loop_index - 1) * 7.0
		canvas.draw_line(knuckle_position, knuckle_position + direction * 5.0, edge_color, 2.5, true)
	if effect["state"] == "reach":
		for loop_index in 4:
			var speed_line_wobble = boil_wobble(loop_index + 200)
			var speed_line_start = shoulder_position + direction * (arm_distance * (0.25 + 0.2 * loop_index)) + side_vector * (14.0 + 8.0 * absf(speed_line_wobble.x)) * (1.0 if loop_index % 2 == 0 else -1.0)
			canvas.draw_line(speed_line_start, speed_line_start - direction * (30.0 + 20.0 * absf(speed_line_wobble.y)), Color(INK, 0.6), 3.5, true)


func paint_pipes(canvas: CanvasItem, effect: Dictionary) -> void:
	var player: Player = players[effect["player_index"]]
	var pipes_active: bool = effect["state"] == "up" and effect["warp"] == null and effect["cooldown"] <= 0.0
	for loop_index in 2:
		var is_near_pipe: bool = pipes_active and absf(player.global_position.x - PIPE_X[loop_index]) < PIPE_ZONE
		draw_pipe(canvas, PIPE_X[loop_index], effect["rise"], pipes_active, is_near_pipe, 700 + loop_index * 40)
	if effect["warp"] != null and effect["warp"]["state"] in ["travel", "rise"]:
		var exit_x: float = PIPE_X[effect["warp"]["to_pipe"]]
		for loop_index in 4:
			var angle = elapsed_time * 6.0 + loop_index * TAU / 4.0
			var sparkle_position = Vector2(exit_x + cos(angle) * 34.0, FLOOR_Y - PIPE_H - 30.0 - 26.0 * (0.5 + 0.5 * sin(angle)))
			draw_doodle_polygon(canvas, star_points(sparkle_position, 11.0, 5.0, angle), Color(1.0, 0.85, 0.22), 3.0, 800 + loop_index*9, 1.0)


func draw_pipe(canvas: CanvasItem, pipe_center_x: float, grow_progress: float, show_arrow: bool, show_hint: bool, wobble_seed: int) -> void:
	var grow_eased = ease_out_back(clampf(grow_progress, 0.0, 1.0))
	if grow_eased < 0.04: return
	var height = PIPE_H
	canvas.draw_set_transform(Vector2(pipe_center_x, FLOOR_Y), 0.0, Vector2(1.0, grow_eased))
	var pipe_green = Color(0.2, 0.78, 0.3)
	var pipe_dark = Color(0.1, 0.52, 0.22)
	var pipe_light = Color(0.65, 1.0, 0.62)
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(-36.0, -height + 26.0), Vector2(36.0, -height + 26.0), Vector2(36.0, 0.0), Vector2(-36.0, 0.0)]), pipe_green, 5.0, wobble_seed)
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(-28.0, -height + 38.0), Vector2(-17.0, -height + 38.0), Vector2(-17.0, -8.0), Vector2(-28.0, -8.0)]), pipe_light, 0.0, wobble_seed + 5, 1.0, false)
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(18.0, -height + 38.0), Vector2(32.0, -height + 38.0), Vector2(32.0, -8.0), Vector2(18.0, -8.0)]), pipe_dark, 0.0, wobble_seed + 9, 1.0, false)
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(-50.0, -height), Vector2(50.0, -height), Vector2(50.0, -height + 32.0), Vector2(-50.0, -height + 32.0)]), pipe_green, 5.0, wobble_seed + 13)
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(-42.0, -height + 8.0), Vector2(-31.0, -height + 8.0), Vector2(-31.0, -height + 25.0), Vector2(-42.0, -height + 25.0)]), pipe_light, 0.0, wobble_seed + 17, 1.0, false)
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(33.0, -height + 8.0), Vector2(44.0, -height + 8.0), Vector2(44.0, -height + 25.0), Vector2(33.0, -height + 25.0)]), pipe_dark, 0.0, wobble_seed + 21, 1.0, false)
	draw_doodle_polygon(canvas, ellipse_points(Vector2(0.0, -height + 1.0), 38.0, 8.0, 14), Color(0.07, 0.2, 0.12), 3.5, wobble_seed + 25, 1.2)
	canvas.draw_set_transform(Vector2(pipe_center_x, FLOOR_Y), 0.0, Vector2.ONE)
	if show_arrow and grow_progress >= 1.0:
		var arrow_bob = sin(elapsed_time * 7.0) * 7.0
		var arrow_y = -height - 34.0 + arrow_bob
		draw_doodle_polygon(canvas, PackedVector2Array([Vector2(-6.0, arrow_y - 14.0), Vector2(6.0, arrow_y - 14.0), Vector2(6.0, arrow_y), Vector2(16.0, arrow_y),
				Vector2(0.0, arrow_y + 20.0), Vector2(-16.0, arrow_y), Vector2(-6.0, arrow_y)]), Color(1.0, 0.85, 0.22), 4.0, wobble_seed + 30, 1.2)
		if show_hint:
			label_at(canvas, "JUMP!", Vector2(0.0, arrow_y - 30.0), 34, Color(1, 1, 1))
	reset_transform(canvas)


func paint_flood(canvas: CanvasItem, effect: Dictionary) -> void:
	var water_surface_y = lerpf(SCREEN.y + 20.0, -30.0, effect["water_level_eased"])
	var segment_count = 44
	var surface_points = PackedVector2Array()
	for loop_index in segment_count + 1:
		var surface_x = -60.0 + (SCREEN.x + 120.0) * loop_index / segment_count
		surface_points.append(Vector2(surface_x, water_surface_y + sin(surface_x * 0.02 + elapsed_time * 3.0) * 9.0 + boil_wobble(loop_index).y * 2.5))
	var water_body = surface_points.duplicate()
	water_body.append(Vector2(SCREEN.x + 60.0, SCREEN.y + 100.0))
	water_body.append(Vector2(-60.0, SCREEN.y + 100.0))
	canvas.draw_colored_polygon(water_body, Color(0.3, 0.68, 1.0, 0.3))
	var highlight_band = PackedVector2Array()
	for surface_point in surface_points:
		highlight_band.append(surface_point + Vector2(0.0, 14.0))
	canvas.draw_polyline(highlight_band, Color(0.8, 0.93, 1.0, 0.8), 6.0, true)
	canvas.draw_polyline(surface_points, INK, 5.0, true)
	for squiggle_row in 4:
		var squiggle_y = water_surface_y + 70.0 + squiggle_row * 80.0
		if squiggle_y > SCREEN.y + 20.0:
			break
		for column in 6:
			var squiggle_start_x = column * 230.0 + (squiggle_row % 2) * 110.0 - 40.0
			var squiggle_points = PackedVector2Array()
			for squiggle_index in 8:
				squiggle_points.append(Vector2(squiggle_start_x + squiggle_index * 11.0, squiggle_y + sin(squiggle_index * 1.1 + float(boil_tick) * 0.9) * 5.0) + boil_wobble(squiggle_row*9 + column*3 + squiggle_index) * 1.2)
			canvas.draw_polyline(squiggle_points, Color(INK, 0.45), 3.0, true)
	for fish in effect["fish"]:
		if fish["y"] > water_surface_y + 20.0:
			draw_fish(canvas, fish)
	for bubble in effect["bubbles"]:
		var bubble_position = Vector2(bubble["x"] + sin(elapsed_time * 3.0 + bubble["phase"]) * 5.0, bubble["y"])
		canvas.draw_circle(bubble_position, bubble["radius"], Color(1, 1, 1, 0.35))
		canvas.draw_arc(bubble_position, bubble["radius"], 0.0, TAU, 14, INK, 2.5, true)
		canvas.draw_arc(bubble_position, bubble["radius"] * 0.55, PI * 1.1, PI * 1.6, 5, Color(1, 1, 1, 0.9), 2.0, true)


func draw_fish(canvas: CanvasItem, fish: Dictionary) -> void:
	var fish_position = Vector2(fish["x"], fish["y"] + sin(elapsed_time * 2.0 + fish["phase"]) * 10.0)
	var tail_flap = sin(elapsed_time * 9.0 + fish["phase"]) * 6.0
	canvas.draw_set_transform(fish_position, 0.0, Vector2(fish["direction"], 1.0))
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(-22.0, 0.0), Vector2(-52.0, -17.0 + tail_flap), Vector2(-52.0, 17.0 + tail_flap)]), fish["color"], 4.0, 900, 1.5)
	draw_doodle_polygon(canvas, ellipse_points(Vector2.ZERO, 30.0, 18.0, 14), fish["color"], 4.5, 910, 1.5)
	draw_doodle_polygon(canvas, PackedVector2Array([Vector2(-6.0, -16.0), Vector2(8.0, -30.0), Vector2(14.0, -15.0)]), fish["color"], 3.5, 930, 1.2)
	canvas.draw_circle(Vector2(15.0, -4.0), 5.0, Color.WHITE)
	canvas.draw_circle(Vector2(16.5, -4.0), 2.4, INK)
	canvas.draw_arc(Vector2(20.0, 4.0), 6.0, 0.2, PI * 0.6, 5, INK, 2.5, true)
	reset_transform(canvas)

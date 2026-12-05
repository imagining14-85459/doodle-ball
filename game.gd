extends Node2D
const WIN_SCORE := 21
const THREE_POINT_DISTANCE := 380.0
const STEAL_CHANCE := 0.4
const BLOCK_STUN := 0.5
const ANKLE_STUN := 1.0
const CpuBrain := preload("res://scripts/cpu_brain.gd")
const PaperOverlay := preload("res://scripts/paper_overlay.gd")
const GraphPen := preload("res://scripts/graph_pen.gd")
const InkHazards := preload("res://scripts/ink_hazards.gd")
@onready var first_player: Player = $Player1
@onready var second_player: Player = $Player2
@onready var ball = $Ball
@onready var left_rim: Marker2D = $LeftHoop/RimCenter
@onready var right_rim: Marker2D = $RightHoop/RimCenter
@onready var score_label: Label = $UI/ScoreLabel
@onready var message_label: Label = $UI/MessageLabel
@onready var win_panel: Panel = $UI/WinPanel
@onready var win_label: Label = $UI/WinPanel/WinLabel
var first_player_score := 0
var second_player_score := 0
var waiting := false
var possession_wait_time := 0.0
var next_player: Player
var message_time_left := 0.0
var abilities: Abilities
var graph_pen = null
var shake_camera := Camera2D.new()
var shake_trauma := 0.0
var zoom_tween: Tween
func _ready() -> void:
	first_player.set_skin(Global.p1_skin)
	second_player.set_skin(Global.p2_skin)
	first_player.rim_x = (right_rim if first_player.attack_dir == 1 else left_rim).global_position.x
	second_player.rim_x = (right_rim if second_player.attack_dir == 1 else left_rim).global_position.x
	ball.hit_hoop.connect(_on_ball_hit_hoop)
	win_panel.hide()
	update_score()
	start_possession(first_player)
	$UI/HintLabel.text = "first to %d   |   Esc = menu" % WIN_SCORE
	abilities = Abilities.new()
	abilities.game = self
	add_child(abilities)
	abilities.setup(first_player, second_player, $UI)
	Sfx.reset_power()
	if Global.vs_cpu:
		var brain := CpuBrain.new()
		brain.controlled_player = second_player
		brain.opponent_player = first_player
		brain.ball = ball
		brain.game = self
		brain.own_hoop_rim = left_rim
		add_child(brain)
		second_player.brain = brain
		update_score()
	shake_camera.position = Vector2(640, 360)
	add_child(shake_camera)
	first_player.landed.connect(_on_player_landed)
	second_player.landed.connect(_on_player_landed)
	setup_court_mode()
	move_child(abilities, first_player.get_index())
func setup_court_mode() -> void:
	if Global.court_mode == "regular":
		return
	var paper_overlay := PaperOverlay.new()
	paper_overlay.mode = Global.court_mode
	add_child(paper_overlay)
	move_child(paper_overlay, $Court.get_index() + 1)
	if Global.court_mode == "graph":
		graph_pen = GraphPen.new()
		graph_pen.game = self
		add_child(graph_pen)
		move_child(graph_pen, paper_overlay.get_index() + 1)
	elif Global.court_mode == "notebook":
		var ink_hazards := InkHazards.new()
		ink_hazards.game = self
		add_child(ink_hazards)
		move_child(ink_hazards, paper_overlay.get_index() + 1)
		ink_hazards.start()
func _exit_tree() -> void:
	Engine.time_scale = 1.0
func shake(amount: float) -> void:
	shake_trauma = minf(shake_trauma + amount, 1.0)
func update_camera(delta: float) -> void:
	shake_trauma = maxf(shake_trauma - delta * 1.8, 0.0)
	var shake_strength := shake_trauma * shake_trauma
	shake_camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 28.0 * shake_strength
	shake_camera.rotation = randf_range(-1.0, 1.0) * 0.02 * shake_strength
func punch_zoom(amount: float) -> void:
	shake_camera.zoom = Vector2.ONE * (1.0 + amount)
	if zoom_tween:
		zoom_tween.kill()
	zoom_tween = create_tween()
	zoom_tween.tween_property(shake_camera, "zoom", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
func hit_stop(duration: float) -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
func burst(burst_position: Vector2, particle_count := 14, burst_speed := 260.0, burst_color := Color.BLACK, burst_spread := 180.0) -> void:
	var particles := CPUParticles2D.new()
	particles.position = burst_position
	particles.one_shot = true
	particles.amount = particle_count
	particles.lifetime = 0.5
	particles.explosiveness = 1.0
	particles.direction = Vector2(0, -1)
	particles.spread = burst_spread
	particles.initial_velocity_min = burst_speed * 0.4
	particles.initial_velocity_max = burst_speed
	particles.gravity = Vector2(0, 900)
	particles.scale_amount_min = 3.0
	particles.scale_amount_max = 7.0
	particles.color = burst_color
	particles.emitting = true
	add_child(particles)
	get_tree().create_timer(1.0).timeout.connect(particles.queue_free)
func pop_score() -> void:
	score_label.pivot_offset = score_label.size / 2.0
	score_label.scale = Vector2(1.35, 1.35)
	create_tween().tween_property(score_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
func _on_player_landed(player: Player, impact: float) -> void:
	burst(player.global_position + Vector2(0, 85), int(remap(impact, 300.0, 1000.0, 5.0, 12.0)), 160.0, Color(0.25, 0.25, 0.25), 60.0)
	shake(clampf(remap(impact, 300.0, 1000.0, 0.0, 0.12), 0.0, 0.12))
func _process(delta: float) -> void:
	update_camera(delta)
	message_time_left -= delta
	message_label.visible = message_time_left > 0.0
	if waiting and possession_wait_time > 0.0:
		possession_wait_time -= delta
		if possession_wait_time <= 0.0:
			start_possession(next_player)
func _physics_process(_delta: float) -> void:
	if waiting or ball.holder != null:
		return
	if ball.in_flight:
		check_blocks()
	else:
		check_pickups()
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://scenes/menu.tscn")
func start_possession(player: Player) -> void:
	var other_player := second_player if player == first_player else first_player
	player.global_position = Vector2(640 - player.attack_dir * 120, 520)
	other_player.global_position = Vector2(640 + player.attack_dir * 90, 520)
	for each_player in [first_player, second_player]:
		each_player.velocity = Vector2.ZERO
		each_player.stun_time = 0.0
		each_player.end_spin()
		each_player.facing = each_player.attack_dir
	give_ball(player)
	waiting = false
func give_ball(player: Player) -> void:
	var other_player := second_player if player == first_player else first_player
	other_player.has_ball = false
	other_player.charging = false
	player.has_ball = true
	ball.hold(player)
func near_ball(player: Player) -> bool:
	var ball_offset: Vector2 = ball.global_position - player.global_position
	var reach_scale: float = player.size_mult
	return absf(ball_offset.x) < 50.0 * reach_scale and ball_offset.y > -110.0 * reach_scale and ball_offset.y < 95.0
func check_pickups() -> void:
	for player in [first_player, second_player]:
		if player.stun_time <= 0.0 and not player.frozen and near_ball(player):
			give_ball(player)
			return
func check_blocks() -> void:
	if ball.linear_velocity.y >= 0.0:
		return
	if ball.shooter != null and ball.shooter.size_mult > 1.5:
		return
	for player in [first_player, second_player]:
		var can_reach: bool = not player.is_on_floor() or player.size_mult > 1.5
		if player != ball.shooter and can_reach and not player.frozen and near_ball(player):
			abilities.add_charge(player, Abilities.CHARGE_BLOCK)
			ball.linear_velocity = Vector2(-ball.shooter.attack_dir * 300.0, 100.0)
			ball.in_flight = false
			ball.shooter.stun(BLOCK_STUN)
			show_message("BLOCKED!")
			Sfx.play("block")
			shake(0.45)
			hit_stop(0.07)
			burst(ball.global_position, 16, 340.0)
			return
func _on_player_shoot(player: Player, shot_charge: float) -> void:
	if ball.holder != player:
		return
	var target_rim := right_rim if player.attack_dir == 1 else left_rim
	var target_position := target_rim.global_position + Vector2(0, -8)
	var green_zone := player.green_range()
	var landed_in_green := shot_charge >= green_zone.x and shot_charge <= green_zone.y
	if not landed_in_green:
		var shot_too_early := shot_charge < green_zone.x
		var distance_off_green := (green_zone.x - shot_charge) if shot_too_early else (shot_charge - green_zone.y)
		var miss_spread := 1.0 + distance_off_green * 2.0
		if shot_too_early:
			target_position.x -= player.attack_dir * randf_range(48.0, 64.0) * miss_spread
		else:
			target_position.x += player.attack_dir * randf_range(60.0, 90.0) * miss_spread
	var target_offset: Vector2 = target_position - ball.global_position
	var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity") * ball.gravity_scale
	var flight_time := clampf(0.7 + absf(target_offset.x) / 1500.0, 0.75, 1.35)
	var shot_velocity := Vector2(target_offset.x / flight_time, (target_offset.y - 0.5 * gravity * flight_time * flight_time) / flight_time)
	player.has_ball = false
	ball.shooter = player
	ball.shot_distance = absf(player.global_position.x - target_rim.global_position.x)
	ball.miss_pending = not landed_in_green
	ball.throw(shot_velocity)
	if graph_pen:
		graph_pen.trace_shot(player, ball.global_position, shot_velocity, gravity)
	Sfx.play("shoot", randf_range(0.95, 1.05), -4.0)
	if landed_in_green:
		Sfx.play("ding", 1.5, -10.0)
	else:
		show_message("OFF THE GREEN!")
func _on_ball_hit_hoop() -> void:
	var rebound_direction: int = ball.shooter.attack_dir if ball.shooter != null else 1
	ball.rimmed_out = true
	ball.set_deferred("linear_velocity", Vector2(-rebound_direction * randf_range(280.0, 380.0), -randf_range(260.0, 380.0)))
func _on_player_steal(player: Player) -> void:
	Sfx.play("whiff", randf_range(0.9, 1.1), -4.0)
	var other_player := second_player if player == first_player else first_player
	player.facing = 1 if other_player.global_position.x > player.global_position.x else -1
	if ball.holder != other_player or player.stun_time > 0.0 or waiting or abilities.is_warping(other_player) or (other_player.frozen and not abilities.is_time_stopper(player)):
		return
	if player.global_position.distance_to(other_player.global_position) > 80.0:
		return
	if other_player.spin_time > 0.0 and not abilities.is_time_stopper(player):
		player.stun(ANKLE_STUN)
		show_message("ANKLES BROKEN!")
		abilities.add_charge(other_player, Abilities.CHARGE_ANKLES)
		Sfx.play("ankle")
		shake(0.5)
		player.warp_flash(ANKLE_STUN)
		return
	if abilities.is_time_stopper(player) or randf() < STEAL_CHANCE:
		give_ball(player)
		abilities.add_charge(player, Abilities.CHARGE_STEAL)
		show_message("STOLEN!")
		Sfx.play("steal")
		shake(0.3)
		burst(ball.global_position, 12, 300.0)
func name_of(player: Player) -> String:
	if Global.vs_cpu and player == second_player:
		return "CPU"
	return "P%d" % player.player_number
func index_of(player: Player) -> int:
	return 0 if player == first_player else 1
func _on_left_score_zone_body_entered(body: Node) -> void:
	if body == ball:
		try_score(second_player)
func _on_right_score_zone_body_entered(body: Node) -> void:
	if body == ball:
		try_score(first_player)
func try_score(scorer: Player) -> void:
	if waiting or ball.linear_velocity.y <= 0.0 or ball.rimmed_out:
		return
	var points_scored := 2
	if ball.shooter == scorer and ball.shot_distance > THREE_POINT_DISTANCE:
		points_scored = 3
	if scorer == first_player:
		first_player_score += points_scored
	else:
		second_player_score += points_scored
	update_score()
	abilities.add_charge(scorer, Abilities.CHARGE_BUCKET)
	abilities.end_all()
	show_message("+%d!" % points_scored)
	var scoring_rim_position: Vector2 = (right_rim if scorer == first_player else left_rim).global_position
	Sfx.play("swish")
	Sfx.play("ding", 1.0, -8.0)
	Sfx.play("cheer_big" if points_scored == 3 else "cheer", 1.0, -6.0)
	shake(0.25 if points_scored == 2 else 0.5)
	punch_zoom(0.03 if points_scored == 2 else 0.06)
	burst(scoring_rim_position, 18 if points_scored == 2 else 34, 380.0)
	pop_score()
	waiting = true
	if first_player_score >= WIN_SCORE or second_player_score >= WIN_SCORE:
		win_label.text = "%s WINS!" % ("CPU" if name_of(scorer) == "CPU" else "PLAYER %d" % scorer.player_number)
		win_panel.show()
		Sfx.play("win")
	else:
		next_player = second_player if scorer == first_player else first_player
		possession_wait_time = 1.2
func update_score() -> void:
	score_label.text = "P1    %d  -  %d    %s" % [first_player_score, second_player_score, "CPU" if Global.vs_cpu else "P2"]
func show_message(text: String) -> void:
	message_label.text = text
	message_time_left = 1.2
	message_label.pivot_offset = message_label.size / 2.0
	message_label.scale = Vector2(1.6, 1.6)
	message_label.rotation = randf_range(-0.06, 0.06)
	create_tween().tween_property(message_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
func _on_play_again_button_pressed() -> void:
	Sfx.play("click")
	get_tree().reload_current_scene()
func _on_menu_button_pressed() -> void:
	Sfx.play("click")
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

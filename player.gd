class_name Player
extends CharacterBody2D

signal shoot(player, shot_charge)
signal steal(player)
signal power(player)
signal landed(player, impact)
signal jumped(player)
@export var player_number := 1
@export var attack_dir := 1
@export var speed := 330.0
@export var jump_velocity := -800.0
@export var gravity := 1900.0

const CHARGE_TIME := 0.6
const GREEN_CENTER := 0.81
const SLIP_ACCEL := 450.0
const SPIN_TIME := 0.45
const SPIN_SPEED := 520.0
const SPIN_COOLDOWN := 2.0
const STEAL_ANIM_TIME := 0.25
const STEAL_LUNGE_SPEED := 420.0

var slippery := false
var rim_x := 0.0
var has_ball := false
var facing := 1
var charging := false
var shot_charge := 0.0
var shot_charge_direction := 1.0
var stun_time := 0.0
var spin_time := 0.0
var spin_cooldown := 0.0
var spin_dir := 1
var steal_cooldown := 0.0
var steal_anim := 0.0
var animation_time := 0.0
var speed_boost := 1.0
var jump_mult := 1.0
var green_mult := 1.0
var shoot_locked := false
var size_mult := 1.0
var frozen := false
var foot_offset := 85.0
var squash_scale := Vector2.ONE
var squash_scale_tween: Tween
var lying_down_amount := 0.0
var was_on_floor := false
var last_dribble_index := -1
var last_step_index := -1
var brain: Node = null

var idle_texture: Texture2D
var walk_texture: Texture2D
var reach_texture: Texture2D

@onready var sprite: Sprite2D = $Sprite2D
@onready var shot_meter: Node2D = $Meter
@onready var shot_meter_fill: ColorRect = $Meter/Fill
@onready var sweet_spot: ColorRect = $Meter/SweetSpot
@onready var name_label: Label = $NameLabel
@onready var dizzy_label: Label = $DizzyLabel
@onready var body_shape: CollisionShape2D = $CollisionShape2D
var last_applied_size := 1.0


func _ready() -> void:
	name_label.text = "P%d" % player_number
	facing = attack_dir
	var warp_material := ShaderMaterial.new()
	warp_material.shader = load("res://shaders/doodle_warp.gdshader")
	sprite.material = warp_material

static func green_width(dist: float) -> float:
	if dist <= 120.0:
		return 0.32
	if dist <= 380.0:
		return remap(dist, 120.0, 380.0, 0.32, 0.18)
	if dist <= 700.0:
		return remap(dist, 380.0, 700.0, 0.18, 0.09)
	return remap(minf(dist, 1100.0), 700.0, 1100.0, 0.09, 0.04)


# green zone on the 0..1 shot meter for where the player is standing now
func green_range() -> Vector2:
	var half_green_width := minf(green_width(absf(global_position.x - rim_x)) * green_mult, 0.7) * 0.5
	return Vector2(maxf(GREEN_CENTER - half_green_width, 0.0), minf(GREEN_CENTER + half_green_width, 1.0))


func set_skin(skin: String) -> void:
	idle_texture = load(Global.skin_path(skin, "idle"))
	walk_texture = load(Global.skin_path(skin, "walk"))
	reach_texture = load(Global.skin_path(skin, "reach"))
	var used_pixel_rect := idle_texture.get_image().get_used_rect()
	foot_offset = (used_pixel_rect.end.y - idle_texture.get_height() / 2.0) * 0.28


func action(action_name: String) -> String:
	return "p%d_%s" % [player_number, action_name]


func ctrl_axis() -> float:
	if brain:
		return brain.move_axis
	return Input.get_axis(action("left"), action("right"))


func ctrl_pressed(action_name: String) -> bool:
	if brain:
		return brain.pressed(action_name)
	return Input.is_action_pressed(action(action_name))


func ctrl_just_pressed(action_name: String) -> bool:
	if brain:
		return brain.just_pressed(action_name)
	return Input.is_action_just_pressed(action(action_name))


func ctrl_just_released(action_name: String) -> bool:
	if brain:
		return brain.just_released(action_name)
	return Input.is_action_just_released(action(action_name))


func _physics_process(delta: float) -> void:
	if not frozen:
		animation_time += delta
	spin_cooldown -= delta
	steal_cooldown -= delta
	steal_anim -= delta

	if not is_equal_approx(size_mult, last_applied_size):
		last_applied_size = size_mult
		body_shape.scale = Vector2.ONE * size_mult
		body_shape.position.y = 85.0 * (1.0 - size_mult)

	if frozen:
		velocity = Vector2.ZERO
		update_look()
		return

	if stun_time > 0.0:
		stun_time -= delta
		velocity.x = 0.0
		if stun_time <= 0.0:
			pop(Vector2(0.6, 1.5))
			Sfx.play("snap")
	elif spin_time > 0.0:
		spin_time -= delta
		velocity.x = spin_dir * SPIN_SPEED
		if spin_time <= 0.0:
			end_spin()
	else:
		read_controls(delta)

	if not is_on_floor():
		velocity.y += gravity * delta
	var vertical_speed_before_move := velocity.y
	move_and_slide()
	var is_on_floor_now := is_on_floor()
	if is_on_floor_now and not was_on_floor and vertical_speed_before_move > 300.0:
		pop(Vector2(1.3, 0.72))
		Sfx.play("land", randf_range(0.9, 1.1), clampf(remap(vertical_speed_before_move, 300.0, 1000.0, -12.0, 0.0), -12.0, 0.0))
		landed.emit(self, vertical_speed_before_move)
	was_on_floor = is_on_floor_now
	update_sounds()
	update_look()


func read_controls(delta: float) -> void:
	if brain:
		brain.update(delta)
	var move_direction := ctrl_axis()
	var current_top_speed := speed * speed_boost
	if has_ball:
		current_top_speed *= 0.8
	if slippery and is_on_floor():
		velocity.x = move_toward(velocity.x, move_direction * current_top_speed, SLIP_ACCEL * delta)
	else:
		velocity.x = move_direction * current_top_speed
	if move_direction != 0 and not charging:
		facing = 1 if move_direction > 0 else -1
	if steal_anim > 0.0:
		velocity.x = facing * STEAL_LUNGE_SPEED

	if ctrl_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity * jump_mult
		pop(Vector2(0.78, 1.28))
		Sfx.play("jump", randf_range(0.95, 1.05), -6.0)
		jumped.emit(self)

	if ctrl_just_pressed("spin") and has_ball and is_on_floor() and not charging and spin_cooldown <= 0.0:
		start_spin(move_direction)
	if shoot_locked and charging:
		charging = false
	if has_ball:
		if ctrl_pressed("shoot") and not charging and not shoot_locked:
			charging = true
			shot_charge = 0.0
			shot_charge_direction = 1.0
			facing = attack_dir
		if charging:
			shot_charge += shot_charge_direction * delta / CHARGE_TIME
			if shot_charge >= 1.0:
				shot_charge = 1.0
				shot_charge_direction = -1.0
			elif shot_charge <= 0.0:
				shot_charge = 0.0
				shot_charge_direction = 1.0
			if ctrl_just_released("shoot"):
				charging = false
				shoot.emit(self, shot_charge)

	if ctrl_just_pressed("power"):
		power.emit(self)

	if ctrl_just_pressed("steal") and not has_ball and steal_cooldown <= 0.0:
		steal_cooldown = 0.5
		steal_anim = STEAL_ANIM_TIME
		steal.emit(self)


func start_spin(move_direction: float) -> void:
	spin_time = SPIN_TIME
	spin_cooldown = SPIN_COOLDOWN
	pop(Vector2(1.2, 0.85))
	Sfx.play("spin")
	spin_dir = facing if move_direction == 0 else int(signf(move_direction))
	set_collision_layer_value(2, false)
	set_collision_mask_value(2, false)


func end_spin() -> void:
	spin_time = 0.0
	set_collision_layer_value(2, true)
	set_collision_mask_value(2, true)


func pop(new_squash_scale: Vector2) -> void:
	squash_scale = new_squash_scale
	if squash_scale_tween:
		squash_scale_tween.kill()
	squash_scale_tween = create_tween()
	squash_scale_tween.tween_property(self, "squash_scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func warp_flash(seconds: float) -> void:
	var warp_material := sprite.material as ShaderMaterial
	if warp_material == null:
		return
	var warp_tween := create_tween()
	warp_tween.tween_method(func(warp_amount: float): warp_material.set_shader_parameter("warp", warp_amount), 1.0, 0.0, seconds)


func update_sounds() -> void:
	if not is_on_floor() or stun_time > 0.0 or spin_time > 0.0:
		return
	if has_ball and not charging:
		var dribble_index := int(animation_time * 9.0 / PI)
		if dribble_index != last_dribble_index:
			last_dribble_index = dribble_index
			Sfx.play("dribble", randf_range(0.92, 1.08), -8.0)
	if absf(velocity.x) > 10.0:
		var step_index := int(animation_time * 7.0)
		if step_index != last_step_index:
			last_step_index = step_index
			Sfx.play("step", randf_range(0.85, 1.15), -10.0)


func stun(seconds: float) -> void:
	stun_time = seconds
	charging = false
	steal_anim = 0.0
	if spin_time > 0.0:
		end_spin()

func hand_position() -> Vector2:
	var size_scale := size_mult
	if spin_time > 0.0:
		var spin_angle := spin_time * 28.0
		return global_position + Vector2(cos(spin_angle) * 45.0, 10.0) * size_scale
	if charging:
		return global_position + Vector2(0, -105) * size_scale
	if not is_on_floor():
		return global_position + Vector2(facing * 45, 0) * size_scale
	var dribble_bounce := absf(sin(animation_time * 9.0))
	return global_position + Vector2(facing * 48, lerpf(68.0, 0.0, dribble_bounce)) * size_scale

func update_look() -> void:
	var extra_height := (size_mult - 1.0) * 176.0
	shot_meter.position = Vector2(-32.0, -135.0 - extra_height)
	name_label.position = Vector2(-80.0, -122.0 - extra_height)
	shot_meter.visible = charging
	shot_meter_fill.size.x = 64.0 * shot_charge
	if charging:
		var green_zone := green_range()
		sweet_spot.offset_left = 64.0 * green_zone.x
		sweet_spot.offset_right = 64.0 * green_zone.y
	dizzy_label.visible = stun_time > 0.0
	lying_down_amount = move_toward(lying_down_amount, 1.0 if stun_time > 0.0 else 0.0, get_physics_process_delta_time() * (14.0 if stun_time > 0.0 else 6.0))
	sprite.rotation_degrees = -90.0 * facing * lying_down_amount
	sprite.position = Vector2(0.0, 37.0 * lying_down_amount)

	var base_sprite_scale := 0.28
	name_label.text = "CPU" if brain else "P%d" % player_number
	sprite.scale = Vector2(base_sprite_scale, base_sprite_scale) * squash_scale * size_mult
	if idle_texture:
		sprite.position.y += idle_texture.get_height() * base_sprite_scale * 0.5 * (1.0 - squash_scale.y) \
				+ foot_offset * squash_scale.y * (1.0 - size_mult)

	if stun_time > 0.0:
		sprite.texture = idle_texture
		return
	if spin_time > 0.0:
		sprite.texture = reach_texture
		sprite.flip_h = int(spin_time * 28.0) % 2 == 0
		return
	if steal_anim > 0.0:
		sprite.texture = reach_texture
		sprite.flip_h = facing < 0
		sprite.rotation_degrees = 15.0 * facing
		sprite.position.x = 10.0 * facing
		return

	sprite.flip_h = facing < 0
	if has_ball:
		sprite.texture = reach_texture
	elif not is_on_floor():
		sprite.texture = walk_texture
	elif absf(velocity.x) > 10.0:
		sprite.texture = walk_texture if int(animation_time * 7.0) % 2 == 0 else idle_texture
	else:
		sprite.texture = idle_texture

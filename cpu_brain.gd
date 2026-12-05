extends Node

const ACCURACY := 0.65
const REACTION := 0.18
const BLOCK_CHANCE := 0.25
const STEAL_TRY_CHANCE := 0.25
const STEAL_REACTION := 0.4
const DESPERATE_TIME := 2.5
const GUARD_GAP := 70.0
const FORCE_SHOOT_TIME := 2.0
const MIN_SHOOT_DISTANCE := 170.0

var controlled_player: Player
var opponent_player: Player
var ball
var game
var own_hoop_rim: Marker2D

var move_axis := 0.0
var held_buttons := {}
var previous_buttons := {}

var think_timer := 0.0
var in_range_time := 0.0
var steal_lockout := 0.0
var block_lockout := 0.0
var block_planned := false
var block_jump_at := 0.7
var opp_was_charging := false
var possession_time := 0.0
var shoot_distance := 300.0
var release_charge_target := 0.8


func pressed(action_name: String) -> bool:
	return held_buttons.get(action_name, false)


func just_pressed(action_name: String) -> bool:
	return held_buttons.get(action_name, false) and not previous_buttons.get(action_name, false)


func just_released(action_name: String) -> bool:
	return previous_buttons.get(action_name, false) and not held_buttons.get(action_name, false)


# called by the player once per physics frame, before it reads its controls
func update(delta: float) -> void:
	previous_buttons = held_buttons.duplicate()
	for button_name in ["jump", "spin", "steal", "power"]:
		held_buttons[button_name] = false

	if held_buttons.get("shoot", false) and previous_buttons.get("shoot", false) and not controlled_player.charging:
		held_buttons["shoot"] = false

	move_axis = 0.0
	if game.waiting:
		held_buttons["shoot"] = false
		return

	steal_lockout -= delta
	block_lockout -= delta
	if opponent_player.charging and not opp_was_charging:
		block_planned = randf() < BLOCK_CHANCE
		block_jump_at = randf_range(0.5, 0.95)
	opp_was_charging = opponent_player.charging

	think_timer -= delta
	var can_decide := think_timer <= 0.0
	if can_decide:
		think_timer = REACTION * randf_range(0.6, 1.4)

	use_ability(can_decide)

	if ball.holder == controlled_player:
		possession_time += delta
		offense(can_decide)
	else:
		possession_time = 0.0
		held_buttons["shoot"] = false
		if ball.holder == opponent_player:
			defense(can_decide)
		else:
			loose_ball()


func use_ability(can_decide: bool) -> void:
	var player_index: int = game.index_of(controlled_player)
	if not can_decide or not game.abilities.is_ready(player_index) or randf() > 0.4:
		return
	var horizontal_gap := absf(controlled_player.global_position.x - opponent_player.global_position.x)
	var should_use_ability := false
	match game.abilities.ability_id(player_index):
		"speed":
			should_use_ability = ball.holder == controlled_player
		"circus":
			should_use_ability = (ball.holder == controlled_player or ball.holder == opponent_player) and horizontal_gap < 300.0
		"pipes":
			should_use_ability = ball.holder == controlled_player and absf(controlled_player.global_position.x - own_hoop_rim.global_position.x) > 600.0
		"giant":
			should_use_ability = ball.holder == controlled_player or (ball.holder == opponent_player and opponent_player.charging)
		"flood":
			should_use_ability = ball.holder == opponent_player or ball.holder == controlled_player
		"star":
			should_use_ability = true
		"infinity":
			should_use_ability = (ball.holder == controlled_player and horizontal_gap < 400.0) or (ball.holder == opponent_player and horizontal_gap < 300.0)
		"double":
			should_use_ability = ball.holder == controlled_player or (ball.holder == opponent_player and horizontal_gap < 350.0)
		"stretch":
			var opponent_in_front: bool = signf(opponent_player.global_position.x - controlled_player.global_position.x) == float(controlled_player.facing)
			should_use_ability = (opponent_in_front and absf(opponent_player.global_position.y - controlled_player.global_position.y) < 80.0 and horizontal_gap < 700.0) or (ball.holder == controlled_player and absf(controlled_player.global_position.x - own_hoop_rim.global_position.x) > 650.0)
	if should_use_ability:
		held_buttons["power"] = true


func use_pipes() -> bool:
	var player_index: int = game.index_of(controlled_player)
	if not game.abilities.pipes_up(player_index) or ball.holder != controlled_player:
		return false
	var own_rim_x: float = own_hoop_rim.global_position.x
	if absf(controlled_player.global_position.x - own_rim_x) < 600.0:
		return false
	var target_pipe_x: float = game.abilities.pipe_far_from(own_rim_x)
	var distance_to_pipe_x: float = target_pipe_x - controlled_player.global_position.x
	if absf(distance_to_pipe_x) > 30.0:
		move_axis = clampf(distance_to_pipe_x / 30.0, -1.0, 1.0)
	elif controlled_player.is_on_floor():
		move_axis = 0.0
		held_buttons["jump"] = true
	return true


func offense(can_decide: bool) -> void:
	if controlled_player.charging:
		move_axis = 0.0
		held_buttons["shoot"] = not (controlled_player.shot_charge >= release_charge_target and controlled_player.shot_charge_direction > 0.0)
		return
	if absf(controlled_player.global_position.x - own_hoop_rim.global_position.x) < MIN_SHOOT_DISTANCE:
		move_axis = -float(controlled_player.attack_dir)
		return
	if possession_time > FORCE_SHOOT_TIME:
		move_axis = 0.0
		held_buttons["shoot"] = true
		plan_shot()
		return

	if use_pipes():
		return

	var attack_direction: int = controlled_player.attack_dir
	var own_rim_x: float = own_hoop_rim.global_position.x
	var distance_to_rim := absf(controlled_player.global_position.x - own_rim_x)
	var opponent_offset_x: float = opponent_player.global_position.x - controlled_player.global_position.x
	var guarded := absf(opponent_offset_x) < 110.0 and signf(opponent_offset_x) == float(attack_direction)

	if possession_time < 0.05:
		pick_shot_spot()

	if guarded and can_decide and controlled_player.is_on_floor() and controlled_player.spin_cooldown <= 0.0 and randf() < 0.7:
		held_buttons["spin"] = true
		move_axis = float(attack_direction)
		return

	if distance_to_rim > shoot_distance:
		move_axis = float(attack_direction)
		return

	if controlled_player.is_on_floor() and (not guarded or possession_time > DESPERATE_TIME):
		held_buttons["shoot"] = true
		plan_shot()
	elif guarded:
		move_axis = -float(attack_direction) if possession_time < 1.2 else 0.0


func pick_shot_spot() -> void:
	if randf() < 0.3:
		shoot_distance = randf_range(game.THREE_POINT_DISTANCE + 20.0, game.THREE_POINT_DISTANCE + 60.0)
	else:
		shoot_distance = randf_range(220.0, game.THREE_POINT_DISTANCE - 40.0)


func plan_shot() -> void:
	var green_zone := controlled_player.green_range()
	if randf() < ACCURACY:
		var lowest_release := green_zone.x + 0.01
		var highest_release := green_zone.y - 0.035
		release_charge_target = randf_range(lowest_release, highest_release) if highest_release > lowest_release else (green_zone.x + green_zone.y) / 2.0
	elif randf() < 0.5:
		release_charge_target = randf_range(maxf(0.3, green_zone.x - 0.3), green_zone.x - 0.04)
	else:
		release_charge_target = randf_range(minf(green_zone.y + 0.03, 0.97), 0.98)


func defense(can_decide: bool) -> void:
	var own_x := controlled_player.global_position.x
	var opponent_x := opponent_player.global_position.x
	var distance_to_opponent := controlled_player.global_position.distance_to(opponent_player.global_position)

	var is_in_front := signf(own_x - opponent_x) == float(opponent_player.attack_dir)
	var guard_target_x := opponent_x + opponent_player.attack_dir * GUARD_GAP if is_in_front else opponent_x
	var distance_to_target_x := guard_target_x - own_x
	if distance_to_opponent > 78.0 and absf(distance_to_target_x) > 12.0:
		move_axis = clampf(distance_to_target_x / 30.0, -1.0, 1.0)

	if distance_to_opponent <= 78.0:
		in_range_time += get_physics_process_delta_time()
	else:
		in_range_time = 0.0
	if can_decide and in_range_time > STEAL_REACTION and steal_lockout <= 0.0 \
			and controlled_player.steal_cooldown <= 0.0 and opponent_player.spin_time <= 0.0 and randf() < STEAL_TRY_CHANCE:
		held_buttons["steal"] = true
		steal_lockout = randf_range(1.0, 2.0)
		in_range_time = 0.0

	if block_planned and block_lockout <= 0.0 and controlled_player.is_on_floor() and opponent_player.charging \
			and opponent_player.shot_charge >= block_jump_at and absf(opponent_x - own_x) < 110.0:
		held_buttons["jump"] = true
		block_planned = false
		block_lockout = 3.0

func loose_ball() -> void:
	var own_x := controlled_player.global_position.x
	if ball.in_flight and ball.shooter != null:
		var shot_hoop_x: float = own_hoop_rim.global_position.x if ball.shooter.attack_dir == controlled_player.attack_dir \
				else game.right_rim.global_position.x if controlled_player.attack_dir == -1 else game.left_rim.global_position.x
		var rebound_target_x: float = shot_hoop_x - ball.shooter.attack_dir * 100.0
		var distance_to_rebound: float = rebound_target_x - own_x
		move_axis = clampf(distance_to_rebound / 40.0, -1.0, 1.0) if absf(distance_to_rebound) > 20.0 else 0.0
		return
	var ball_offset_x: float = ball.global_position.x - own_x
	if absf(ball_offset_x) > 20.0:
		move_axis = signf(ball_offset_x)
	if controlled_player.is_on_floor() and ball.global_position.y < controlled_player.global_position.y - 120.0 and absf(ball_offset_x) < 70.0:
		held_buttons["jump"] = true

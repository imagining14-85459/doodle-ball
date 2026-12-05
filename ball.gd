extends RigidBody2D

signal hit_hoop

var holder = null
var in_flight := false
var shooter = null
var shot_distance := 0.0
var launch_velocity = null
var rimmed_out := false
var miss_pending := false


func _integrate_forces(physics_state: PhysicsDirectBodyState2D) -> void:
	if holder != null:
		physics_state.transform.origin = holder.hand_position()
		physics_state.linear_velocity = Vector2.ZERO
		physics_state.angular_velocity = 0.0
	elif launch_velocity != null:
		physics_state.linear_velocity = launch_velocity
		launch_velocity = null


func hold(player) -> void:
	holder = player
	in_flight = false
	miss_pending = false
	rimmed_out = false


func throw(shot_velocity: Vector2) -> void:
	holder = null
	launch_velocity = shot_velocity
	in_flight = true


func _on_body_entered(other_body: Node) -> void:
	if holder == null and launch_velocity == null:
		in_flight = false
	if holder != null:
		return
	var body_parent := other_body.get_parent()
	if miss_pending and body_parent != null and body_parent.name in ["LeftHoop", "RightHoop"]:
		miss_pending = false
		hit_hoop.emit()
	var impact_speed := linear_velocity.length()
	if impact_speed < 120.0:
		return
	var volume_db := clampf(remap(impact_speed, 120.0, 900.0, -14.0, 0.0), -14.0, 0.0)
	if body_parent != null and body_parent.name in ["LeftHoop", "RightHoop"]:
		Sfx.play("rim", randf_range(0.92, 1.08), volume_db)
	else:
		Sfx.play("bounce", randf_range(0.9, 1.1), volume_db)

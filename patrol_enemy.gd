extends CharacterBody3D
class_name PatrolEnemy

signal caught_player

enum BehaviorState {
	PATROL,
	SEARCH,
	CHASE
}

@export var patrol_speed: float = 2.2
@export var patrol_speed_max: float = 3.6
@export var search_speed: float = 2.8
@export var search_speed_max: float = 4.3
@export var chase_speed: float = 4.5
@export var chase_speed_max: float = 6.2
@export var acceleration: float = 16.0
@export var detection_range: float = 12.0
@export var detection_range_max: float = 18.0
@export var vision_angle_deg: float = 95.0
@export var lost_sight_memory_time: float = 1.2
@export var search_duration_base: float = 5.0
@export var search_arrive_distance: float = 0.8
@export var search_point_jitter: float = 2.2
@export var sound_hearing_range: float = 18.0
@export var catch_distance: float = 1.05
@export var catch_cooldown: float = 1.0
@export var learning_gain_seen_per_second: float = 0.08
@export var learning_gain_route_repeat: float = 0.03
@export var learning_gain_letter_pickup: float = 0.08
@export var learning_gain_catch: float = 0.15
@export var learning_decay_per_second: float = 0.01
@export var patrol_heat_decay_per_second: float = 0.05
@export var stuck_time_limit: float = 1.1
@export var stuck_move_threshold: float = 0.02

@onready var eye: Marker3D = $Eye
@onready var eye_left_mesh: MeshInstance3D = $HeadMesh/EyeLeft
@onready var eye_right_mesh: MeshInstance3D = $HeadMesh/EyeRight

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var rng := RandomNumberGenerator.new()

var player_target: Node3D
var patrol_points: Array[Vector3] = []
var patrol_heat: Array[float] = []
var patrol_index := 0
var last_observed_patrol_index := -1

var is_active := true
var current_state: BehaviorState = BehaviorState.PATROL
var catch_timer := 0.0
var learning_level := 0.0
var target_hidden := false
var stuck_timer := 0.0
var target_visible_now := false
var eye_material: StandardMaterial3D
var chase_lost_sight_timer := 0.0
var search_timer := 0.0
var last_seen_position := Vector3.ZERO
var search_origin_position := Vector3.ZERO
var search_target_position := Vector3.ZERO

func _ready() -> void:
	rng.randomize()
	_configure_eye_material()
	_update_eye_visual(current_state, false)

func setup(target: Node3D, points: Array[Vector3]) -> void:
	player_target = target
	patrol_points = points.duplicate()
	patrol_heat.clear()
	for _i in patrol_points.size():
		patrol_heat.append(0.0)
	if patrol_points.is_empty():
		return
	global_position = patrol_points[0]
	patrol_index = 1 % patrol_points.size()
	current_state = BehaviorState.PATROL
	last_seen_position = global_position
	search_target_position = global_position

func set_enemy_active(enabled: bool) -> void:
	is_active = enabled
	if not is_active:
		velocity = Vector3.ZERO

func set_target_hidden(hidden: bool) -> void:
	target_hidden = hidden
	if target_hidden:
		if current_state == BehaviorState.CHASE:
			_begin_search(last_seen_position, search_duration_base * 0.75)
		target_visible_now = false
		_update_eye_visual(current_state, false)

func observe_player_position(world_position: Vector3) -> void:
	if patrol_points.is_empty():
		return

	var nearest_index := _nearest_patrol_index(world_position)
	if nearest_index < 0:
		return

	patrol_heat[nearest_index] += 1.0
	if nearest_index == last_observed_patrol_index:
		_adjust_learning(learning_gain_route_repeat)
	last_observed_patrol_index = nearest_index

func investigate_sound(world_position: Vector3, intensity: float = 1.0) -> void:
	if not is_active:
		return
	if patrol_points.is_empty():
		return

	var clamped_intensity := clampf(intensity, 0.0, 1.0)
	var hear_limit := sound_hearing_range * (0.55 + clamped_intensity * 0.9)
	if global_position.distance_to(world_position) > hear_limit:
		return

	if current_state == BehaviorState.CHASE and target_visible_now:
		return

	_begin_search(world_position, search_duration_base * (0.7 + clamped_intensity * 0.8))
	observe_player_position(world_position)

func notify_player_collected_letter() -> void:
	_adjust_learning(learning_gain_letter_pickup)
	if player_target != null:
		observe_player_position(player_target.global_position)

func notify_player_caught() -> void:
	_adjust_learning(learning_gain_catch)

func get_learning_level() -> float:
	return learning_level

func is_target_visible() -> bool:
	return target_visible_now

func is_chasing() -> bool:
	return current_state == BehaviorState.CHASE

func is_searching() -> bool:
	return current_state == BehaviorState.SEARCH

func get_state_name() -> String:
	match current_state:
		BehaviorState.PATROL:
			return "巡回"
		BehaviorState.SEARCH:
			return "捜索"
		BehaviorState.CHASE:
			return "追跡"
	return "巡回"

func warp_to_nearest_patrol(world_position: Vector3) -> void:
	if patrol_points.is_empty():
		return

	var nearest_index := _nearest_patrol_index(world_position)
	if nearest_index < 0:
		return

	global_position = patrol_points[nearest_index] + Vector3(0, 0.2, 0)
	velocity = Vector3.ZERO
	patrol_index = (nearest_index + 1) % patrol_points.size()
	current_state = BehaviorState.PATROL
	chase_lost_sight_timer = 0.0
	search_timer = 0.0
	target_visible_now = false
	last_seen_position = global_position
	search_origin_position = global_position
	search_target_position = global_position
	_update_eye_visual(current_state, false)

func _physics_process(delta: float) -> void:
	if not is_active:
		return

	if player_target == null or patrol_points.is_empty():
		return

	catch_timer = max(catch_timer - delta, 0.0)
	_decay_patrol_heat(delta)

	var current_detection_range := lerpf(detection_range, detection_range_max, learning_level)

	var can_see_target := _can_see_target(current_detection_range)
	target_visible_now = can_see_target

	if can_see_target:
		current_state = BehaviorState.CHASE
		last_seen_position = player_target.global_position
		chase_lost_sight_timer = 0.0
		_adjust_learning(learning_gain_seen_per_second * delta)
		observe_player_position(player_target.global_position)
	elif current_state == BehaviorState.CHASE:
		chase_lost_sight_timer += delta
		if chase_lost_sight_timer >= lost_sight_memory_time:
			_begin_search(last_seen_position, search_duration_base)
	elif current_state == BehaviorState.SEARCH:
		search_timer = max(search_timer - delta, 0.0)
		if global_position.distance_to(search_target_position) <= search_arrive_distance:
			_pick_next_search_target()
		if search_timer <= 0.0:
			_switch_to_patrol()
	else:
		_adjust_learning(-learning_decay_per_second * delta)

	_update_eye_visual(current_state, can_see_target)

	var desired_dir := Vector3.ZERO
	var speed := lerpf(patrol_speed, patrol_speed_max, learning_level)
	match current_state:
		BehaviorState.CHASE:
			desired_dir = player_target.global_position - global_position
			speed = lerpf(chase_speed, chase_speed_max, learning_level)
		BehaviorState.SEARCH:
			desired_dir = search_target_position - global_position
			speed = lerpf(search_speed, search_speed_max, learning_level)
		_:
			var patrol_target := patrol_points[patrol_index]
			desired_dir = patrol_target - global_position
			if desired_dir.length() <= 0.6:
				patrol_index = _choose_next_patrol_index()
				patrol_target = patrol_points[patrol_index]
				desired_dir = patrol_target - global_position

	desired_dir.y = 0.0
	if desired_dir.length_squared() > 0.0001:
		desired_dir = desired_dir.normalized()

	var desired_velocity := desired_dir * speed
	velocity.x = move_toward(velocity.x, desired_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, desired_velocity.z, acceleration * delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	var previous_position := global_position
	move_and_slide()
	_handle_stuck_recovery(delta, desired_dir, previous_position)
	_face_direction(desired_dir)
	_check_player_catch()

func _face_direction(direction: Vector3) -> void:
	if direction.length_squared() <= 0.0001:
		return
	var look_target := global_position + direction
	look_target.y = global_position.y
	look_at(look_target, Vector3.UP)

func _can_see_target(max_detection_range: float) -> bool:
	if target_hidden:
		return false

	var to_target := player_target.global_position - eye.global_position
	var distance := to_target.length()
	if distance > max_detection_range:
		return false

	var flat_to_target := Vector3(to_target.x, 0.0, to_target.z)
	if flat_to_target.length_squared() <= 0.0001:
		return true

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var view_dot := forward.dot(flat_to_target.normalized())
	var required_dot := cos(deg_to_rad(vision_angle_deg * 0.5))
	if view_dot < required_dot:
		return false

	var space_state := get_world_3d().direct_space_state
	var target_center := player_target.global_position + Vector3(0, 1.0, 0)
	var query := PhysicsRayQueryParameters3D.create(eye.global_position, target_center)
	query.exclude = [get_rid()]
	var hit := space_state.intersect_ray(query)
	if hit.is_empty():
		return true

	var collider: Variant = hit.get("collider")
	if collider == player_target:
		return true
	if collider is Node and player_target.is_ancestor_of(collider):
		return true
	return false

func _check_player_catch() -> void:
	if target_hidden:
		return
	if catch_timer > 0.0:
		return
	if global_position.distance_to(player_target.global_position) <= catch_distance:
		catch_timer = catch_cooldown
		caught_player.emit()

func _handle_stuck_recovery(delta: float, desired_dir: Vector3, previous_position: Vector3) -> void:
	if desired_dir.length_squared() <= 0.0001:
		stuck_timer = 0.0
		return

	var moved_distance := global_position.distance_to(previous_position)
	if moved_distance <= stuck_move_threshold:
		stuck_timer += delta
	else:
		stuck_timer = 0.0

	if stuck_timer < stuck_time_limit:
		return

	_recover_from_stuck()

func _recover_from_stuck() -> void:
	stuck_timer = 0.0
	velocity = Vector3.ZERO

	if patrol_points.is_empty():
		return

	var target_index := clampi(patrol_index, 0, patrol_points.size() - 1)
	global_position = patrol_points[target_index] + Vector3(0, 0.2, 0)
	patrol_index = (target_index + 1) % patrol_points.size()
	current_state = BehaviorState.PATROL
	chase_lost_sight_timer = 0.0
	search_timer = 0.0

func _configure_eye_material() -> void:
	var source_material := eye_left_mesh.get_active_material(0)
	if source_material is StandardMaterial3D:
		eye_material = (source_material as StandardMaterial3D).duplicate()
	else:
		eye_material = StandardMaterial3D.new()
		eye_material.emission_enabled = true
		eye_material.roughness = 0.1
	eye_left_mesh.material_override = eye_material
	eye_right_mesh.material_override = eye_material

func _update_eye_visual(state: BehaviorState, target_visible: bool) -> void:
	if eye_material == null:
		return

	if target_visible or state == BehaviorState.CHASE:
		eye_material.albedo_color = Color(1.0, 0.25, 0.25, 1.0)
		eye_material.emission = Color(1.0, 0.2, 0.2, 1.0)
		eye_material.emission_energy_multiplier = 3.2
	elif state == BehaviorState.SEARCH:
		eye_material.albedo_color = Color(1.0, 0.77, 0.28, 1.0)
		eye_material.emission = Color(1.0, 0.72, 0.2, 1.0)
		eye_material.emission_energy_multiplier = 2.6
	else:
		eye_material.albedo_color = Color(0.35, 0.55, 1.0, 1.0)
		eye_material.emission = Color(0.2, 0.4, 1.0, 1.0)
		eye_material.emission_energy_multiplier = 1.8

func _nearest_patrol_index(world_position: Vector3) -> int:
	if patrol_points.is_empty():
		return -1

	var nearest_index := 0
	var nearest_distance := world_position.distance_squared_to(patrol_points[0])
	for index in patrol_points.size():
		var candidate_distance := world_position.distance_squared_to(patrol_points[index])
		if candidate_distance < nearest_distance:
			nearest_distance = candidate_distance
			nearest_index = index
	return nearest_index

func _choose_next_patrol_index() -> int:
	if patrol_points.size() <= 1:
		return 0
	return (patrol_index + 1) % patrol_points.size()

func _begin_search(world_position: Vector3, duration: float) -> void:
	current_state = BehaviorState.SEARCH
	chase_lost_sight_timer = 0.0
	search_timer = max(duration, 1.2)
	search_origin_position = world_position
	search_target_position = world_position

func _pick_next_search_target() -> void:
	if patrol_points.is_empty():
		search_target_position = search_origin_position
		return

	var best_index := _nearest_patrol_index(search_origin_position)
	if best_index < 0:
		search_target_position = search_origin_position
		return

	var base_target := patrol_points[best_index]
	var jitter := Vector3(
		rng.randf_range(-search_point_jitter, search_point_jitter),
		0.0,
		rng.randf_range(-search_point_jitter, search_point_jitter)
	)
	search_target_position = base_target + jitter

func _switch_to_patrol() -> void:
	current_state = BehaviorState.PATROL
	chase_lost_sight_timer = 0.0
	search_timer = 0.0
	if patrol_points.is_empty():
		return
	patrol_index = (_nearest_patrol_index(global_position) + 1) % patrol_points.size()

func _adjust_learning(delta_amount: float) -> void:
	learning_level = clampf(learning_level + delta_amount, 0.0, 1.0)

func _decay_patrol_heat(delta: float) -> void:
	for index in patrol_heat.size():
		patrol_heat[index] = max(patrol_heat[index] - patrol_heat_decay_per_second * delta, 0.0)

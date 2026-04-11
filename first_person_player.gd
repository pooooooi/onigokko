extends CharacterBody3D

@export var walk_speed: float = 5.0
@export var run_speed: float = 9.0
@export var mouse_sensitivity: float = 0.002
@export var touch_look_sensitivity: float = 0.004
@export var touch_move_radius: float = 90.0
@export var move_zone_width_ratio: float = 0.45
@export var move_zone_top_ratio: float = 0.28
@export var touch_look_max_relative: float = 55.0

@onready var head: Node3D = $Head

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var controls_enabled := true
var movement_enabled := true
var mobile_mode := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
var mobile_move_touch_id := -1
var mobile_look_touch_id := -1
var mobile_move_origin := Vector2.ZERO
var mobile_move_vector := Vector2.ZERO
var mobile_run_pressed := false
var mobile_ui_exclusion_rect := Rect2(0.0, 0.0, 0.0, 0.0)

func _ready() -> void:
	if mobile_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_handle_touch_input(event)
		return

	if not controls_enabled:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look_delta(event.relative, mouse_sensitivity)

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not controls_enabled:
		if not is_on_floor():
			velocity.y -= gravity * delta
		else:
			velocity.y = 0.0
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	var input_dir := Vector2.ZERO
	if movement_enabled:
		if Input.is_physical_key_pressed(KEY_W):
			input_dir.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S):
			input_dir.y += 1.0
		if Input.is_physical_key_pressed(KEY_A):
			input_dir.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D):
			input_dir.x += 1.0
		if mobile_mode:
			input_dir += mobile_move_vector
	input_dir = input_dir.normalized()

	var speed := walk_speed
	if movement_enabled and (Input.is_physical_key_pressed(KEY_SHIFT) or mobile_run_pressed):
		speed = run_speed

	var move_dir := (global_transform.basis.x * input_dir.x) + (global_transform.basis.z * input_dir.y)
	if move_dir.length_squared() > 0.0:
		move_dir = move_dir.normalized()

	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed

	move_and_slide()

func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	movement_enabled = enabled
	if not controls_enabled:
		_reset_mobile_touch_state()

func set_movement_enabled(enabled: bool) -> void:
	movement_enabled = enabled
	if not movement_enabled:
		_reset_mobile_touch_state()

func reset_to(target_position: Vector3, yaw_degrees: float = 0.0) -> void:
	global_position = target_position
	velocity = Vector3.ZERO
	rotation.y = deg_to_rad(yaw_degrees)
	head.rotation = Vector3.ZERO

func set_mobile_run_pressed(pressed: bool) -> void:
	mobile_run_pressed = pressed

func set_mobile_ui_exclusion_rect(rect: Rect2) -> void:
	mobile_ui_exclusion_rect = rect

func _apply_look_delta(relative: Vector2, sensitivity: float) -> void:
	rotate_y(-relative.x * sensitivity)
	head.rotate_x(-relative.y * sensitivity)
	head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))

func _handle_touch_input(event: InputEvent) -> void:
	if not mobile_mode:
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if not controls_enabled:
				return
			var role := _classify_mobile_touch_role(touch.position)
			if role == "move" and mobile_move_touch_id == -1:
				mobile_move_touch_id = touch.index
				mobile_move_origin = touch.position
				mobile_move_vector = Vector2.ZERO
			elif role == "look" and mobile_look_touch_id == -1:
				mobile_look_touch_id = touch.index
		else:
			if touch.index == mobile_move_touch_id:
				mobile_move_touch_id = -1
				mobile_move_vector = Vector2.ZERO
			if touch.index == mobile_look_touch_id:
				mobile_look_touch_id = -1
		return

	if not controls_enabled:
		return

	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == mobile_move_touch_id:
			var delta := drag.position - mobile_move_origin
			delta = delta.limit_length(touch_move_radius)
			mobile_move_vector = delta / touch_move_radius
		elif drag.index == mobile_look_touch_id:
			var clamped_relative := drag.relative.limit_length(touch_look_max_relative)
			_apply_look_delta(clamped_relative, touch_look_sensitivity)

func _classify_mobile_touch_role(position: Vector2) -> String:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return ""

	if mobile_ui_exclusion_rect.has_area() and mobile_ui_exclusion_rect.has_point(position):
		return ""

	var move_zone_right: float = viewport_size.x * clamp(move_zone_width_ratio, 0.2, 0.7)
	var move_zone_top: float = viewport_size.y * clamp(move_zone_top_ratio, 0.0, 0.75)
	var in_move_zone: bool = position.x <= move_zone_right and position.y >= move_zone_top
	if in_move_zone:
		return "move"

	var look_zone_left := viewport_size.x * 0.42
	if position.x >= look_zone_left:
		return "look"

	return ""

func _reset_mobile_touch_state() -> void:
	mobile_move_touch_id = -1
	mobile_look_touch_id = -1
	mobile_move_origin = Vector2.ZERO
	mobile_move_vector = Vector2.ZERO
	mobile_run_pressed = false

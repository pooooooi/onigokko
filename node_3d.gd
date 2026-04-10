extends Node3D

const INTERACT_DISTANCE: float = 2.3
const ENEMY_OBSERVE_INTERVAL: float = 0.9
const LURE_INTERACT_DISTANCE: float = 2.6
const LURE_COOLDOWN: float = 5.0
const MAX_LURE_CHARGES: int = 3
const LETTER_POOL: Array[String] = [
	"A", "B", "C", "D", "E", "F", "G", "H",
	"J", "K", "L", "M", "N", "P", "R", "S",
	"T", "U", "V", "X", "Y", "Z"
]
const PICKUP_SCENE: PackedScene = preload("res://code_letter_pickup.tscn")
const ENEMY_SCENE: PackedScene = preload("res://patrol_enemy.tscn")
const PROCEDURAL_MAP_SCENE: PackedScene = preload("res://procedural_graybox_map.tscn")
const EXTERNAL_BGM_PATH: String = "res://MusMus-BGM-173.mp3"
const EXTERNAL_HEARTBEAT_PATH: String = "res://audio/heartbeat_loop.mp3"
const AUDIO_SAMPLE_RATE: int = 22050
const AUDIO_NEAR_DISTANCE: float = 20.0
const AUDIO_CLOSE_DISTANCE: float = 7.5
const AUDIO_APPROACH_SPEED_REF: float = 4.8

@onready var player: CharacterBody3D = $Player

var map_root: Node3D
var start_spawn: Marker3D
var terminal_point: Marker3D
var exit_door: AnimatableBody3D
var exit_door_collision: CollisionShape3D
var exit_door_open_target: Marker3D
var escape_walk_point: Marker3D

var code_spot_markers: Array[Marker3D] = []
var enemy_patrol_markers: Array[Marker3D] = []
var locker_interact_areas: Array[Area3D] = []
var locker_hide_points: Array[Marker3D] = []
var locker_exit_points: Array[Marker3D] = []
var lure_spot_markers: Array[Marker3D] = []

var required_signature: String = ""
var collected_letters: Array[String] = []
var spawned_pickups: Array[CodeLetterPickup] = []
var patrol_enemy: PatrolEnemy
var enemy_observe_timer := 0.0
var is_player_hidden := false
var hidden_locker_index := -1
var lure_charges := MAX_LURE_CHARGES
var lure_cooldown_timer := 0.0

var status_label: Label
var prompt_label: Label
var clear_label: Label
var ui_root: Control
var terminal_panel: PanelContainer
var terminal_info_label: Label
var code_edit: LineEdit
var escape_fade_rect: ColorRect

var mobile_controls_root: Control
var mobile_move_hint: Label
var mobile_run_button: Button
var mobile_lure_button: Button
var mobile_interact_button: Button

var mode_panel: PanelContainer
var mode_info_label: Label
var fixed_mode_button: Button
var random_mode_button: Button
var clear_panel: PanelContainer
var clear_title_label: Label
var return_title_button: Button

var terminal_unlocked := false
var game_cleared := false
var code_entry_open := false
var escape_sequence_running := false
var game_started := false

var mobile_controls_enabled := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
var bgm_player: AudioStreamPlayer
var heartbeat_player: AudioStreamPlayer
var audio_threat_level := 0.0
var audio_unlocked := false
var school_dressing_root: Node3D

func _ready() -> void:
	randomize()
	_build_audio()
	_build_ui()
	_set_player_controls(false)
	_show_mode_select()

func _process(delta: float) -> void:
	_update_audio_mix(delta)
	if not game_started:
		return
	_update_prompt_text()
	_update_enemy_learning(delta)
	_update_lure_cooldown(delta)
	_update_hidden_locker_risk()
	_update_status_text()

func _unhandled_input(event: InputEvent) -> void:
	if _is_audio_unlock_event(event):
		_unlock_audio_playback()

	if not game_started:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if code_entry_open and event.keycode == KEY_ESCAPE:
			_close_terminal_panel()
			get_viewport().set_input_as_handled()
			return

		if event.keycode == KEY_E:
			if _handle_interact_action():
				get_viewport().set_input_as_handled()
			return

		if event.keycode == KEY_Q:
			if _try_trigger_lure():
				get_viewport().set_input_as_handled()
			return

func _handle_interact_action() -> bool:
	if escape_sequence_running:
		return false
	if code_entry_open:
		return false

	if is_player_hidden:
		_leave_locker()
		return true

	var locker_index := _get_nearby_locker_index()
	if locker_index >= 0:
		_hide_in_locker(locker_index)
		return true

	var pickup := _get_nearby_pickup()
	if pickup != null:
		_collect_pickup(pickup)
		return true

	if _is_player_near_terminal():
		if terminal_unlocked:
			_escape_game()
		elif collected_letters.size() == 3:
			_open_terminal_panel()
		else:
			terminal_info_label.text = "Collect all 3 letters first."
		return true

	return false

func _show_mode_select() -> void:
	game_started = false
	mode_panel.visible = true
	if clear_panel != null:
		clear_panel.visible = false
	mode_info_label.text = "Select map style"
	status_label.text = "Choose fixed layout or random generated layout."
	prompt_label.text = ""
	clear_label.text = ""
	_set_player_controls(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_mobile_controls_visible(false)

func _on_select_fixed_mode() -> void:
	_unlock_audio_playback()
	_start_game(false)

func _on_select_random_mode() -> void:
	_unlock_audio_playback()
	_start_game(true)

func _start_game(use_random_layout: bool) -> void:
	if game_started:
		return

	_reset_runtime_state()
	_prepare_map(use_random_layout)
	if not _resolve_map_nodes():
		clear_label.text = "Map setup failed."
		return
	_apply_abandoned_school_dressing()

	game_started = true
	mode_panel.visible = false
	if clear_panel != null:
		clear_panel.visible = false

	player.global_position = start_spawn.global_position
	player.velocity = Vector3.ZERO
	_set_player_controls(true)
	_set_player_movement_enabled(true)

	if mobile_controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_mobile_controls_visible(mobile_controls_enabled)

	_spawn_code_letters()
	_spawn_enemy()
	clear_label.text = "Find 3 code letters and escape."
	_update_status_text()

func _reset_runtime_state() -> void:
	required_signature = ""
	collected_letters.clear()
	for pickup in spawned_pickups:
		if is_instance_valid(pickup):
			pickup.queue_free()
	spawned_pickups.clear()

	if patrol_enemy != null and is_instance_valid(patrol_enemy):
		patrol_enemy.queue_free()
	patrol_enemy = null

	enemy_observe_timer = 0.0
	is_player_hidden = false
	hidden_locker_index = -1
	lure_charges = MAX_LURE_CHARGES
	lure_cooldown_timer = 0.0
	terminal_unlocked = false
	game_cleared = false
	code_entry_open = false
	escape_sequence_running = false
	audio_threat_level = 0.0
	prompt_label.text = ""
	clear_label.text = ""
	if clear_panel != null:
		clear_panel.visible = false
	if escape_fade_rect != null:
		escape_fade_rect.modulate.a = 0.0

func _prepare_map(use_random_layout: bool) -> void:
	var existing := get_node_or_null("GrayboxMap")
	if use_random_layout:
		if existing != null:
			existing.free()
		var generated_map := PROCEDURAL_MAP_SCENE.instantiate() as Node3D
		generated_map.name = "GrayboxMap"
		add_child(generated_map)
		if generated_map.has_method("generate"):
			generated_map.call("generate")
		map_root = generated_map
		return

	var existing_is_fixed := false
	if existing != null:
		existing_is_fixed = (existing.scene_file_path == "res://graybox_map.tscn")

	if existing == null or not existing_is_fixed:
		if existing != null:
			existing.free()
		var fallback_map := preload("res://graybox_map.tscn").instantiate() as Node3D
		fallback_map.name = "GrayboxMap"
		add_child(fallback_map)
		existing = fallback_map
	map_root = existing as Node3D

func _resolve_map_nodes() -> bool:
	if map_root == null:
		return false

	start_spawn = map_root.get_node_or_null("Landmarks/StartArea/SpawnPoint") as Marker3D
	terminal_point = map_root.get_node_or_null("Landmarks/ExitTerminalArea/CodeInputPoint") as Marker3D
	exit_door = map_root.get_node_or_null("Landmarks/ExitTerminalArea/ExitDoor") as AnimatableBody3D
	exit_door_collision = map_root.get_node_or_null("Landmarks/ExitTerminalArea/ExitDoor/CollisionShape3D") as CollisionShape3D
	exit_door_open_target = map_root.get_node_or_null("Landmarks/ExitTerminalArea/DoorOpenTarget") as Marker3D
	escape_walk_point = map_root.get_node_or_null("Landmarks/ExitTerminalArea/EscapeWalkPoint") as Marker3D

	code_spot_markers.clear()
	enemy_patrol_markers.clear()
	locker_interact_areas.clear()
	locker_hide_points.clear()
	locker_exit_points.clear()
	lure_spot_markers.clear()

	var code_spots_root := map_root.get_node_or_null("Landmarks/CodeLetterSpots")
	if code_spots_root != null:
		var code_spot_nodes: Array[Node] = []
		for child in code_spots_root.get_children():
			if child is Node:
				code_spot_nodes.append(child)
		_sort_nodes_by_name(code_spot_nodes)
		for code_spot in code_spot_nodes:
			var marker := code_spot.get_node_or_null("LetterSpawnPoint") as Marker3D
			if marker != null:
				code_spot_markers.append(marker)

	var patrol_route_root := map_root.get_node_or_null("Landmarks/EnemyPatrolRoute")
	if patrol_route_root != null:
		var patrol_nodes: Array[Node] = []
		for child in patrol_route_root.get_children():
			if child is Marker3D:
				patrol_nodes.append(child)
		_sort_nodes_by_name(patrol_nodes)
		for patrol_node in patrol_nodes:
			enemy_patrol_markers.append(patrol_node as Marker3D)

	var hide_spots_root := map_root.get_node_or_null("Landmarks/HideSpots")
	if hide_spots_root != null:
		var locker_nodes: Array[Node] = []
		for child in hide_spots_root.get_children():
			if child is Node:
				locker_nodes.append(child)
		_sort_nodes_by_name(locker_nodes)
		for locker in locker_nodes:
			var area := locker.get_node_or_null("InteractArea") as Area3D
			var hide_point := locker.get_node_or_null("HidePoint") as Marker3D
			var exit_point := locker.get_node_or_null("ExitPoint") as Marker3D
			if area != null and hide_point != null and exit_point != null:
				locker_interact_areas.append(area)
				locker_hide_points.append(hide_point)
				locker_exit_points.append(exit_point)

	var lure_spots_root := map_root.get_node_or_null("Landmarks/LureSpots")
	if lure_spots_root != null:
		var lure_nodes: Array[Node] = []
		for child in lure_spots_root.get_children():
			if child is Node:
				lure_nodes.append(child)
		_sort_nodes_by_name(lure_nodes)
		for lure_node in lure_nodes:
			var lure_point := lure_node.get_node_or_null("LurePoint") as Marker3D
			if lure_point != null:
				lure_spot_markers.append(lure_point)

	if start_spawn == null or terminal_point == null:
		return false
	if code_spot_markers.size() < 3:
		return false
	if enemy_patrol_markers.is_empty():
		return false
	return true

func _sort_nodes_by_name(nodes: Array[Node]) -> void:
	nodes.sort_custom(func(a: Node, b: Node) -> bool:
		return a.name.naturalnocasecmp_to(b.name) < 0
	)

func _apply_abandoned_school_dressing() -> void:
	if map_root == null:
		return

	if school_dressing_root != null and is_instance_valid(school_dressing_root):
		school_dressing_root.free()
	var existing_dressing := map_root.get_node_or_null("AbandonedSchoolDressing") as Node3D
	if existing_dressing != null:
		existing_dressing.free()

	school_dressing_root = Node3D.new()
	school_dressing_root.name = "AbandonedSchoolDressing"
	map_root.add_child(school_dressing_root)

	_retheme_school_materials()
	_restyle_landmark_labels()
	_restyle_facility_lights()
	_add_abandoned_school_props(school_dressing_root)

func _retheme_school_materials() -> void:
	var floor_material := _make_school_material(Color(0.16, 0.15, 0.14, 1.0), 0.97)
	var wall_material := _make_school_material(Color(0.36, 0.35, 0.33, 1.0), 0.93)
	var ceiling_material := _make_school_material(Color(0.21, 0.2, 0.19, 1.0), 0.95)
	var stripe_material := _make_school_material(Color(0.47, 0.38, 0.16, 1.0), 0.9)
	var rusty_gate_material := _make_school_material(Color(0.49, 0.2, 0.16, 1.0), 0.86, 0.1)
	var terminal_body_material := _make_school_material(Color(0.26, 0.28, 0.28, 1.0), 0.88, 0.12)
	var terminal_screen_material := _make_school_material(Color(0.06, 0.18, 0.15, 1.0), 0.45, 0.0, Color(0.08, 0.25, 0.21, 1.0), 0.65)

	var floor_mesh := map_root.get_node_or_null("MapGeometry/Floor/MeshInstance3D") as MeshInstance3D
	if floor_mesh != null:
		floor_mesh.material_override = floor_material

	var ceiling_mesh := map_root.get_node_or_null("MapGeometry/Ceiling/MeshInstance3D") as MeshInstance3D
	if ceiling_mesh != null:
		ceiling_mesh.material_override = ceiling_material

	for walls_path in ["MapGeometry/OuterWalls", "MapGeometry/InnerWalls"]:
		var walls_root := map_root.get_node_or_null(walls_path)
		if walls_root == null:
			continue
		for wall in walls_root.get_children():
			var wall_mesh := wall.get_node_or_null("MeshInstance3D") as MeshInstance3D
			if wall_mesh != null:
				wall_mesh.material_override = wall_material

	var strips_root := map_root.get_node_or_null("MapGeometry/GuidanceStrips")
	if strips_root != null:
		for strip in strips_root.get_children():
			var strip_mesh := strip as MeshInstance3D
			if strip_mesh != null:
				strip_mesh.material_override = stripe_material

	var terminal_body_mesh := map_root.get_node_or_null("Landmarks/ExitTerminalArea/TerminalBase/MeshInstance3D") as MeshInstance3D
	if terminal_body_mesh != null:
		terminal_body_mesh.material_override = terminal_body_material

	var terminal_screen_mesh := map_root.get_node_or_null("Landmarks/ExitTerminalArea/TerminalScreen") as MeshInstance3D
	if terminal_screen_mesh != null:
		terminal_screen_mesh.material_override = terminal_screen_material

	var exit_door_mesh := map_root.get_node_or_null("Landmarks/ExitTerminalArea/ExitDoor/MeshInstance3D") as MeshInstance3D
	if exit_door_mesh != null:
		exit_door_mesh.material_override = rusty_gate_material

func _restyle_landmark_labels() -> void:
	var start_sign := map_root.get_node_or_null("Landmarks/StartArea/StartSign") as Label3D
	if start_sign != null:
		start_sign.text = "OLD SCHOOL WING"
		start_sign.modulate = Color(0.78, 0.9, 0.78, 1.0)

	var exit_sign := map_root.get_node_or_null("Landmarks/ExitTerminalArea/ExitSign") as Label3D
	if exit_sign != null:
		exit_sign.text = "MAIN GATE"
		exit_sign.modulate = Color(0.95, 0.78, 0.7, 1.0)

	var locker_root := map_root.get_node_or_null("Landmarks/HideSpots")
	if locker_root != null:
		for locker in locker_root.get_children():
			var locker_label := locker.get_node_or_null("LockerLabel") as Label3D
			if locker_label != null:
				locker_label.text = "LOCKER"
				locker_label.modulate = Color(0.9, 0.86, 0.7, 1.0)

	var lure_root := map_root.get_node_or_null("Landmarks/LureSpots")
	if lure_root != null:
		for lure_spot in lure_root.get_children():
			var beacon_label := lure_spot.get_node_or_null("BeaconLabel") as Label3D
			if beacon_label != null:
				beacon_label.text = "BELL POINT"
				beacon_label.modulate = Color(0.95, 0.9, 0.65, 1.0)

func _restyle_facility_lights() -> void:
	var lights_root := map_root.get_node_or_null("FacilityLights")
	if lights_root == null:
		return

	var light_index := 0
	for child in lights_root.get_children():
		var light := child as OmniLight3D
		if light == null:
			continue
		light.light_color = Color(0.95, 0.92, 0.8, 1.0)
		if light_index % 5 == 0:
			light.visible = false
		elif light_index % 3 == 0:
			light.light_energy = 0.26
		else:
			light.visible = true
			light.light_energy = 0.48 + randf() * 0.24
		light.omni_range = maxf(light.omni_range, 11.0)
		light_index += 1

	var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		sun.light_color = Color(0.54, 0.62, 0.66, 1.0)
		sun.light_energy = 0.26

func _add_abandoned_school_props(parent: Node3D) -> void:
	var chalkboard_material := _make_school_material(Color(0.07, 0.14, 0.11, 1.0), 0.95)
	var board_frame_material := _make_school_material(Color(0.25, 0.22, 0.17, 1.0), 0.86)
	var wood_material := _make_school_material(Color(0.29, 0.24, 0.19, 1.0), 0.9)
	var metal_material := _make_school_material(Color(0.27, 0.31, 0.34, 1.0), 0.72, 0.35)
	var locker_body_material := _make_school_material(Color(0.22, 0.27, 0.29, 1.0), 0.82, 0.3)
	var locker_door_material := _make_school_material(Color(0.18, 0.23, 0.24, 1.0), 0.84, 0.28)
	var vent_material := _make_school_material(Color(0.12, 0.14, 0.15, 1.0), 0.9)
	var paper_material := _make_school_material(Color(0.55, 0.54, 0.46, 1.0), 0.94)
	var debris_material := _make_school_material(Color(0.33, 0.3, 0.27, 1.0), 0.95)

	var board_data := [
		{"pos": Vector3(-13.5, 1.8, -19.42), "yaw": 0.0, "width": 6.2},
		{"pos": Vector3(6.2, 1.8, -19.42), "yaw": 0.0, "width": 5.3},
		{"pos": Vector3(19.42, 1.8, 6.5), "yaw": 90.0, "width": 5.4},
		{"pos": Vector3(-19.42, 1.8, 11.0), "yaw": -90.0, "width": 4.8}
	]
	for index in board_data.size():
		var board: Dictionary = board_data[index]
		var board_position: Vector3 = board["pos"]
		var board_yaw: float = board["yaw"]
		var board_width: float = board["width"]
		var board_node := Node3D.new()
		board_node.name = "Chalkboard%02d" % index
		board_node.position = board_position
		board_node.rotation.y = deg_to_rad(board_yaw)
		parent.add_child(board_node)
		_add_prop_box(board_node, "Frame", Vector3(0, 0, 0), Vector3(board_width, 1.95, 0.08), board_frame_material)
		_add_prop_box(board_node, "Board", Vector3(0, 0, 0.01), Vector3(board_width - 0.22, 1.72, 0.03), chalkboard_material)

	var sign_a := _add_wall_sign(parent, "ClassSignA", "2-1 CLASSROOM", Vector3(-3.6, 2.3, -19.38), 0.0, paper_material)
	if sign_a != null:
		sign_a.modulate = Color(0.9, 0.88, 0.8, 1.0)
	var sign_b := _add_wall_sign(parent, "ClassSignB", "SCIENCE LAB", Vector3(19.36, 2.2, -4.2), 90.0, paper_material)
	if sign_b != null:
		sign_b.modulate = Color(0.86, 0.84, 0.76, 1.0)

	var desk_positions := [
		Vector3(-14.5, 0.0, -13.5),
		Vector3(-12.2, 0.0, -10.8),
		Vector3(-15.6, 0.0, -8.4),
		Vector3(12.4, 0.0, 12.6),
		Vector3(15.1, 0.0, 14.9),
		Vector3(11.3, 0.0, 16.2)
	]
	var desk_yaw := [18.0, -8.0, 30.0, -32.0, 6.0, -24.0]
	for index in desk_positions.size():
		_add_school_desk(
			parent,
			"Desk%02d" % index,
			desk_positions[index],
			desk_yaw[index],
			wood_material,
			metal_material,
			index == 4
		)

	for index in 6:
		var x := -16.2 + float(index) * 1.26
		_add_decorative_locker(
			parent,
			"HallLocker%02d" % index,
			Vector3(x, 0.0, 18.58),
			180.0,
			locker_body_material,
			locker_door_material,
			vent_material
		)

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_add_debris_cluster(parent, "DebrisA", Vector3(-9.5, 0.0, 4.5), 9, debris_material, rng)
	_add_debris_cluster(parent, "DebrisB", Vector3(4.5, 0.0, -2.8), 10, debris_material, rng)
	_add_debris_cluster(parent, "DebrisC", Vector3(15.8, 0.0, -15.2), 7, debris_material, rng)

func _make_school_material(
	albedo: Color,
	roughness: float,
	metallic: float = 0.0,
	emission: Color = Color(0, 0, 0, 1),
	emission_energy: float = 0.0
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = albedo
	material.roughness = roughness
	material.metallic = metallic
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = emission_energy
	return material

func _add_prop_box(
	parent: Node3D,
	name: String,
	local_position: Vector3,
	size: Vector3,
	material: Material,
	yaw_degrees: float = 0.0,
	pitch_degrees: float = 0.0,
	roll_degrees: float = 0.0
) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = name
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.position = local_position
	mesh_instance.rotation = Vector3(
		deg_to_rad(pitch_degrees),
		deg_to_rad(yaw_degrees),
		deg_to_rad(roll_degrees)
	)
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_school_desk(
	parent: Node3D,
	name: String,
	position: Vector3,
	yaw_degrees: float,
	wood_material: Material,
	metal_material: Material,
	fallen: bool
) -> void:
	var desk := Node3D.new()
	desk.name = name
	desk.position = position
	desk.rotation.y = deg_to_rad(yaw_degrees)
	if fallen:
		desk.position += Vector3(0.0, 0.05, 0.0)
		desk.rotation.z = deg_to_rad(13.0)
	parent.add_child(desk)

	_add_prop_box(desk, "Top", Vector3(0.0, 0.74, 0.0), Vector3(1.25, 0.08, 0.72), wood_material)
	_add_prop_box(desk, "Shelf", Vector3(0.0, 0.52, 0.08), Vector3(1.0, 0.05, 0.45), wood_material)
	_add_prop_box(desk, "Seat", Vector3(-0.62, 0.47, 0.15), Vector3(0.48, 0.06, 0.48), wood_material)

	var leg_offsets := [
		Vector3(-0.55, 0.36, -0.29),
		Vector3(0.55, 0.36, -0.29),
		Vector3(-0.55, 0.36, 0.29),
		Vector3(0.55, 0.36, 0.29),
		Vector3(-0.78, 0.24, -0.05),
		Vector3(-0.46, 0.24, -0.05)
	]
	for index in leg_offsets.size():
		_add_prop_box(desk, "Leg%02d" % index, leg_offsets[index], Vector3(0.07, 0.72, 0.07), metal_material)

func _add_decorative_locker(
	parent: Node3D,
	name: String,
	position: Vector3,
	yaw_degrees: float,
	body_material: Material,
	door_material: Material,
	vent_material: Material
) -> void:
	var locker := Node3D.new()
	locker.name = name
	locker.position = position
	locker.rotation.y = deg_to_rad(yaw_degrees)
	parent.add_child(locker)

	_add_prop_box(locker, "Body", Vector3(0.0, 1.0, 0.0), Vector3(1.0, 2.0, 0.48), body_material)
	_add_prop_box(locker, "Door", Vector3(0.0, 1.0, 0.23), Vector3(0.82, 1.7, 0.05), door_material)
	for slot_index in 3:
		var y := 1.55 - float(slot_index) * 0.38
		_add_prop_box(
			locker,
			"Vent%02d" % slot_index,
			Vector3(0.0, y, 0.27),
			Vector3(0.64, 0.04, 0.02),
			vent_material
		)

func _add_debris_cluster(
	parent: Node3D,
	name: String,
	position: Vector3,
	piece_count: int,
	material: Material,
	rng: RandomNumberGenerator
) -> void:
	var cluster := Node3D.new()
	cluster.name = name
	cluster.position = position
	parent.add_child(cluster)

	for index in piece_count:
		var size := Vector3(
			rng.randf_range(0.18, 0.42),
			rng.randf_range(0.07, 0.22),
			rng.randf_range(0.18, 0.42)
		)
		var local_position := Vector3(
			rng.randf_range(-0.95, 0.95),
			size.y * 0.5,
			rng.randf_range(-0.95, 0.95)
		)
		_add_prop_box(
			cluster,
			"Piece%02d" % index,
			local_position,
			size,
			material,
			rng.randf_range(0.0, 360.0),
			rng.randf_range(0.0, 22.0),
			rng.randf_range(0.0, 22.0)
		)

func _add_wall_sign(
	parent: Node3D,
	name: String,
	text: String,
	position: Vector3,
	yaw_degrees: float,
	material: Material
) -> Label3D:
	_add_prop_box(parent, "%sBoard" % name, position, Vector3(2.1, 0.62, 0.04), material, yaw_degrees)
	var label := Label3D.new()
	label.name = name
	label.text = text
	label.position = position + Vector3(0.0, 0.0, 0.03).rotated(Vector3.UP, deg_to_rad(yaw_degrees))
	label.rotation.y = deg_to_rad(yaw_degrees)
	parent.add_child(label)
	return label

func _spawn_code_letters() -> void:
	var available_letters := LETTER_POOL.duplicate()
	available_letters.shuffle()

	var picked_letters: Array[String] = []
	for index in code_spot_markers.size():
		picked_letters.append(available_letters[index])

	required_signature = _signature_from_letters(picked_letters)

	for index in code_spot_markers.size():
		_spawn_pickup(picked_letters[index], code_spot_markers[index].global_position)

func _spawn_pickup(letter: String, world_position: Vector3) -> void:
	var pickup := PICKUP_SCENE.instantiate() as CodeLetterPickup
	pickup.letter = letter
	map_root.add_child(pickup)
	pickup.global_position = world_position
	spawned_pickups.append(pickup)

func _spawn_enemy() -> void:
	var patrol_points: Array[Vector3] = []
	for marker in enemy_patrol_markers:
		patrol_points.append(marker.global_position)

	if patrol_points.is_empty():
		return

	patrol_enemy = ENEMY_SCENE.instantiate() as PatrolEnemy
	map_root.add_child(patrol_enemy)
	patrol_enemy.setup(player, patrol_points)
	patrol_enemy.caught_player.connect(_on_player_caught)

func _collect_pickup(pickup: CodeLetterPickup) -> void:
	if not is_instance_valid(pickup):
		return

	collected_letters.append(pickup.letter)
	spawned_pickups.erase(pickup)
	pickup.queue_free()
	if patrol_enemy != null and patrol_enemy.has_method("notify_player_collected_letter"):
		patrol_enemy.call("notify_player_collected_letter")
	_update_status_text()

func _get_nearby_pickup() -> CodeLetterPickup:
	var nearest: CodeLetterPickup = null
	var nearest_distance := INTERACT_DISTANCE

	for pickup in spawned_pickups:
		if not is_instance_valid(pickup):
			continue
		var distance := player.global_position.distance_to(pickup.global_position)
		if distance <= nearest_distance:
			nearest = pickup
			nearest_distance = distance

	return nearest

func _is_player_near_terminal() -> bool:
	return terminal_point != null and player.global_position.distance_to(terminal_point.global_position) <= INTERACT_DISTANCE

func _update_status_text() -> void:
	if not game_started:
		return

	var letters_text := "- - -"
	if collected_letters.size() > 0:
		letters_text = " ".join(collected_letters)
	var terminal_state := "UNLOCKED" if terminal_unlocked else "LOCKED"
	var stealth_state := "HIDDEN" if is_player_hidden else "EXPOSED"
	var threat_text := "-"
	var seen_state := "SAFE"
	var enemy_state := "-"
	if patrol_enemy != null and patrol_enemy.has_method("get_learning_level"):
		var level := float(patrol_enemy.call("get_learning_level"))
		threat_text = "%d%%" % int(round(level * 100.0))
	if patrol_enemy != null and patrol_enemy.has_method("is_target_visible"):
		var is_seen := bool(patrol_enemy.call("is_target_visible"))
		seen_state = "SEEN" if is_seen else "SAFE"
	if patrol_enemy != null and patrol_enemy.has_method("get_state_name"):
		enemy_state = String(patrol_enemy.call("get_state_name"))
	status_label.text = "Letters: %s (%d/3)  Terminal: %s  Lure: %d  Threat: %s  Enemy: %s  State: %s  Seen: %s" % [
		letters_text, collected_letters.size(), terminal_state, lure_charges, threat_text, enemy_state, stealth_state, seen_state
	]
	_update_mobile_lure_button()

func _update_prompt_text() -> void:
	if not game_started:
		return

	if game_cleared:
		if escape_sequence_running:
			prompt_label.text = "Escaping..."
			return
		prompt_label.text = ""
		return

	if is_player_hidden:
		prompt_label.text = "Hidden. Look around. Press E to leave locker."
		return

	if code_entry_open:
		prompt_label.text = "Type code and press Enter. Esc to cancel."
		return

	var locker_index := _get_nearby_locker_index()
	if locker_index >= 0:
		prompt_label.text = "Press E to hide in locker."
		return

	var nearby_lure := _get_nearby_lure_spot()
	if nearby_lure != null and lure_charges > 0:
		if lure_cooldown_timer > 0.0:
			prompt_label.text = "Lure beacon cooling down..."
		else:
			prompt_label.text = "Press Q to trigger lure beacon."
		return

	var nearby_pickup := _get_nearby_pickup()
	if nearby_pickup != null:
		prompt_label.text = "Press E to collect letter."
		return

	if _is_player_near_terminal():
		if terminal_unlocked:
			prompt_label.text = "Press E to escape."
		elif collected_letters.size() < 3:
			prompt_label.text = "Find all 3 letters first."
		else:
			prompt_label.text = "Press E to use exit terminal."
		return

	prompt_label.text = ""

func _open_terminal_panel() -> void:
	code_entry_open = true
	terminal_panel.visible = true
	_set_mobile_controls_visible(false)
	terminal_info_label.text = "Enter the 3 collected letters (any order)."
	code_edit.clear()
	_set_player_controls(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	code_edit.grab_focus()

func _close_terminal_panel() -> void:
	code_entry_open = false
	terminal_panel.visible = false
	_set_mobile_controls_visible(game_started and mobile_controls_enabled and not game_cleared)
	if not game_cleared:
		_set_player_controls(true)
		if mobile_controls_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_player_caught() -> void:
	if game_cleared:
		return

	if is_player_hidden:
		_leave_locker()

	if code_entry_open:
		_close_terminal_panel()

	if patrol_enemy != null and patrol_enemy.has_method("notify_player_caught"):
		patrol_enemy.call("notify_player_caught")

	var lost_letter := _drop_one_collected_letter()
	if lost_letter == "":
		clear_label.text = "Caught by patrol. Returned to start."
	else:
		clear_label.text = "Caught by patrol. Lost letter: %s" % lost_letter

	if player.has_method("reset_to"):
		player.call("reset_to", start_spawn.global_position, 180.0)
	else:
		player.global_position = start_spawn.global_position
		player.velocity = Vector3.ZERO

func _drop_one_collected_letter() -> String:
	if collected_letters.is_empty():
		return ""

	var lost_letter: String = String(collected_letters.pop_back())
	terminal_unlocked = false
	_update_status_text()

	if code_spot_markers.size() > 0:
		var marker_index: int = int(randi() % code_spot_markers.size())
		_spawn_pickup(lost_letter, code_spot_markers[marker_index].global_position)

	return lost_letter

func _escape_game() -> void:
	if game_cleared or escape_sequence_running:
		return

	game_cleared = true
	escape_sequence_running = true
	terminal_panel.visible = false
	_set_mobile_controls_visible(false)
	code_entry_open = false
	is_player_hidden = false
	hidden_locker_index = -1
	clear_label.text = "Access granted. Opening exit gate..."
	_set_enemy_target_hidden(true)
	if patrol_enemy != null and patrol_enemy.has_method("set_enemy_active"):
		patrol_enemy.call("set_enemy_active", false)
	_set_player_controls(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _play_escape_sequence()

func _play_escape_sequence() -> void:
	if is_instance_valid(exit_door_collision):
		exit_door_collision.disabled = true

	if is_instance_valid(exit_door) and is_instance_valid(exit_door_open_target):
		var door_tween := create_tween()
		door_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		door_tween.tween_property(exit_door, "global_position", exit_door_open_target.global_position, 0.9)
		await door_tween.finished

	clear_label.text = "Escape route clear. Moving out..."
	if is_instance_valid(escape_walk_point):
		var move_tween := create_tween()
		move_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		move_tween.tween_property(player, "global_position", escape_walk_point.global_position, 1.4)
		await move_tween.finished

	clear_label.text = "You escaped the facility."
	if escape_fade_rect != null:
		var fade_tween := create_tween()
		fade_tween.tween_property(escape_fade_rect, "modulate:a", 1.0, 1.3)
		await fade_tween.finished
	clear_label.text = "Escaped. Prototype clear."
	prompt_label.text = ""
	if clear_panel != null:
		clear_title_label.text = "GAME CLEAR"
		clear_panel.visible = true
	escape_sequence_running = false

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "GameUI"
	add_child(canvas)

	ui_root = Control.new()
	ui_root.name = "Root"
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(ui_root)

	status_label = Label.new()
	status_label.position = Vector2(16, 14)
	status_label.size = Vector2(1100, 28)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(status_label)

	prompt_label = Label.new()
	prompt_label.position = Vector2(16, 40)
	prompt_label.size = Vector2(1100, 28)
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(prompt_label)

	clear_label = Label.new()
	clear_label.position = Vector2(16, 68)
	clear_label.size = Vector2(1100, 28)
	clear_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(clear_label)

	terminal_panel = PanelContainer.new()
	terminal_panel.visible = false
	terminal_panel.position = Vector2(16, 112)
	terminal_panel.custom_minimum_size = Vector2(420, 0)
	terminal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(terminal_panel)

	var panel_contents := VBoxContainer.new()
	panel_contents.add_theme_constant_override("separation", 8)
	terminal_panel.add_child(panel_contents)

	var title := Label.new()
	title.text = "Exit Terminal"
	panel_contents.add_child(title)

	terminal_info_label = Label.new()
	panel_contents.add_child(terminal_info_label)

	code_edit = LineEdit.new()
	code_edit.max_length = 3
	code_edit.placeholder_text = "ABC"
	code_edit.text_submitted.connect(_on_code_submitted)
	panel_contents.add_child(code_edit)

	_build_mode_panel()
	_build_clear_panel()
	if mobile_controls_enabled:
		_build_mobile_controls()
	_set_mobile_controls_visible(false)

	escape_fade_rect = ColorRect.new()
	escape_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	escape_fade_rect.color = Color(0, 0, 0, 1)
	escape_fade_rect.modulate.a = 0.0
	escape_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(escape_fade_rect)
	if clear_panel != null:
		clear_panel.move_to_front()
	if mode_panel != null:
		mode_panel.move_to_front()

func _build_mode_panel() -> void:
	mode_panel = PanelContainer.new()
	mode_panel.anchor_left = 0.5
	mode_panel.anchor_top = 0.5
	mode_panel.anchor_right = 0.5
	mode_panel.anchor_bottom = 0.5
	mode_panel.offset_left = -190
	mode_panel.offset_top = -120
	mode_panel.offset_right = 190
	mode_panel.offset_bottom = 120
	mode_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(mode_panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	mode_panel.add_child(content)

	var title := Label.new()
	title.text = "Map Select"
	content.add_child(title)

	mode_info_label = Label.new()
	mode_info_label.text = ""
	content.add_child(mode_info_label)

	fixed_mode_button = Button.new()
	fixed_mode_button.text = "Fixed Layout"
	fixed_mode_button.pressed.connect(_on_select_fixed_mode)
	content.add_child(fixed_mode_button)

	random_mode_button = Button.new()
	random_mode_button.text = "Random Layout"
	random_mode_button.pressed.connect(_on_select_random_mode)
	content.add_child(random_mode_button)

func _build_clear_panel() -> void:
	clear_panel = PanelContainer.new()
	clear_panel.visible = false
	clear_panel.anchor_left = 0.5
	clear_panel.anchor_top = 0.5
	clear_panel.anchor_right = 0.5
	clear_panel.anchor_bottom = 0.5
	clear_panel.offset_left = -210
	clear_panel.offset_top = -90
	clear_panel.offset_right = 210
	clear_panel.offset_bottom = 90
	clear_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(clear_panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	clear_panel.add_child(content)

	clear_title_label = Label.new()
	clear_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clear_title_label.text = "GAME CLEAR"
	content.add_child(clear_title_label)

	return_title_button = Button.new()
	return_title_button.text = "Return To Title"
	return_title_button.pressed.connect(_on_return_to_title_pressed)
	content.add_child(return_title_button)

func _build_mobile_controls() -> void:
	mobile_controls_root = Control.new()
	mobile_controls_root.name = "MobileControls"
	mobile_controls_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	mobile_controls_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(mobile_controls_root)

	mobile_move_hint = Label.new()
	mobile_move_hint.text = "Left drag: Move | Right drag: Look | LURE button"
	mobile_move_hint.anchor_left = 0.0
	mobile_move_hint.anchor_top = 1.0
	mobile_move_hint.anchor_right = 0.0
	mobile_move_hint.anchor_bottom = 1.0
	mobile_move_hint.offset_left = 16.0
	mobile_move_hint.offset_top = -96.0
	mobile_move_hint.offset_right = 320.0
	mobile_move_hint.offset_bottom = -64.0
	mobile_move_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mobile_controls_root.add_child(mobile_move_hint)

	mobile_run_button = Button.new()
	mobile_run_button.text = "RUN"
	mobile_run_button.focus_mode = Control.FOCUS_NONE
	mobile_run_button.mouse_filter = Control.MOUSE_FILTER_STOP
	mobile_run_button.anchor_left = 1.0
	mobile_run_button.anchor_top = 1.0
	mobile_run_button.anchor_right = 1.0
	mobile_run_button.anchor_bottom = 1.0
	mobile_run_button.offset_left = -220.0
	mobile_run_button.offset_top = -170.0
	mobile_run_button.offset_right = -120.0
	mobile_run_button.offset_bottom = -70.0
	mobile_run_button.button_down.connect(_on_mobile_run_button_down)
	mobile_run_button.button_up.connect(_on_mobile_run_button_up)
	mobile_controls_root.add_child(mobile_run_button)

	mobile_lure_button = Button.new()
	mobile_lure_button.text = "LURE"
	mobile_lure_button.focus_mode = Control.FOCUS_NONE
	mobile_lure_button.mouse_filter = Control.MOUSE_FILTER_STOP
	mobile_lure_button.anchor_left = 1.0
	mobile_lure_button.anchor_top = 1.0
	mobile_lure_button.anchor_right = 1.0
	mobile_lure_button.anchor_bottom = 1.0
	mobile_lure_button.offset_left = -165.0
	mobile_lure_button.offset_top = -280.0
	mobile_lure_button.offset_right = -65.0
	mobile_lure_button.offset_bottom = -180.0
	mobile_lure_button.pressed.connect(_on_mobile_lure_pressed)
	mobile_controls_root.add_child(mobile_lure_button)

	mobile_interact_button = Button.new()
	mobile_interact_button.text = "USE"
	mobile_interact_button.focus_mode = Control.FOCUS_NONE
	mobile_interact_button.mouse_filter = Control.MOUSE_FILTER_STOP
	mobile_interact_button.anchor_left = 1.0
	mobile_interact_button.anchor_top = 1.0
	mobile_interact_button.anchor_right = 1.0
	mobile_interact_button.anchor_bottom = 1.0
	mobile_interact_button.offset_left = -110.0
	mobile_interact_button.offset_top = -170.0
	mobile_interact_button.offset_right = -10.0
	mobile_interact_button.offset_bottom = -70.0
	mobile_interact_button.pressed.connect(_on_mobile_interact_pressed)
	mobile_controls_root.add_child(mobile_interact_button)

func _on_mobile_interact_pressed() -> void:
	if game_started:
		_handle_interact_action()

func _on_mobile_run_button_down() -> void:
	_set_mobile_run_pressed(true)

func _on_mobile_run_button_up() -> void:
	_set_mobile_run_pressed(false)

func _on_mobile_lure_pressed() -> void:
	if game_started:
		_try_trigger_lure()

func _set_mobile_run_pressed(pressed: bool) -> void:
	if player.has_method("set_mobile_run_pressed"):
		player.call("set_mobile_run_pressed", pressed)

func _set_mobile_controls_visible(visible: bool) -> void:
	if mobile_controls_root != null:
		mobile_controls_root.visible = visible
	_update_mobile_lure_button()

func _update_mobile_lure_button() -> void:
	if mobile_lure_button == null:
		return

	var can_use_lure := game_started and not game_cleared and not code_entry_open and not escape_sequence_running and not is_player_hidden
	can_use_lure = can_use_lure and lure_charges > 0 and lure_cooldown_timer <= 0.0
	mobile_lure_button.disabled = not can_use_lure
	if lure_cooldown_timer > 0.0:
		mobile_lure_button.text = "LURE..."
	else:
		mobile_lure_button.text = "LURE"

func _on_code_submitted(text: String) -> void:
	var typed_code := text.strip_edges().to_upper()
	if typed_code.length() != 3:
		terminal_info_label.text = "Code must be 3 letters."
		code_edit.grab_focus()
		return

	if _signature_from_code(typed_code) == required_signature:
		terminal_unlocked = true
		_update_status_text()
		_close_terminal_panel()
	else:
		terminal_info_label.text = "Incorrect code."
		code_edit.select_all()
		code_edit.grab_focus()

func _signature_from_letters(letters: Array[String]) -> String:
	var sorted_letters := letters.duplicate()
	sorted_letters.sort()
	return "".join(sorted_letters)

func _signature_from_code(code: String) -> String:
	var chars: Array[String] = []
	for index in code.length():
		chars.append(code.substr(index, 1))
	chars.sort()
	return "".join(chars)

func _set_player_controls(enabled: bool) -> void:
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", enabled)
	if not enabled:
		_set_mobile_run_pressed(false)

func _set_player_movement_enabled(enabled: bool) -> void:
	if player.has_method("set_movement_enabled"):
		player.call("set_movement_enabled", enabled)
	if not enabled:
		_set_mobile_run_pressed(false)

func _update_enemy_learning(delta: float) -> void:
	if patrol_enemy == null or game_cleared:
		return
	if is_player_hidden:
		return

	enemy_observe_timer += delta
	if enemy_observe_timer < ENEMY_OBSERVE_INTERVAL:
		return

	enemy_observe_timer = 0.0
	if patrol_enemy.has_method("observe_player_position"):
		patrol_enemy.call("observe_player_position", player.global_position)
	var player_planar_speed := Vector2(player.velocity.x, player.velocity.z).length()
	if player_planar_speed > 6.0 and patrol_enemy.has_method("investigate_sound"):
		patrol_enemy.call("investigate_sound", player.global_position, 0.35)

func _build_audio() -> void:
	bgm_player = AudioStreamPlayer.new()
	bgm_player.name = "BgmPlayer"
	bgm_player.stream = _load_bgm_stream()
	bgm_player.volume_db = -9.0
	bgm_player.pitch_scale = 1.0
	add_child(bgm_player)

	heartbeat_player = AudioStreamPlayer.new()
	heartbeat_player.name = "HeartbeatPlayer"
	heartbeat_player.stream = _load_heartbeat_stream()
	heartbeat_player.volume_db = -80.0
	heartbeat_player.pitch_scale = 1.0
	add_child(heartbeat_player)
	_unlock_audio_playback()

func _create_bgm_stream() -> AudioStreamWAV:
	var duration_sec := 4.0
	var sample_count := int(round(AUDIO_SAMPLE_RATE * duration_sec))
	var pcm_data := PackedByteArray()
	pcm_data.resize(sample_count * 2)

	for sample_index in sample_count:
		var t := float(sample_index) / float(AUDIO_SAMPLE_RATE)
		var lfo := 0.8 + 0.2 * sin(TAU * 0.15 * t)
		var tone := (
			sin(TAU * 110.0 * t) * 0.44 +
			sin(TAU * 164.81 * t) * 0.28 +
			sin(TAU * 220.0 * t) * 0.2 +
			sin(TAU * 329.63 * t) * 0.08
		) * lfo
		_append_pcm16_sample(pcm_data, sample_index, tone * 0.5)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = AUDIO_SAMPLE_RATE
	stream.stereo = false
	stream.data = pcm_data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream

func _create_heartbeat_stream() -> AudioStreamWAV:
	var duration_sec := 1.0
	var sample_count := int(round(AUDIO_SAMPLE_RATE * duration_sec))
	var pcm_data := PackedByteArray()
	pcm_data.resize(sample_count * 2)

	for sample_index in sample_count:
		var t := float(sample_index) / float(AUDIO_SAMPLE_RATE)
		var beat_a := exp(-pow((t - 0.08) / 0.032, 2.0))
		var beat_b := exp(-pow((t - 0.30) / 0.028, 2.0))
		var pulse := beat_a + beat_b * 0.88
		var carrier := sin(TAU * 68.0 * t) + sin(TAU * 95.0 * t) * 0.42
		var sample_value := pulse * carrier * 0.72
		_append_pcm16_sample(pcm_data, sample_index, sample_value)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = AUDIO_SAMPLE_RATE
	stream.stereo = false
	stream.data = pcm_data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream

func _append_pcm16_sample(buffer: PackedByteArray, sample_index: int, value: float) -> void:
	var clamped := clampf(value, -1.0, 1.0)
	var pcm16 := int(round(clamped * 32767.0))
	var byte_index := sample_index * 2
	buffer[byte_index] = pcm16 & 0xFF
	buffer[byte_index + 1] = (pcm16 >> 8) & 0xFF

func _update_audio_mix(delta: float) -> void:
	if bgm_player == null or heartbeat_player == null:
		return
	if not audio_unlocked:
		return

	var target_threat := _compute_audio_threat()
	audio_threat_level = move_toward(audio_threat_level, target_threat, delta * 2.2)

	var bgm_volume := lerpf(-9.0, -26.0, audio_threat_level)
	var bgm_pitch := lerpf(1.0, 1.08, audio_threat_level)
	if game_cleared:
		bgm_volume = -20.0
		bgm_pitch = 0.98
	bgm_player.volume_db = bgm_volume
	bgm_player.pitch_scale = bgm_pitch

	var heartbeat_volume := lerpf(-18.0, 4.0, audio_threat_level)
	var heartbeat_pitch := lerpf(0.95, 2.2, audio_threat_level)
	if not game_started or game_cleared:
		heartbeat_volume = -80.0
	if is_player_hidden:
		heartbeat_volume = minf(heartbeat_volume, -9.0)
	heartbeat_player.volume_db = heartbeat_volume
	heartbeat_player.pitch_scale = heartbeat_pitch

func _compute_audio_threat() -> float:
	if not game_started or patrol_enemy == null:
		return 0.0
	if game_cleared:
		return 0.0

	var to_player := player.global_position - patrol_enemy.global_position
	var flat_to_player := Vector3(to_player.x, 0.0, to_player.z)
	var distance := flat_to_player.length()
	var distance_factor := clampf(1.0 - (distance / AUDIO_NEAR_DISTANCE), 0.0, 1.0)
	var proximity_threat := pow(distance_factor, 0.7)
	var is_seen := patrol_enemy.has_method("is_target_visible") and bool(patrol_enemy.call("is_target_visible"))

	if distance <= AUDIO_CLOSE_DISTANCE:
		var close_bonus := clampf(1.0 - (distance / AUDIO_CLOSE_DISTANCE), 0.0, 1.0)
		proximity_threat = maxf(proximity_threat, 0.55 + close_bonus * 0.35)

	# If a wall is between player and enemy, keep heartbeat lower unless currently seen.
	if not is_seen and not _has_clear_line_to_enemy():
		proximity_threat *= 0.6

	var approach_factor := _enemy_approach_factor(flat_to_player)
	var threat := maxf(proximity_threat, proximity_threat * (0.6 + 0.4 * approach_factor))

	if is_seen:
		threat = maxf(threat, 0.78 + proximity_threat * 0.22)

	if patrol_enemy.has_method("is_chasing") and bool(patrol_enemy.call("is_chasing")):
		threat = maxf(threat, 0.72)

	# Learning still affects intensity slightly, but no longer dominates distance judgment.
	if patrol_enemy.has_method("get_learning_level"):
		var learning := float(patrol_enemy.call("get_learning_level"))
		threat = maxf(threat, proximity_threat * (0.2 + learning * 0.18))

	if is_player_hidden:
		threat *= 0.4

	return clampf(threat, 0.0, 1.0)

func _enemy_approach_factor(flat_to_player: Vector3) -> float:
	if flat_to_player.length_squared() <= 0.0001:
		return 1.0

	var enemy_velocity := patrol_enemy.velocity
	var enemy_velocity_flat := Vector3(enemy_velocity.x, 0.0, enemy_velocity.z)
	if enemy_velocity_flat.length_squared() <= 0.0001:
		return 0.0

	var to_player_dir := flat_to_player.normalized()
	var approach_speed := enemy_velocity_flat.dot(to_player_dir)
	return clampf(approach_speed / AUDIO_APPROACH_SPEED_REF, 0.0, 1.0)

func _has_clear_line_to_enemy() -> bool:
	var space_state := get_world_3d().direct_space_state
	var from := player.global_position + Vector3(0, 1.2, 0)
	var to := patrol_enemy.global_position + Vector3(0, 1.2, 0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid(), patrol_enemy.get_rid()]
	var hit := space_state.intersect_ray(query)
	return hit.is_empty()

func _is_audio_unlock_event(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).pressed
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventKey:
		return (event as InputEventKey).pressed and not (event as InputEventKey).echo
	return false

func _unlock_audio_playback() -> void:
	if bgm_player == null or heartbeat_player == null:
		return

	if not bgm_player.playing:
		bgm_player.play()
	if not heartbeat_player.playing:
		heartbeat_player.play()

	audio_unlocked = bgm_player.playing and heartbeat_player.playing

func _load_bgm_stream() -> AudioStream:
	if ResourceLoader.exists(EXTERNAL_BGM_PATH):
		var loaded := load(EXTERNAL_BGM_PATH)
		if loaded is AudioStream:
			return loaded as AudioStream
	return _create_bgm_stream()

func _load_heartbeat_stream() -> AudioStream:
	if ResourceLoader.exists(EXTERNAL_HEARTBEAT_PATH):
		var loaded := load(EXTERNAL_HEARTBEAT_PATH)
		if loaded is AudioStream:
			var stream := (loaded as AudioStream).duplicate()
			if stream is AudioStreamMP3:
				(stream as AudioStreamMP3).loop = true
			elif stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			elif stream is AudioStreamWAV:
				var wav_stream := stream as AudioStreamWAV
				wav_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav_stream.loop_begin = 0
			return stream
	return _create_heartbeat_stream()

func _get_nearby_locker_index() -> int:
	var nearest_index := -1
	var nearest_distance := INTERACT_DISTANCE
	for index in locker_interact_areas.size():
		var locker_area := locker_interact_areas[index]
		if not is_instance_valid(locker_area):
			continue
		var distance := player.global_position.distance_to(locker_area.global_position)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest_index = index
	return nearest_index

func _hide_in_locker(locker_index: int) -> void:
	if locker_index < 0 or locker_index >= locker_hide_points.size():
		return
	if patrol_enemy != null and patrol_enemy.has_method("is_chasing") and bool(patrol_enemy.call("is_chasing")):
		if patrol_enemy.has_method("is_target_visible") and bool(patrol_enemy.call("is_target_visible")):
			clear_label.text = "Too exposed to hide right now. Break line of sight first."
			return

	is_player_hidden = true
	hidden_locker_index = locker_index
	player.global_position = locker_hide_points[locker_index].global_position
	player.velocity = Vector3.ZERO
	_set_player_controls(true)
	_set_player_movement_enabled(false)
	if mobile_controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	clear_label.text = "Hidden in locker. Press E to leave."
	_update_status_text()

func _leave_locker() -> void:
	if not is_player_hidden:
		return

	is_player_hidden = false
	var previous_index := hidden_locker_index
	hidden_locker_index = -1

	if previous_index >= 0 and previous_index < locker_exit_points.size():
		player.global_position = locker_exit_points[previous_index].global_position
	player.velocity = Vector3.ZERO
	_set_player_controls(true)
	_set_player_movement_enabled(true)
	if not game_cleared and not code_entry_open:
		if mobile_controls_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	clear_label.text = "Left locker."
	_update_status_text()

func _get_nearby_lure_spot() -> Marker3D:
	var nearest: Marker3D = null
	var nearest_distance := LURE_INTERACT_DISTANCE
	for marker in lure_spot_markers:
		if not is_instance_valid(marker):
			continue
		var distance := player.global_position.distance_to(marker.global_position)
		if distance <= nearest_distance:
			nearest = marker
			nearest_distance = distance
	return nearest

func _try_trigger_lure() -> bool:
	if not game_started or game_cleared:
		return false
	if code_entry_open or escape_sequence_running:
		return false
	if is_player_hidden:
		return false
	if lure_charges <= 0:
		clear_label.text = "No lure charges left."
		return false
	if lure_cooldown_timer > 0.0:
		clear_label.text = "Lure cooling down..."
		return false

	var lure_marker := _get_nearby_lure_spot()
	if lure_marker == null:
		return false

	lure_charges -= 1
	lure_cooldown_timer = LURE_COOLDOWN
	clear_label.text = "Lure beacon triggered."

	if patrol_enemy != null and patrol_enemy.has_method("investigate_sound"):
		patrol_enemy.call("investigate_sound", lure_marker.global_position, 1.0)
	return true

func _update_lure_cooldown(delta: float) -> void:
	if lure_cooldown_timer > 0.0:
		lure_cooldown_timer = maxf(0.0, lure_cooldown_timer - delta)

func _update_hidden_locker_risk() -> void:
	if not is_player_hidden:
		return
	if hidden_locker_index < 0 or hidden_locker_index >= locker_hide_points.size():
		return
	if patrol_enemy == null:
		return
	if not patrol_enemy.has_method("is_searching"):
		return
	if not bool(patrol_enemy.call("is_searching")):
		return

	var locker_position := locker_hide_points[hidden_locker_index].global_position
	if patrol_enemy.global_position.distance_to(locker_position) <= 1.9:
		clear_label.text = "Enemy checked the locker."
		_on_player_caught()

func _on_return_to_title_pressed() -> void:
	_return_to_title()

func _return_to_title() -> void:
	if code_entry_open:
		_close_terminal_panel()

	game_started = false
	game_cleared = false
	escape_sequence_running = false
	is_player_hidden = false
	hidden_locker_index = -1
	audio_threat_level = 0.0

	_reset_runtime_state()
	_set_player_controls(false)
	_set_player_movement_enabled(false)
	if start_spawn != null:
		player.global_position = start_spawn.global_position
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_mode_select()

func _set_enemy_target_hidden(hidden: bool) -> void:
	if patrol_enemy != null and patrol_enemy.has_method("set_target_hidden"):
		patrol_enemy.call("set_target_hidden", hidden)

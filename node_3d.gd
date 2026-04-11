extends Node3D

const INTERACT_DISTANCE: float = 2.3
const ENEMY_OBSERVE_INTERVAL: float = 0.9
const STEALTH_PICKUP_DISTANCE: float = 2.6
const STEALTH_DURATION: float = 3.2
const STEALTH_COOLDOWN: float = 20.0
const BASE_STEALTH_CAPACITY: int = 2
const LETTER_POOL: Array[String] = [
	"A", "B", "C", "D", "E", "F", "G", "H",
	"J", "K", "L", "M", "N", "P", "R", "S",
	"T", "U", "V", "X", "Y", "Z"
]
const PICKUP_SCENE: PackedScene = preload("res://code_letter_pickup.tscn")
const ENEMY_SCENE: PackedScene = preload("res://patrol_enemy.tscn")
const PROCEDURAL_MAP_SCENE: PackedScene = preload("res://procedural_graybox_map.tscn")
const COMPLEX_MAP_SCENE: PackedScene = preload("res://procedural_complex_map.tscn")
const EXTERNAL_BGM_PATH: String = "res://MusMus-BGM-173.mp3"
const EXTERNAL_HEARTBEAT_PATH: String = "res://audio/heartbeat_loop.mp3"
const AUDIO_SAMPLE_RATE: int = 22050
const AUDIO_NEAR_DISTANCE: float = 20.0
const AUDIO_CLOSE_DISTANCE: float = 7.5
const AUDIO_APPROACH_SPEED_REF: float = 4.8
const AUDIO_UNLOCK_RETRY_INTERVAL: float = 0.45
const POWER_FUSE_REQUIRED: int = 3
const POWER_FUSE_INTERACT_DISTANCE: float = 2.45
const BLACKOUT_DURATION_MIN: float = 8.0
const BLACKOUT_DURATION_MAX: float = 13.0
const SECURITY_SWEEP_DURATION_MIN: float = 9.0
const SECURITY_SWEEP_DURATION_MAX: float = 15.0
const SHUTTER_DURATION_MIN: float = 10.0
const SHUTTER_DURATION_MAX: float = 16.0
const ONBOARDING_DURATION: float = 120.0
const FINALE_PRESSURE_DURATION: float = 18.0
const TERMINAL_ALARM_LOCKOUT: float = 14.0
const RUN_RECORD_CONFIG_PATH: String = "user://run_records.cfg"
const BUNDLED_JP_FONT: Font = preload("res://fonts/NotoSansJP-Regular.ttf")
const UI_FONT_NAMES_JP: Array[String] = [
	"Noto Sans CJK JP",
	"Noto Sans JP",
	"Hiragino Sans",
	"Hiragino Kaku Gothic ProN",
	"Yu Gothic UI",
	"Meiryo",
	"MS Gothic",
	"sans-serif"
]
const DIFFICULTY_ORDER: Array[String] = ["CASUAL", "NORMAL", "HARD"]
const DESIGN_STYLE_ORDER: Array[String] = ["CLASSIC", "HYBRID"]
const DIFFICULTY_LABELS: Dictionary = {
	"CASUAL": "カジュアル",
	"NORMAL": "ノーマル",
	"HARD": "ハード"
}
const DESIGN_STYLE_LABELS: Dictionary = {
	"CLASSIC": "クラシック（現行）",
	"HYBRID": "SFモジュラー（素材）"
}
const SPACE_KIT_GLB_BASE_PATH: String = "res://assets/kenney_modular-space-kit_1.0/Models/GLB format/"
const SURVIVOR_MODEL_PATH: String = "res://assets/kenney_animated-characters-survivors/Model/characterMedium.fbx"
const DIFFICULTY_SETTINGS: Dictionary = {
	"CASUAL": {
		"enemy_speed_mult": 0.88,
		"enemy_detection_mult": 0.9,
		"enemy_learning_mult": 0.8,
		"stealth_capacity_bonus": 1,
		"catches_limit": 6
	},
	"NORMAL": {
		"enemy_speed_mult": 1.0,
		"enemy_detection_mult": 1.0,
		"enemy_learning_mult": 1.0,
		"stealth_capacity_bonus": 0,
		"catches_limit": 5
	},
	"HARD": {
		"enemy_speed_mult": 1.14,
		"enemy_detection_mult": 1.12,
		"enemy_learning_mult": 1.2,
		"stealth_capacity_bonus": - 1,
		"catches_limit": 4
	}
}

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
var stealth_spot_markers: Array[Marker3D] = []
var stealth_spot_available: Array[bool] = []
var power_fuse_root: Node3D
var power_fuse_nodes: Array[Node3D] = []
var power_fuse_indicator_meshes: Array[MeshInstance3D] = []
var power_fuse_indicator_lights: Array[OmniLight3D] = []
var power_fuse_active: Array[bool] = []

var required_signature: String = ""
var collected_letters: Array[String] = []
var spawned_pickups: Array[CodeLetterPickup] = []
var patrol_enemy: PatrolEnemy
var enemy_observe_timer := 0.0
var is_player_hidden := false
var hidden_locker_index := -1
var stealth_charges := 0
var stealth_capacity := BASE_STEALTH_CAPACITY
var stealth_active := false
var stealth_timer := 0.0
var stealth_cooldown_timer := 0.0

var status_label: Label
var prompt_label: Label
var clear_label: Label
var objective_label: Label
var enemy_notice_label: Label
var ui_root: Control
var terminal_panel: PanelContainer
var terminal_info_label: Label
var code_edit: LineEdit
var terminal_letter_buttons: Array[Button] = []
var terminal_backspace_button: Button
var terminal_submit_button: Button
var escape_fade_rect: ColorRect

var mobile_controls_root: Control
var mobile_move_hint: Label
var mobile_run_button: Button
var mobile_lure_button: Button
var mobile_interact_button: Button

var mode_panel: PanelContainer
var mode_info_label: Label
var difficulty_option: OptionButton
var design_option: OptionButton
var fixed_mode_button: Button
var complex_mode_button: Button
var random_mode_button: Button
var clear_panel: PanelContainer
var clear_title_label: Label
var clear_stats_label: Label
var retry_run_button: Button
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
var audio_unlock_retry_timer := 0.0
var school_dressing_root: Node3D
var selected_difficulty: String = "NORMAL"
var selected_design_style: String = "HYBRID"
var current_layout_random := false
var current_layout_complex := false
var run_time_sec := 0.0
var catch_count := 0
var best_time_by_mode: Dictionary = {}
var facility_lights: Array[OmniLight3D] = []
var facility_light_base_visible: Array[bool] = []
var facility_light_base_energy: Array[float] = []
var sun_base_energy := 0.35
var blackout_active := false
var blackout_timer := 0.0
var blackout_next_timer := 0.0
var blackout_count := 0
var security_sweep_active := false
var security_sweep_timer := 0.0
var security_sweep_next_timer := 0.0
var security_sweep_count := 0
var shutter_active := false
var shutter_timer := 0.0
var shutter_next_timer := 0.0
var shutter_count := 0
var onboarding_active := false
var onboarding_timer := 0.0
var onboarding_step := 0
var first_run_tutorial_seen := false
var finale_pressure_triggered := false
var finale_pressure_active := false
var finale_pressure_timer := 0.0
var enemy_notice_timer := 0.0
var last_enemy_visible := false
var last_enemy_state := ""
var shutter_barrier_body: StaticBody3D
var shutter_candidate_points: Array[Dictionary] = []
var terminal_lockout_timer := 0.0
var terminal_failed_attempts := 0
var enemy_runtime_base_stats: Dictionary = {}
var asset_base_info_cache: Dictionary = {}
var passage_hint_root: Node3D
var ui_font_jp: Font
var ui_theme_jp: Theme
var ui_font_size := 18

func _ready() -> void:
	randomize()
	_build_audio()
	_build_ui()
	_setup_japanese_font_support()
	_configure_ui_layout_for_platform()
	_load_run_records()
	_set_player_controls(false)
	_show_mode_select()

func _process(delta: float) -> void:
	_sync_mobile_touch_exclusion_rect()
	_update_mobile_audio_unlock(delta)
	_update_audio_mix(delta)
	if not game_started:
		return
	if not game_cleared and not escape_sequence_running:
		run_time_sec += delta
	terminal_lockout_timer = maxf(0.0, terminal_lockout_timer - delta)
	_update_onboarding_flow(delta)
	_update_finale_pressure(delta)
	_update_enemy_notice(delta)
	_update_blackout_event(delta)
	_update_security_sweep_event(delta)
	_update_shutter_event(delta)
	_update_prompt_text()
	_update_enemy_learning(delta)
	_update_stealth_state(delta)
	_update_hidden_locker_risk()
	_update_status_text()

func _unhandled_input(event: InputEvent) -> void:
	if _is_audio_unlock_event(event):
		_request_audio_unlock()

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
			if _try_use_stealth():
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

	var stealth_spot_index := _get_nearby_stealth_spot_index()
	if stealth_spot_index >= 0:
		_collect_stealth_item(stealth_spot_index)
		return true

	var fuse_index := _get_nearby_power_fuse_index()
	if fuse_index >= 0:
		_activate_power_fuse(fuse_index)
		return true

	if _is_player_near_terminal():
		if not _is_power_restored():
			clear_label.text = "端末はオフラインです。先にブレーカーを復旧してください。"
			return true
		if not terminal_unlocked:
			terminal_unlocked = true
			clear_label.text = "出口端末を起動しました。もう一度 E で脱出できます。"
			_update_status_text()
			if patrol_enemy != null and patrol_enemy.has_method("investigate_sound"):
				patrol_enemy.call("investigate_sound", terminal_point.global_position, 0.7)
			return true
		_escape_game()
		return true

	return false
func _show_mode_select() -> void:
	game_started = false
	mode_panel.visible = true
	if clear_panel != null:
		clear_panel.visible = false
	if difficulty_option != null:
		difficulty_option.selected = max(0, DIFFICULTY_ORDER.find(selected_difficulty))
	if design_option != null:
		design_option.selected = max(0, DESIGN_STYLE_ORDER.find(selected_design_style))
	_refresh_mode_info_text()
	status_label.text = "まずステージを選択してください。"
	prompt_label.text = ""
	clear_label.text = ""
	_update_objective_text()
	_set_player_controls(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_mobile_controls_visible(false)

func _on_select_fixed_mode() -> void:
	_request_audio_unlock()
	_start_game(false, false)

func _on_select_complex_mode() -> void:
	_request_audio_unlock()
	_start_game(false, true)

func _on_select_random_mode() -> void:
	_request_audio_unlock()
	_start_game(true, false)

func _start_game(use_random_layout: bool, use_complex_fixed_layout: bool = false) -> void:
	if game_started:
		return

	_reset_runtime_state()
	current_layout_random = use_random_layout
	current_layout_complex = use_complex_fixed_layout and not use_random_layout
	_prepare_map(use_random_layout, current_layout_complex)
	if not _resolve_map_nodes():
		clear_label.text = "マップ初期化に失敗しました。"
		return
	_apply_abandoned_school_dressing()
	_apply_japanese_font_to_world_labels()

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

	_spawn_enemy()
	_set_enemy_target_hidden(false)
	_apply_selected_difficulty_to_session()
	_setup_power_fuses()
	_setup_blackout_system()
	_setup_security_sweep_system()
	_setup_shutter_system()
	clear_label.text = "ブレーカーを3つ復旧し、出口端末を起動して脱出しよう。難易度: %s / デザイン: %s" % [
		_difficulty_label(selected_difficulty),
		_design_style_label(selected_design_style)
	]
	_update_status_text()
	_update_objective_text()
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
	stealth_charges = 0
	stealth_capacity = BASE_STEALTH_CAPACITY
	stealth_active = false
	stealth_timer = 0.0
	stealth_cooldown_timer = 0.0
	stealth_spot_available.clear()
	run_time_sec = 0.0
	catch_count = 0
	blackout_count = 0
	blackout_timer = 0.0
	blackout_next_timer = 0.0
	security_sweep_count = 0
	security_sweep_timer = 0.0
	security_sweep_next_timer = 0.0
	shutter_count = 0
	onboarding_active = not first_run_tutorial_seen
	onboarding_timer = ONBOARDING_DURATION
	onboarding_step = 0
	finale_pressure_triggered = false
	finale_pressure_active = false
	finale_pressure_timer = 0.0
	enemy_notice_timer = 0.0
	last_enemy_visible = false
	last_enemy_state = ""
	shutter_timer = 0.0
	shutter_next_timer = 0.0
	shutter_candidate_points.clear()
	terminal_lockout_timer = 0.0
	terminal_failed_attempts = 0
	terminal_unlocked = false
	game_cleared = false
	code_entry_open = false
	escape_sequence_running = false
	audio_threat_level = 0.0
	_set_blackout_active(false)
	_set_security_sweep_active(false)
	_set_shutter_active(false)
	_clear_power_fuses()
	_clear_lighting_cache()
	asset_base_info_cache.clear()
	passage_hint_root = null
	enemy_runtime_base_stats.clear()
	prompt_label.text = ""
	clear_label.text = ""
	if enemy_notice_label != null:
		enemy_notice_label.text = ""
	if clear_panel != null:
		clear_panel.visible = false
	if clear_stats_label != null:
		clear_stats_label.text = ""
	if escape_fade_rect != null:
		escape_fade_rect.modulate.a = 0.0

func _prepare_map(use_random_layout: bool, use_complex_fixed_layout: bool = false) -> void:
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

	var existing_matches_requested := false
	if existing != null:
		if use_complex_fixed_layout:
			existing_matches_requested = (existing.scene_file_path == "res://procedural_complex_map.tscn")
		else:
			existing_matches_requested = (existing.scene_file_path == "res://graybox_map.tscn")

	if existing == null or not existing_matches_requested:
		if existing != null:
			existing.free()
		var fallback_scene: PackedScene = COMPLEX_MAP_SCENE if use_complex_fixed_layout else preload("res://graybox_map.tscn")
		var fallback_map := fallback_scene.instantiate() as Node3D
		if use_complex_fixed_layout and fallback_map.has_method("generate"):
			fallback_map.call("generate")
		fallback_map.name = "GrayboxMap"
		add_child(fallback_map)
		existing = fallback_map
	elif use_complex_fixed_layout and existing.has_method("generate"):
		existing.call("generate")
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
	stealth_spot_markers.clear()
	stealth_spot_available.clear()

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

	var stealth_spots_root := map_root.get_node_or_null("Landmarks/LureSpots")
	if stealth_spots_root != null:
		var stealth_nodes: Array[Node] = []
		for child in stealth_spots_root.get_children():
			if child is Node:
				stealth_nodes.append(child)
		_sort_nodes_by_name(stealth_nodes)
		for stealth_node in stealth_nodes:
			var stealth_point := stealth_node.get_node_or_null("LurePoint") as Marker3D
			if stealth_point != null:
				stealth_spot_markers.append(stealth_point)
				stealth_spot_available.append(true)

	if start_spawn == null or terminal_point == null:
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
	_set_base_geometry_visuals(true)

	_retheme_school_materials()
	_restyle_landmark_labels()
	_restyle_facility_lights()
	_decorate_exit_terminal_area()
	if selected_design_style == "HYBRID":
		_apply_space_modular_redesign(school_dressing_root)
		_build_gap_hint_markers(school_dressing_root)
	else:
		_add_abandoned_school_props(school_dressing_root)

func _retheme_school_materials() -> void:
	var use_hybrid_palette := selected_design_style == "HYBRID"
	var floor_material := _make_school_material(Color(0.16, 0.15, 0.14, 1.0), 0.97)
	var wall_material := _make_school_material(Color(0.36, 0.35, 0.33, 1.0), 0.93)
	var ceiling_material := _make_school_material(Color(0.21, 0.2, 0.19, 1.0), 0.95)
	var stripe_material := _make_school_material(Color(0.47, 0.38, 0.16, 1.0), 0.9)
	var rusty_gate_material := _make_school_material(Color(0.49, 0.2, 0.16, 1.0), 0.86, 0.1)
	var terminal_body_material := _make_school_material(Color(0.26, 0.28, 0.28, 1.0), 0.88, 0.12)
	var terminal_screen_material := _make_school_material(Color(0.06, 0.18, 0.15, 1.0), 0.45, 0.0, Color(0.08, 0.25, 0.21, 1.0), 0.65)
	if use_hybrid_palette:
		floor_material = _make_school_material(Color(0.11, 0.13, 0.17, 1.0), 0.95)
		wall_material = _make_school_material(Color(0.24, 0.29, 0.35, 1.0), 0.88, 0.06)
		ceiling_material = _make_school_material(Color(0.12, 0.15, 0.18, 1.0), 0.94)
		stripe_material = _make_school_material(Color(0.14, 0.44, 0.52, 1.0), 0.82, 0.12, Color(0.08, 0.35, 0.44, 1.0), 0.55)
		rusty_gate_material = _make_school_material(Color(0.2, 0.33, 0.39, 1.0), 0.78, 0.24)
		terminal_body_material = _make_school_material(Color(0.2, 0.28, 0.32, 1.0), 0.8, 0.2)
		terminal_screen_material = _make_school_material(Color(0.05, 0.2, 0.24, 1.0), 0.42, 0.0, Color(0.04, 0.42, 0.5, 1.0), 0.9)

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

func _set_base_geometry_visuals(visible: bool) -> void:
	if map_root == null:
		return

	var direct_mesh_paths := [
		"MapGeometry/Floor/MeshInstance3D",
		"MapGeometry/Ceiling/MeshInstance3D"
	]
	for mesh_path in direct_mesh_paths:
		var mesh := map_root.get_node_or_null(mesh_path) as VisualInstance3D
		if mesh != null:
			mesh.visible = visible

	var strips_root := map_root.get_node_or_null("MapGeometry/GuidanceStrips")
	if strips_root != null:
		for strip in strips_root.get_children():
			var strip_mesh := strip as VisualInstance3D
			if strip_mesh != null:
				strip_mesh.visible = visible

	for walls_path in ["MapGeometry/OuterWalls", "MapGeometry/InnerWalls"]:
		var walls_root := map_root.get_node_or_null(walls_path)
		if walls_root == null:
			continue
		for wall in walls_root.get_children():
			var wall_mesh := wall.get_node_or_null("MeshInstance3D") as VisualInstance3D
			if wall_mesh != null:
				wall_mesh.visible = visible

func _restyle_landmark_labels() -> void:
	var start_sign := map_root.get_node_or_null("Landmarks/StartArea/StartSign") as Label3D
	if start_sign != null:
		if selected_design_style == "HYBRID":
			start_sign.text = "区画 A-01"
			start_sign.modulate = Color(0.55, 0.9, 0.98, 1.0)
		else:
			start_sign.text = "旧校舎棟"
			start_sign.modulate = Color(0.78, 0.9, 0.78, 1.0)

	var exit_sign := map_root.get_node_or_null("Landmarks/ExitTerminalArea/ExitSign") as Label3D
	if exit_sign != null:
		if selected_design_style == "HYBRID":
			exit_sign.text = "出口端末"
			exit_sign.modulate = Color(0.92, 0.95, 1.0, 1.0)
		else:
			exit_sign.text = "出口端末"
			exit_sign.modulate = Color(0.95, 0.78, 0.7, 1.0)

	var locker_root := map_root.get_node_or_null("Landmarks/HideSpots")
	if locker_root != null:
		for locker in locker_root.get_children():
			var locker_label := locker.get_node_or_null("LockerLabel") as Label3D
			if locker_label != null:
				if selected_design_style == "HYBRID":
					locker_label.text = "シェルターポッド"
					locker_label.modulate = Color(0.78, 0.92, 1.0, 1.0)
				else:
					locker_label.text = "ロッカー"
					locker_label.modulate = Color(0.9, 0.86, 0.7, 1.0)

	var stealth_root := map_root.get_node_or_null("Landmarks/LureSpots")
	if stealth_root != null:
		for stealth_spot in stealth_root.get_children():
			var beacon_label := stealth_spot.get_node_or_null("BeaconLabel") as Label3D
			if beacon_label != null:
				if selected_design_style == "HYBRID":
					beacon_label.text = "ステルス補給"
					beacon_label.modulate = Color(0.62, 0.95, 1.0, 1.0)
				else:
					beacon_label.text = "ステルス補給"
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
		if selected_design_style == "HYBRID":
			light.light_color = Color(0.62, 0.9, 1.0, 1.0)
			if light_index % 6 == 0:
				light.visible = false
			elif light_index % 2 == 0:
				light.light_energy = 0.58 + randf() * 0.18
			else:
				light.visible = true
				light.light_energy = 0.38 + randf() * 0.14
		else:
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
		if selected_design_style == "HYBRID":
			sun.light_color = Color(0.36, 0.55, 0.66, 1.0)
			sun.light_energy = 0.14
		else:
			sun.light_color = Color(0.54, 0.62, 0.66, 1.0)
			sun.light_energy = 0.26

func _decorate_exit_terminal_area() -> void:
	if map_root == null or school_dressing_root == null or terminal_point == null:
		return

	var marker_root := Node3D.new()
	marker_root.name = "ExitTerminalMarker"
	school_dressing_root.add_child(marker_root)
	marker_root.global_position = terminal_point.global_position

	var accent := _make_school_material(Color(0.95, 0.53, 0.16, 1.0), 0.2, 0.15, Color(1.0, 0.52, 0.14, 1.0), 1.7)
	if selected_design_style == "HYBRID":
		accent = _make_school_material(Color(0.22, 0.74, 0.95, 1.0), 0.2, 0.2, Color(0.1, 0.8, 1.0, 1.0), 2.0)

	_add_prop_box(marker_root, "TerminalPadA", Vector3(0.0, 0.03, 1.4), Vector3(2.2, 0.06, 0.2), accent)
	_add_prop_box(marker_root, "TerminalPadB", Vector3(0.0, 0.03, -1.4), Vector3(2.2, 0.06, 0.2), accent)
	_add_prop_box(marker_root, "TerminalPadC", Vector3(1.4, 0.03, 0.0), Vector3(0.2, 0.06, 2.2), accent)
	_add_prop_box(marker_root, "TerminalPadD", Vector3(-1.4, 0.03, 0.0), Vector3(0.2, 0.06, 2.2), accent)

	_add_prop_box(marker_root, "BeaconPoleA", Vector3(1.25, 1.0, 0.0), Vector3(0.14, 2.0, 0.14), accent)
	_add_prop_box(marker_root, "BeaconPoleB", Vector3(-1.25, 1.0, 0.0), Vector3(0.14, 2.0, 0.14), accent)

	var terminal_marker_label := Label3D.new()
	terminal_marker_label.name = "TerminalMarkerLabel"
	terminal_marker_label.text = "出口端末"
	terminal_marker_label.position = Vector3(0.0, 2.35, 0.0)
	terminal_marker_label.modulate = Color(1, 0.96, 0.86, 1)
	if selected_design_style == "HYBRID":
		terminal_marker_label.modulate = Color(0.84, 0.96, 1.0, 1.0)
	marker_root.add_child(terminal_marker_label)

	var terminal_light := OmniLight3D.new()
	terminal_light.name = "TerminalMarkerLight"
	terminal_light.position = Vector3(0.0, 1.8, 0.0)
	terminal_light.omni_range = 8.5
	terminal_light.light_energy = 0.65
	terminal_light.light_color = Color(1.0, 0.62, 0.34, 1.0)
	if selected_design_style == "HYBRID":
		terminal_light.light_color = Color(0.4, 0.88, 1.0, 1.0)
	marker_root.add_child(terminal_light)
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
		{"pos": Vector3(-19.42, 1.8, 11.0), "yaw": - 90.0, "width": 4.8}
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

	var sign_a := _add_wall_sign(parent, "ClassSignA", "2-1 教室", Vector3(-3.6, 2.3, -19.38), 0.0, paper_material)
	if sign_a != null:
		sign_a.modulate = Color(0.9, 0.88, 0.8, 1.0)
	var sign_b := _add_wall_sign(parent, "ClassSignB", "理科室", Vector3(19.36, 2.2, -4.2), 90.0, paper_material)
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

func _apply_space_modular_redesign(parent: Node3D) -> void:
	var wall_detail_asset := SPACE_KIT_GLB_BASE_PATH + "template-wall-detail-a.glb"
	var gate_asset := SPACE_KIT_GLB_BASE_PATH + "gate-door-window.glb"
	var cables_asset := SPACE_KIT_GLB_BASE_PATH + "cables.glb"

	# Complex-fixed and random layouts keep base geometry visuals to avoid
	# floor/wall mismatch from heavy visual rebuilds.
	if current_layout_random or current_layout_complex:
		_apply_space_modular_random_overlay(parent, wall_detail_asset, gate_asset, cables_asset)
		return

	# Fixed map: rebuild visuals from collision geometry so map visuals and collision remain aligned.
	_set_base_geometry_visuals(false)

	var floor_asset := SPACE_KIT_GLB_BASE_PATH + "template-floor-big.glb"
	var wall_asset := SPACE_KIT_GLB_BASE_PATH + "template-wall.glb"

	var rebuilt_root := Node3D.new()
	rebuilt_root.name = "SpaceModularRebuiltMap"
	parent.add_child(rebuilt_root)

	_rebuild_space_floor_and_ceiling_from_geometry(rebuilt_root, floor_asset)
	_rebuild_space_walls_from_geometry(rebuilt_root, wall_asset)

	var accents_root := Node3D.new()
	accents_root.name = "SpaceAccentProps"
	rebuilt_root.add_child(accents_root)

	if start_spawn != null:
		_spawn_asset_instance(accents_root, wall_detail_asset, start_spawn.global_position + Vector3(0.0, 0.55, -1.95), 180.0, 0.16)
		_spawn_asset_grounded_instance(accents_root, SURVIVOR_MODEL_PATH, start_spawn.global_position + Vector3(1.7, 0.0, -1.2), 205.0, 0.68)

	if terminal_point != null:
		_spawn_asset_instance(accents_root, gate_asset, terminal_point.global_position + Vector3(0.0, 0.0, -2.2), 180.0, 0.24)

	for index in stealth_spot_markers.size():
		var lure_marker := stealth_spot_markers[index]
		_spawn_asset_instance(
			accents_root,
			wall_detail_asset,
			lure_marker.global_position + Vector3(0.0, 0.55, -0.9),
			float((index * 173) % 360),
			0.14
		)

	var marker_step := maxi(1, int(enemy_patrol_markers.size() / 7))
	for index in range(0, enemy_patrol_markers.size(), marker_step):
		var patrol_marker := enemy_patrol_markers[index]
		_spawn_asset_instance(accents_root, cables_asset, patrol_marker.global_position + Vector3(0.0, 2.75, 0.0), float((index * 43) % 360), 0.24)

func _apply_space_modular_random_overlay(
	parent: Node3D,
	wall_detail_asset: String,
	gate_asset: String,
	cables_asset: String
) -> void:
	# Random map: keep original geometry visible and only add lightweight accents.
	_set_base_geometry_visuals(true)
	var overlay_root := Node3D.new()
	overlay_root.name = "SpaceModularRandomOverlay"
	parent.add_child(overlay_root)

	if start_spawn != null:
		_spawn_asset_instance(overlay_root, wall_detail_asset, start_spawn.global_position + Vector3(0.0, 0.55, -1.8), 180.0, 0.15)
		_spawn_asset_grounded_instance(overlay_root, SURVIVOR_MODEL_PATH, start_spawn.global_position + Vector3(1.4, 0.0, -0.9), 195.0, 0.62)

	if terminal_point != null:
		_spawn_asset_instance(overlay_root, gate_asset, terminal_point.global_position + Vector3(0.0, 0.0, -2.0), 180.0, 0.22)

	for index in code_spot_markers.size():
		var marker := code_spot_markers[index]
		_spawn_asset_instance(
			overlay_root,
			wall_detail_asset,
			marker.global_position + Vector3(0.0, 0.48, -0.95),
			float((index * 131) % 360),
			0.12
		)

	var marker_step := maxi(1, int(enemy_patrol_markers.size() / 6))
	for index in range(0, enemy_patrol_markers.size(), marker_step):
		var patrol_marker := enemy_patrol_markers[index]
		_spawn_asset_instance(overlay_root, cables_asset, patrol_marker.global_position + Vector3(0.0, 2.65, 0.0), float((index * 57) % 360), 0.2)

func _build_gap_hint_markers(parent: Node3D) -> void:
	if map_root == null:
		return
	if passage_hint_root != null and is_instance_valid(passage_hint_root):
		passage_hint_root.free()

	passage_hint_root = Node3D.new()
	passage_hint_root.name = "PassageHints"
	parent.add_child(passage_hint_root)

	var passable_material := _make_school_material(
		Color(0.12, 0.74, 0.9, 1.0),
		0.22,
		0.0,
		Color(0.1, 0.8, 1.0, 1.0),
		2.2
	)
	var blocked_material := _make_school_material(
		Color(0.9, 0.23, 0.21, 1.0),
		0.25,
		0.0,
		Color(1.0, 0.2, 0.2, 1.0),
		2.0
	)

	var gaps := _collect_inner_wall_gaps()
	gaps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_passable := bool(a["passable"])
		var b_passable := bool(b["passable"])
		if a_passable != b_passable:
			return a_passable and not b_passable
		return float(a["width"]) > float(b["width"])
	)

	var marker_count := 0
	for gap in gaps:
		if marker_count >= 22:
			break
		var position: Vector3 = gap["position"]
		var width := float(gap["width"])
		var passable := bool(gap["passable"])
		var along_x := bool(gap["along_x"])
		_create_gap_hint_marker(
			passage_hint_root,
			position,
			width,
			passable,
			along_x,
			passable_material,
			blocked_material
		)
		marker_count += 1

func _collect_inner_wall_gaps() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var inner_root := map_root.get_node_or_null("MapGeometry/InnerWalls")
	if inner_root == null:
		return result

	var groups_along_x: Dictionary = {}
	var groups_along_z: Dictionary = {}
	for child in inner_root.get_children():
		var wall_body := child as Node3D
		if wall_body == null:
			continue
		var size := wall_body.scale.abs()
		if size.x >= size.z:
			var line_z := snappedf(wall_body.global_position.z, 0.05)
			var start_x := wall_body.global_position.x - size.x * 0.5
			var end_x := wall_body.global_position.x + size.x * 0.5
			_append_gap_interval(groups_along_x, line_z, start_x, end_x, true)
		else:
			var line_x := snappedf(wall_body.global_position.x, 0.05)
			var start_z := wall_body.global_position.z - size.z * 0.5
			var end_z := wall_body.global_position.z + size.z * 0.5
			_append_gap_interval(groups_along_z, line_x, start_z, end_z, false)

	_collect_gaps_from_groups(groups_along_x, result)
	_collect_gaps_from_groups(groups_along_z, result)
	return result

func _append_gap_interval(
	group_map: Dictionary,
	line_value: float,
	interval_start: float,
	interval_end: float,
	along_x: bool
) -> void:
	var key := str(line_value)
	if not group_map.has(key):
		group_map[key] = {
			"line": line_value,
			"along_x": along_x,
			"intervals": []
		}
	var group := group_map[key] as Dictionary
	var intervals := group["intervals"] as Array
	intervals.append({
		"start": minf(interval_start, interval_end),
		"end": maxf(interval_start, interval_end)
	})
	group["intervals"] = intervals
	group_map[key] = group

func _collect_gaps_from_groups(group_map: Dictionary, output: Array[Dictionary]) -> void:
	for key in group_map.keys():
		var group := group_map[key] as Dictionary
		var intervals := (group["intervals"] as Array).duplicate()
		if intervals.size() < 2:
			continue

		intervals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["start"]) < float(b["start"])
		)

		var merged: Array[Dictionary] = []
		for interval in intervals:
			var start := float(interval["start"])
			var end := float(interval["end"])
			if merged.is_empty():
				merged.append({"start": start, "end": end})
				continue
			var last := merged[merged.size() - 1]
			if start <= float(last["end"]) + 0.06:
				last["end"] = maxf(float(last["end"]), end)
				merged[merged.size() - 1] = last
			else:
				merged.append({"start": start, "end": end})

		if merged.size() < 2:
			continue

		var along_x := bool(group["along_x"])
		var line := float(group["line"])
		for index in merged.size() - 1:
			var gap_start := float(merged[index]["end"])
			var gap_end := float(merged[index + 1]["start"])
			var gap_width := gap_end - gap_start
			if gap_width < 0.28:
				continue

			var passable := gap_width >= 1.35
			var center := (gap_start + gap_end) * 0.5
			var marker_position := Vector3(center, 0.05, line) if along_x else Vector3(line, 0.05, center)
			output.append({
				"position": marker_position,
				"width": gap_width,
				"passable": passable,
				"along_x": along_x
			})

func _create_gap_hint_marker(
	parent: Node3D,
	world_position: Vector3,
	gap_width: float,
	passable: bool,
	along_x: bool,
	passable_material: Material,
	blocked_material: Material
) -> void:
	var marker := Node3D.new()
	marker.position = world_position
	parent.add_child(marker)

	var material := passable_material if passable else blocked_material
	var strip_len := clampf(gap_width * 0.65, 0.7, 2.6)
	var strip_size := Vector3(strip_len, 0.04, 0.2) if along_x else Vector3(0.2, 0.04, strip_len)
	_add_prop_box(marker, "Strip", Vector3(0.0, 0.02, 0.0), strip_size, material)

	var half_span := clampf(gap_width * 0.42, 0.35, 1.45)
	if along_x:
		_add_prop_box(marker, "PostL", Vector3(-half_span, 0.45, 0.0), Vector3(0.1, 0.9, 0.1), material)
		_add_prop_box(marker, "PostR", Vector3(half_span, 0.45, 0.0), Vector3(0.1, 0.9, 0.1), material)
	else:
		_add_prop_box(marker, "PostA", Vector3(0.0, 0.45, -half_span), Vector3(0.1, 0.9, 0.1), material)
		_add_prop_box(marker, "PostB", Vector3(0.0, 0.45, half_span), Vector3(0.1, 0.9, 0.1), material)

	var label := Label3D.new()
	label.text = "通行可" if passable else "通行不可"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 1.06, 0.0)
	label.modulate = Color(0.45, 0.95, 1.0, 1.0) if passable else Color(1.0, 0.46, 0.46, 1.0)
	marker.add_child(label)

func _rebuild_space_floor_and_ceiling_from_geometry(parent: Node3D, asset_path: String) -> void:
	if map_root == null:
		return

	var floor_body := map_root.get_node_or_null("MapGeometry/Floor") as Node3D
	var ceiling_body := map_root.get_node_or_null("MapGeometry/Ceiling") as Node3D
	if floor_body == null and ceiling_body == null:
		return

	var tile_span := 8.0
	if floor_body != null:
		_tile_asset_on_box_surface(parent, floor_body, asset_path, tile_span, 0.02, true)
	if ceiling_body != null:
		_tile_asset_on_box_surface(parent, ceiling_body, asset_path, tile_span, 0.02, false)

func _tile_asset_on_box_surface(
	parent: Node3D,
	box_body: Node3D,
	asset_path: String,
	tile_span: float,
	y_offset: float,
	place_on_top: bool
) -> void:
	var size := box_body.scale.abs()
	var half_x := size.x * 0.5
	var half_z := size.z * 0.5
	var half_y := size.y * 0.5
	var tile_height := 0.18
	var surface_y := box_body.global_position.y + (half_y if place_on_top else -half_y)
	var center_y := surface_y + (tile_height * 0.5 if place_on_top else -tile_height * 0.5)
	center_y += y_offset if place_on_top else -y_offset

	var x := -half_x + tile_span * 0.5
	while x <= half_x:
		var z := -half_z + tile_span * 0.5
		while z <= half_z:
			var world_pos := box_body.global_position + Vector3(x, center_y - box_body.global_position.y, z)
			var target_size := Vector3(tile_span, tile_height, tile_span)
			_spawn_asset_fitted(parent, asset_path, world_pos, target_size, 0.0)
			z += tile_span
		x += tile_span

func _rebuild_space_walls_from_geometry(parent: Node3D, asset_path: String) -> void:
	if map_root == null:
		return

	var wall_roots: Array[Node] = []
	var outer_root := map_root.get_node_or_null("MapGeometry/OuterWalls")
	var inner_root := map_root.get_node_or_null("MapGeometry/InnerWalls")
	if outer_root != null:
		wall_roots.append(outer_root)
	if inner_root != null:
		wall_roots.append(inner_root)

	for wall_root in wall_roots:
		for child in wall_root.get_children():
			var wall_body := child as Node3D
			if wall_body == null:
				continue
			_spawn_wall_assets_for_box(parent, wall_body, asset_path)

func _spawn_wall_assets_for_box(parent: Node3D, wall_body: Node3D, asset_path: String) -> void:
	var size := wall_body.scale.abs()
	var length_is_x := size.x >= size.z
	var thickness := size.z if length_is_x else size.x
	var full_length := size.x if length_is_x else size.z
	var chunk_length := 7.5
	var axis_yaw := _wall_yaw_for_axis(asset_path, length_is_x)

	var chunk_count := maxi(1, int(ceil(full_length / chunk_length)))
	for chunk_index in chunk_count:
		var t := (float(chunk_index) + 0.5) / float(chunk_count)
		var local_offset := -full_length * 0.5 + t * full_length
		var center := wall_body.global_position
		if length_is_x:
			center.x += local_offset
		else:
			center.z += local_offset

		var segment_length := full_length / float(chunk_count)
		var target_size := Vector3(segment_length, size.y, thickness) if length_is_x else Vector3(thickness, size.y, segment_length)
		_spawn_asset_fitted(parent, asset_path, center, target_size, axis_yaw)

func _wall_yaw_for_axis(asset_path: String, length_is_x: bool) -> float:
	var base_size := _get_asset_base_size(asset_path)
	var long_axis_is_x := base_size.x >= base_size.z
	if length_is_x:
		return 0.0 if long_axis_is_x else 90.0
	return 90.0 if long_axis_is_x else 0.0

func _spawn_asset_fitted(
	parent: Node3D,
	asset_path: String,
	world_position: Vector3,
	target_size: Vector3,
	yaw_degrees: float
) -> Node3D:
	if not ResourceLoader.exists(asset_path):
		return null

	var packed_scene := load(asset_path) as PackedScene
	if packed_scene == null:
		return null

	var instance_node := packed_scene.instantiate()
	var instance_3d := instance_node as Node3D
	if instance_3d == null:
		instance_node.free()
		return null

	parent.add_child(instance_3d)
	var base_size := _get_asset_base_size(asset_path)
	var yaw_is_quarter_turn := absf(fposmod(yaw_degrees, 180.0) - 90.0) <= 0.01
	var base_x := base_size.z if yaw_is_quarter_turn else base_size.x
	var base_z := base_size.x if yaw_is_quarter_turn else base_size.z
	var base_y := base_size.y

	instance_3d.scale = Vector3(
		maxf(0.02, target_size.x / maxf(0.01, base_x)),
		maxf(0.02, target_size.y / maxf(0.01, base_y)),
		maxf(0.02, target_size.z / maxf(0.01, base_z))
	)
	var local_center := _get_asset_base_center(asset_path)
	var scaled_center := Vector3(
		local_center.x * instance_3d.scale.x,
		local_center.y * instance_3d.scale.y,
		local_center.z * instance_3d.scale.z
	)
	var rotated_center := scaled_center.rotated(Vector3.UP, deg_to_rad(yaw_degrees))
	instance_3d.global_position = world_position - rotated_center
	instance_3d.global_rotation = Vector3(0.0, deg_to_rad(yaw_degrees), 0.0)
	_disable_collisions_recursive(instance_3d)
	return instance_3d

func _get_asset_base_size(asset_path: String) -> Vector3:
	var info := _get_asset_base_info(asset_path)
	var size_value: Variant = info.get("size", Vector3.ONE)
	return size_value as Vector3

func _get_asset_base_center(asset_path: String) -> Vector3:
	var info := _get_asset_base_info(asset_path)
	var center_value: Variant = info.get("center", Vector3.ZERO)
	return center_value as Vector3

func _get_asset_base_info(asset_path: String) -> Dictionary:
	if asset_base_info_cache.has(asset_path):
		return asset_base_info_cache[asset_path] as Dictionary

	if not ResourceLoader.exists(asset_path):
		return {"size": Vector3.ONE, "center": Vector3.ZERO, "min": Vector3.ZERO}
	var packed_scene := load(asset_path) as PackedScene
	if packed_scene == null:
		return {"size": Vector3.ONE, "center": Vector3.ZERO, "min": Vector3.ZERO}
	var instance := packed_scene.instantiate() as Node3D
	if instance == null:
		return {"size": Vector3.ONE, "center": Vector3.ZERO, "min": Vector3.ZERO}

	var bounds := {
		"found": false,
		"min": Vector3(INF, INF, INF),
		"max": Vector3(-INF, -INF, -INF)
	}
	_accumulate_mesh_bounds(instance, Transform3D.IDENTITY, bounds)
	var size := Vector3.ONE
	var center := Vector3.ZERO
	var min_point := Vector3.ZERO
	if bool(bounds["found"]):
		size = (bounds["max"] as Vector3) - (bounds["min"] as Vector3)
		size.x = maxf(size.x, 0.01)
		size.y = maxf(size.y, 0.01)
		size.z = maxf(size.z, 0.01)
		center = ((bounds["min"] as Vector3) + (bounds["max"] as Vector3)) * 0.5
		min_point = bounds["min"] as Vector3
	instance.free()
	var info := {"size": size, "center": center, "min": min_point}
	asset_base_info_cache[asset_path] = info
	return info

func _accumulate_mesh_bounds(node: Node3D, parent_transform: Transform3D, bounds: Dictionary) -> void:
	var world_transform := parent_transform * node.transform

	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var local_aabb := mesh_instance.get_aabb()
			var corners := [
				local_aabb.position,
				local_aabb.position + Vector3(local_aabb.size.x, 0, 0),
				local_aabb.position + Vector3(0, local_aabb.size.y, 0),
				local_aabb.position + Vector3(0, 0, local_aabb.size.z),
				local_aabb.position + Vector3(local_aabb.size.x, local_aabb.size.y, 0),
				local_aabb.position + Vector3(local_aabb.size.x, 0, local_aabb.size.z),
				local_aabb.position + Vector3(0, local_aabb.size.y, local_aabb.size.z),
				local_aabb.position + local_aabb.size
			]
			for corner in corners:
				var world_corner: Vector3 = world_transform * corner
				if not bool(bounds["found"]):
					bounds["found"] = true
					bounds["min"] = world_corner
					bounds["max"] = world_corner
				else:
					var min_v := bounds["min"] as Vector3
					var max_v := bounds["max"] as Vector3
					min_v.x = minf(min_v.x, world_corner.x)
					min_v.y = minf(min_v.y, world_corner.y)
					min_v.z = minf(min_v.z, world_corner.z)
					max_v.x = maxf(max_v.x, world_corner.x)
					max_v.y = maxf(max_v.y, world_corner.y)
					max_v.z = maxf(max_v.z, world_corner.z)
					bounds["min"] = min_v
					bounds["max"] = max_v

	for child in node.get_children():
		if child is Node3D:
			_accumulate_mesh_bounds(child as Node3D, world_transform, bounds)

func _spawn_asset_instance(
	parent: Node3D,
	asset_path: String,
	world_position: Vector3,
	yaw_degrees: float,
	uniform_scale: float
) -> Node3D:
	if not ResourceLoader.exists(asset_path):
		return null

	var packed_scene := load(asset_path) as PackedScene
	if packed_scene == null:
		return null

	var instance_node := packed_scene.instantiate()
	var instance_3d := instance_node as Node3D
	if instance_3d == null:
		instance_node.free()
		return null

	parent.add_child(instance_3d)
	instance_3d.global_position = world_position
	instance_3d.global_rotation = Vector3(0.0, deg_to_rad(yaw_degrees), 0.0)
	instance_3d.scale = Vector3.ONE * uniform_scale
	_disable_collisions_recursive(instance_3d)
	return instance_3d

func _spawn_asset_grounded_instance(
	parent: Node3D,
	asset_path: String,
	ground_position: Vector3,
	yaw_degrees: float,
	uniform_scale: float
) -> Node3D:
	var instance := _spawn_asset_instance(parent, asset_path, ground_position, yaw_degrees, uniform_scale)
	if instance == null:
		return null
	var info := _get_asset_base_info(asset_path)
	var min_local: Vector3 = info.get("min", Vector3.ZERO)
	var world_bottom := min_local.y * uniform_scale
	instance.global_position.y = ground_position.y - world_bottom
	return instance

func _disable_collisions_recursive(node: Node) -> void:
	if node is CollisionObject3D:
		var collision_object := node as CollisionObject3D
		collision_object.collision_layer = 0
		collision_object.collision_mask = 0
	if node is CollisionShape3D:
		var collision_shape := node as CollisionShape3D
		collision_shape.disabled = true
	for child in node.get_children():
		_disable_collisions_recursive(child)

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
	if patrol_enemy.has_method("is_target_visible"):
		last_enemy_visible = bool(patrol_enemy.call("is_target_visible"))
	if patrol_enemy.has_method("get_state_name"):
		last_enemy_state = String(patrol_enemy.call("get_state_name"))
	_move_enemy_spawn_to_exit_if_needed()

func _move_enemy_spawn_to_exit_if_needed() -> void:
	if not (current_layout_random or current_layout_complex):
		return
	if patrol_enemy == null or terminal_point == null:
		return
	if patrol_enemy.has_method("warp_to_nearest_patrol"):
		patrol_enemy.call("warp_to_nearest_patrol", terminal_point.global_position)

func _apply_selected_difficulty_to_session() -> void:
	var settings := _selected_difficulty_settings()
	stealth_capacity = max(1, BASE_STEALTH_CAPACITY + int(settings.get("stealth_capacity_bonus", 0)))
	stealth_charges = mini(stealth_charges, stealth_capacity)
	if patrol_enemy == null:
		return

	var speed_mult := float(settings.get("enemy_speed_mult", 1.0))
	var detection_mult := float(settings.get("enemy_detection_mult", 1.0))
	var learning_mult := float(settings.get("enemy_learning_mult", 1.0))

	patrol_enemy.patrol_speed *= speed_mult
	patrol_enemy.patrol_speed_max *= speed_mult
	patrol_enemy.search_speed *= speed_mult
	patrol_enemy.search_speed_max *= speed_mult
	patrol_enemy.chase_speed *= speed_mult
	patrol_enemy.chase_speed_max *= speed_mult
	patrol_enemy.detection_range *= detection_mult
	patrol_enemy.detection_range_max *= detection_mult
	patrol_enemy.sound_hearing_range *= detection_mult
	patrol_enemy.learning_gain_seen_per_second *= learning_mult
	patrol_enemy.learning_gain_route_repeat *= learning_mult
	patrol_enemy.learning_gain_letter_pickup *= learning_mult
	patrol_enemy.learning_gain_catch *= learning_mult
	_cache_enemy_runtime_base_stats()
	_refresh_enemy_runtime_modifiers()

func _clear_power_fuses() -> void:
	if power_fuse_root != null and is_instance_valid(power_fuse_root):
		power_fuse_root.free()
	power_fuse_root = null
	power_fuse_nodes.clear()
	power_fuse_indicator_meshes.clear()
	power_fuse_indicator_lights.clear()
	power_fuse_active.clear()

func _setup_power_fuses() -> void:
	_clear_power_fuses()
	if map_root == null:
		return

	power_fuse_root = Node3D.new()
	power_fuse_root.name = "PowerFuseSpots"
	map_root.add_child(power_fuse_root)

	var candidate_points: Array[Vector3] = []
	for marker in code_spot_markers:
		candidate_points.append(marker.global_position)
	for marker in stealth_spot_markers:
		candidate_points.append(marker.global_position)
	for marker in locker_hide_points:
		candidate_points.append(marker.global_position)
	for marker in enemy_patrol_markers:
		candidate_points.append(marker.global_position)

	var scored_points: Array[Dictionary] = []
	var start_position := start_spawn.global_position if start_spawn != null else Vector3.ZERO
	var terminal_position := terminal_point.global_position if terminal_point != null else Vector3.ZERO
	for point in candidate_points:
		var score := point.distance_to(start_position) * 0.55 + point.distance_to(terminal_position) * 0.85 + randf() * 3.0
		scored_points.append({"point": point, "score": score})

	scored_points.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)

	var selected_points: Array[Vector3] = []
	for entry in scored_points:
		if selected_points.size() >= POWER_FUSE_REQUIRED:
			break
		var point: Vector3 = entry["point"]
		var too_close := false
		for selected in selected_points:
			if selected.distance_to(point) < 5.0:
				too_close = true
				break
		if not too_close:
			selected_points.append(point)

	for entry in scored_points:
		if selected_points.size() >= POWER_FUSE_REQUIRED:
			break
		var point: Vector3 = entry["point"]
		if not selected_points.has(point):
			selected_points.append(point)

	for index in selected_points.size():
		_create_power_fuse(index, selected_points[index])

func _create_power_fuse(index: int, world_position: Vector3) -> void:
	if power_fuse_root == null:
		return

	var fuse_node := Node3D.new()
	fuse_node.name = "PowerFuse%02d" % index
	fuse_node.global_position = world_position + Vector3(0.0, 0.02, 0.0)
	power_fuse_root.add_child(fuse_node)

	var box_material := _make_school_material(Color(0.24, 0.24, 0.22, 1.0), 0.9, 0.12)
	var panel_material := _make_school_material(Color(0.08, 0.1, 0.12, 1.0), 0.7)
	var inactive_material := _make_school_material(Color(0.5, 0.12, 0.12, 1.0), 0.35, 0.0, Color(0.6, 0.12, 0.12, 1.0), 1.1)

	_add_prop_box(fuse_node, "Cabinet", Vector3(0.0, 0.9, 0.0), Vector3(0.9, 1.8, 0.55), box_material)
	_add_prop_box(fuse_node, "Panel", Vector3(0.0, 1.02, 0.29), Vector3(0.65, 1.25, 0.05), panel_material)
	var indicator_mesh := _add_prop_box(fuse_node, "Indicator", Vector3(0.0, 1.62, 0.33), Vector3(0.16, 0.16, 0.04), inactive_material)
	var label := Label3D.new()
	label.name = "FuseLabel"
	label.text = "ブレーカー %d" % (index + 1)
	label.position = Vector3(0.0, 2.05, 0.02)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fuse_node.add_child(label)

	var indicator_light := OmniLight3D.new()
	indicator_light.name = "IndicatorLight"
	indicator_light.position = Vector3(0.0, 1.62, 0.52)
	indicator_light.light_color = Color(1.0, 0.23, 0.2, 1.0)
	indicator_light.light_energy = 1.7
	indicator_light.omni_range = 3.1
	fuse_node.add_child(indicator_light)

	power_fuse_nodes.append(fuse_node)
	power_fuse_indicator_meshes.append(indicator_mesh)
	power_fuse_indicator_lights.append(indicator_light)
	power_fuse_active.append(false)

func _power_fuse_active_count() -> int:
	var count := 0
	for active in power_fuse_active:
		if active:
			count += 1
	return count

func _is_power_restored() -> bool:
	if power_fuse_nodes.is_empty():
		return true
	return _power_fuse_active_count() >= min(POWER_FUSE_REQUIRED, power_fuse_nodes.size())

func _get_nearby_power_fuse_index() -> int:
	if power_fuse_nodes.is_empty():
		return -1
	var nearest_index := -1
	var nearest_distance := POWER_FUSE_INTERACT_DISTANCE
	for index in power_fuse_nodes.size():
		if power_fuse_active[index]:
			continue
		var fuse_node := power_fuse_nodes[index]
		if not is_instance_valid(fuse_node):
			continue
		var distance := player.global_position.distance_to(fuse_node.global_position)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest_index = index
	return nearest_index

func _activate_power_fuse(index: int) -> void:
	if index < 0 or index >= power_fuse_active.size():
		return
	if power_fuse_active[index]:
		return

	power_fuse_active[index] = true

	if index < power_fuse_indicator_meshes.size():
		var indicator_mesh := power_fuse_indicator_meshes[index]
		if is_instance_valid(indicator_mesh):
			indicator_mesh.material_override = _make_school_material(
				Color(0.18, 0.58, 0.22, 1.0),
				0.3,
				0.0,
				Color(0.2, 0.8, 0.24, 1.0),
				1.45
			)

	if index < power_fuse_indicator_lights.size():
		var indicator_light := power_fuse_indicator_lights[index]
		if is_instance_valid(indicator_light):
			indicator_light.light_color = Color(0.2, 1.0, 0.34, 1.0)
			indicator_light.light_energy = 2.4

	var active_count := _power_fuse_active_count()
	clear_label.text = "ブレーカー復旧 (%d/%d)。" % [active_count, POWER_FUSE_REQUIRED]

	if patrol_enemy != null and patrol_enemy.has_method("investigate_sound"):
		patrol_enemy.call("investigate_sound", power_fuse_nodes[index].global_position, 0.9)

	if _is_power_restored():
		clear_label.text = "施設電源が復旧。端末がオンラインになった。"

func _clear_lighting_cache() -> void:
	facility_lights.clear()
	facility_light_base_visible.clear()
	facility_light_base_energy.clear()
	sun_base_energy = 0.35

func _cache_lighting_state() -> void:
	_clear_lighting_cache()
	if map_root == null:
		return
	var light_root := map_root.get_node_or_null("FacilityLights")
	if light_root != null:
		for child in light_root.get_children():
			var light := child as OmniLight3D
			if light == null:
				continue
			facility_lights.append(light)
			facility_light_base_visible.append(light.visible)
			facility_light_base_energy.append(light.light_energy)

	var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		sun_base_energy = sun.light_energy

func _setup_blackout_system() -> void:
	blackout_active = false
	blackout_timer = 0.0
	blackout_count = 0
	_cache_lighting_state()
	_schedule_next_blackout()
	_set_blackout_active(false)

func _setup_security_sweep_system() -> void:
	security_sweep_active = false
	security_sweep_timer = 0.0
	security_sweep_count = 0
	_schedule_next_security_sweep()
	_set_security_sweep_active(false)

func _setup_shutter_system() -> void:
	shutter_active = false
	shutter_timer = 0.0
	shutter_count = 0
	shutter_candidate_points = _build_shutter_candidate_points()
	_schedule_next_shutter()
	_set_shutter_active(false)

func _schedule_next_blackout() -> void:
	var min_interval := 55.0
	var max_interval := 80.0
	if selected_difficulty == "CASUAL":
		min_interval = 72.0
		max_interval = 98.0
	elif selected_difficulty == "HARD":
		min_interval = 40.0
		max_interval = 64.0
	blackout_next_timer = randf_range(min_interval, max_interval)

func _update_blackout_event(delta: float) -> void:
	if game_cleared or escape_sequence_running:
		return
	if onboarding_active:
		return
	if not _is_power_restored():
		return

	if blackout_active:
		blackout_timer = maxf(0.0, blackout_timer - delta)
		if blackout_timer <= 0.0:
			_set_blackout_active(false)
			clear_label.text = "停電が復旧した。"
			_schedule_next_blackout()
		return

	if code_entry_open:
		return

	blackout_next_timer -= delta
	if blackout_next_timer > 0.0:
		return

	blackout_count += 1
	_set_blackout_active(true)
	var duration_mult := 1.0
	if selected_difficulty == "CASUAL":
		duration_mult = 0.85
	elif selected_difficulty == "HARD":
		duration_mult = 1.2
	blackout_timer = randf_range(BLACKOUT_DURATION_MIN, BLACKOUT_DURATION_MAX) * duration_mult
	clear_label.text = "停電発生。敵の探索圧が上昇。"

func _schedule_next_security_sweep() -> void:
	var min_interval := 68.0
	var max_interval := 102.0
	if selected_difficulty == "CASUAL":
		min_interval = 82.0
		max_interval = 118.0
	elif selected_difficulty == "HARD":
		min_interval = 48.0
		max_interval = 82.0
	security_sweep_next_timer = randf_range(min_interval, max_interval)

func _update_security_sweep_event(delta: float) -> void:
	if game_cleared or escape_sequence_running:
		return
	if onboarding_active:
		return
	if not _is_power_restored():
		return

	if security_sweep_active:
		security_sweep_timer = maxf(0.0, security_sweep_timer - delta)
		if security_sweep_timer <= 0.0:
			_set_security_sweep_active(false)
			clear_label.text = "警備巡回が終了。"
			_schedule_next_security_sweep()
		return

	if code_entry_open:
		return

	security_sweep_next_timer -= delta
	if security_sweep_next_timer > 0.0:
		return

	security_sweep_count += 1
	_set_security_sweep_active(true)
	var duration_mult := 1.0
	if selected_difficulty == "CASUAL":
		duration_mult = 0.85
	elif selected_difficulty == "HARD":
		duration_mult = 1.18
	security_sweep_timer = randf_range(SECURITY_SWEEP_DURATION_MIN, SECURITY_SWEEP_DURATION_MAX) * duration_mult
	clear_label.text = "警備巡回中。敵の圧力上昇。"
	if patrol_enemy != null and patrol_enemy.has_method("investigate_sound"):
		patrol_enemy.call("investigate_sound", player.global_position, 0.8)

func _build_shutter_candidate_points() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if enemy_patrol_markers.size() < 2:
		return result

	for index in enemy_patrol_markers.size() - 1:
		var from_marker := enemy_patrol_markers[index]
		var to_marker := enemy_patrol_markers[index + 1]
		if from_marker == null or to_marker == null:
			continue
		var from_pos := from_marker.global_position
		var to_pos := to_marker.global_position
		var segment := to_pos - from_pos
		segment.y = 0.0
		var segment_len := segment.length()
		if segment_len < 2.3 or segment_len > 9.8:
			continue

		var axis := "x" if absf(segment.x) >= absf(segment.z) else "z"
		var mid := (from_pos + to_pos) * 0.5
		mid.y = 0.01

		var too_close := false
		for entry in result:
			var existing_mid: Vector3 = entry["position"]
			if existing_mid.distance_to(mid) < 3.8:
				too_close = true
				break
		if too_close:
			continue

		result.append({"position": mid, "axis": axis})

	return result

func _schedule_next_shutter() -> void:
	var min_interval := 62.0
	var max_interval := 98.0
	if selected_difficulty == "CASUAL":
		min_interval = 78.0
		max_interval = 118.0
	elif selected_difficulty == "HARD":
		min_interval = 46.0
		max_interval = 78.0
	shutter_next_timer = randf_range(min_interval, max_interval)

func _update_shutter_event(delta: float) -> void:
	if game_cleared or escape_sequence_running:
		return
	if onboarding_active:
		return
	if not _is_power_restored():
		return
	if shutter_candidate_points.is_empty():
		return

	if shutter_active:
		shutter_timer = maxf(0.0, shutter_timer - delta)
		if shutter_timer <= 0.0:
			_set_shutter_active(false)
			clear_label.text = "シャッターが開いた。"
			_schedule_next_shutter()
		return

	if code_entry_open:
		return

	shutter_next_timer -= delta
	if shutter_next_timer > 0.0:
		return

	var candidate := _pick_shutter_candidate()
	if candidate.is_empty():
		_schedule_next_shutter()
		return

	_create_shutter_barrier(candidate)
	shutter_count += 1
	shutter_timer = randf_range(SHUTTER_DURATION_MIN, SHUTTER_DURATION_MAX)
	if selected_difficulty == "CASUAL":
		shutter_timer *= 0.85
	elif selected_difficulty == "HARD":
		shutter_timer *= 1.15
	_set_shutter_active(true)
	clear_label.text = "非常シャッター作動。迂回しよう。"

func _pick_shutter_candidate() -> Dictionary:
	if shutter_candidate_points.is_empty():
		return {}
	var player_position := player.global_position
	var candidates: Array[Dictionary] = []
	for entry in shutter_candidate_points:
		var pos: Vector3 = entry["position"]
		if pos.distance_to(player_position) >= 4.0:
			candidates.append(entry)
	if candidates.is_empty():
		return {}
	return candidates[int(randi() % candidates.size())]

func _create_shutter_barrier(candidate: Dictionary) -> void:
	_clear_shutter_barrier()
	if map_root == null:
		return

	var body := StaticBody3D.new()
	body.name = "EventShutterBarrier"
	body.collision_layer = 1
	body.collision_mask = 0
	var position: Vector3 = candidate["position"]
	body.global_position = position + Vector3(0.0, 1.1, 0.0)
	map_root.add_child(body)

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	var axis := String(candidate["axis"])
	if axis == "x":
		box_shape.size = Vector3(0.5, 2.2, 4.8)
	else:
		box_shape.size = Vector3(4.8, 2.2, 0.5)
	shape.shape = box_shape
	body.add_child(shape)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_shape.size
	mesh.mesh = box_mesh
	mesh.material_override = _make_school_material(Color(0.83, 0.22, 0.2, 1.0), 0.42, 0.08, Color(1.0, 0.2, 0.18, 1.0), 1.15)
	body.add_child(mesh)

	var label := Label3D.new()
	label.name = "ShutterLabel"
	label.text = "封鎖中"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 1.45, 0.0)
	body.add_child(label)

	shutter_barrier_body = body

func _clear_shutter_barrier() -> void:
	if shutter_barrier_body != null and is_instance_valid(shutter_barrier_body):
		shutter_barrier_body.free()
	shutter_barrier_body = null

func _set_shutter_active(active: bool) -> void:
	shutter_active = active
	if not shutter_active:
		_clear_shutter_barrier()

func _set_blackout_active(active: bool) -> void:
	blackout_active = active

	for index in facility_lights.size():
		var light := facility_lights[index]
		if not is_instance_valid(light):
			continue
		if blackout_active:
			light.visible = false
			light.light_energy = 0.01
		else:
			light.visible = facility_light_base_visible[index]
			light.light_energy = facility_light_base_energy[index]

	var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		if blackout_active:
			sun.light_energy = sun_base_energy * 0.08
		else:
			sun.light_energy = sun_base_energy

	_refresh_enemy_runtime_modifiers()

func _set_security_sweep_active(active: bool) -> void:
	security_sweep_active = active
	_refresh_enemy_runtime_modifiers()

func _cache_enemy_runtime_base_stats() -> void:
	if patrol_enemy == null:
		return
	enemy_runtime_base_stats = {
		"patrol_speed": patrol_enemy.patrol_speed,
		"patrol_speed_max": patrol_enemy.patrol_speed_max,
		"search_speed": patrol_enemy.search_speed,
		"search_speed_max": patrol_enemy.search_speed_max,
		"chase_speed": patrol_enemy.chase_speed,
		"chase_speed_max": patrol_enemy.chase_speed_max,
		"detection_range": patrol_enemy.detection_range,
		"detection_range_max": patrol_enemy.detection_range_max
	}

func _apply_enemy_blackout_modifier(active: bool) -> void:
	blackout_active = active
	_refresh_enemy_runtime_modifiers()

func _refresh_enemy_runtime_modifiers() -> void:
	if patrol_enemy == null or enemy_runtime_base_stats.is_empty():
		return

	var speed_mult := 1.0
	var detection_mult := 1.0
	if blackout_active:
		if selected_difficulty == "CASUAL":
			speed_mult = 1.06
			detection_mult = 1.08
		elif selected_difficulty == "HARD":
			speed_mult = 1.22
			detection_mult = 1.25
		else:
			speed_mult = 1.13
			detection_mult = 1.16

	if security_sweep_active:
		if selected_difficulty == "CASUAL":
			speed_mult *= 1.08
			detection_mult *= 1.08
		elif selected_difficulty == "HARD":
			speed_mult *= 1.2
			detection_mult *= 1.22
		else:
			speed_mult *= 1.13
			detection_mult *= 1.14

	if shutter_active:
		if selected_difficulty == "CASUAL":
			speed_mult *= 1.04
			detection_mult *= 1.04
		elif selected_difficulty == "HARD":
			speed_mult *= 1.1
			detection_mult *= 1.11
		else:
			speed_mult *= 1.07
			detection_mult *= 1.08

	patrol_enemy.patrol_speed = float(enemy_runtime_base_stats["patrol_speed"]) * speed_mult
	patrol_enemy.patrol_speed_max = float(enemy_runtime_base_stats["patrol_speed_max"]) * speed_mult
	patrol_enemy.search_speed = float(enemy_runtime_base_stats["search_speed"]) * speed_mult
	patrol_enemy.search_speed_max = float(enemy_runtime_base_stats["search_speed_max"]) * speed_mult
	patrol_enemy.chase_speed = float(enemy_runtime_base_stats["chase_speed"]) * speed_mult
	patrol_enemy.chase_speed_max = float(enemy_runtime_base_stats["chase_speed_max"]) * speed_mult
	patrol_enemy.detection_range = float(enemy_runtime_base_stats["detection_range"]) * detection_mult
	patrol_enemy.detection_range_max = float(enemy_runtime_base_stats["detection_range_max"]) * detection_mult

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

	var terminal_state := "起動済み" if terminal_unlocked else "未起動"
	var power_state := "%d/%d" % [_power_fuse_active_count(), POWER_FUSE_REQUIRED]
	var stealth_state_text := "%d/%d" % [stealth_charges, stealth_capacity]
	if stealth_active:
		stealth_state_text = "%s(使用中)" % stealth_state_text
	elif stealth_cooldown_timer > 0.0:
		stealth_state_text = "%s(CT:%ds)" % [stealth_state_text, int(ceil(stealth_cooldown_timer))]
	status_label.text = "進行: ブレーカー %s | 端末 %s | ステルス %s | 時間 %s | 捕獲 %d/%d | 難易度 %s" % [
		power_state,
		terminal_state,
		stealth_state_text,
		_format_run_time(run_time_sec),
		catch_count,
		_catch_limit_for_difficulty(),
		_difficulty_label(selected_difficulty)
	]
	_update_objective_text()
	_update_mobile_lure_button()
func _update_onboarding_flow(delta: float) -> void:
	if not onboarding_active:
		return
	if game_cleared or escape_sequence_running:
		onboarding_active = false
		return

	onboarding_timer = maxf(0.0, onboarding_timer - delta)
	if onboarding_step == 0 and onboarding_timer <= 108.0:
		clear_label.text = "チュートリアル: WASDで移動、Shiftで走る。"
		onboarding_step = 1
	elif onboarding_step == 1 and onboarding_timer <= 84.0:
		clear_label.text = "チュートリアル: Eで調べる・回収・端末操作。"
		onboarding_step = 2
	elif onboarding_step == 2 and onboarding_timer <= 58.0:
		clear_label.text = "チュートリアル: 補給地点でE。Qで短時間ステルス。"
		onboarding_step = 3
	elif onboarding_step == 3 and onboarding_timer <= 30.0:
		clear_label.text = "チュートリアル: 見つかったら視線を切り、ロッカーへ退避。"
		onboarding_step = 4

	if onboarding_timer <= 0.0:
		_complete_first_run_tutorial()
		clear_label.text = "チュートリアル終了。ここから通常進行。"

func _complete_first_run_tutorial() -> void:
	onboarding_active = false
	if first_run_tutorial_seen:
		return
	first_run_tutorial_seen = true
	_save_run_records()

func _trigger_finale_pressure() -> void:
	if finale_pressure_triggered:
		return
	finale_pressure_triggered = true
	finale_pressure_active = true
	finale_pressure_timer = FINALE_PRESSURE_DURATION
	clear_label.text = "終盤警報: 追跡圧が上がった。端末へ急げ。"

	# Guarantee one strong climax beat near the endgame.
	if not blackout_active:
		blackout_count += 1
		_set_blackout_active(true)
		blackout_timer = 8.0
	if not security_sweep_active:
		security_sweep_count += 1
		_set_security_sweep_active(true)
		security_sweep_timer = 12.0
	if patrol_enemy != null and patrol_enemy.has_method("investigate_sound"):
		var target_pos := terminal_point.global_position if terminal_point != null else player.global_position
		patrol_enemy.call("investigate_sound", target_pos, 1.0)

func _update_finale_pressure(delta: float) -> void:
	if game_cleared or escape_sequence_running:
		finale_pressure_active = false
		return

	if not finale_pressure_triggered and _is_power_restored() and not terminal_unlocked:
		_trigger_finale_pressure()

	if not finale_pressure_active:
		return
	finale_pressure_timer = maxf(0.0, finale_pressure_timer - delta)
	if finale_pressure_timer <= 0.0:
		finale_pressure_active = false

func _queue_enemy_notice(text: String, duration: float = 2.6) -> void:
	if enemy_notice_label == null:
		return
	enemy_notice_label.text = text
	enemy_notice_timer = duration

func _update_enemy_notice(delta: float) -> void:
	if enemy_notice_timer > 0.0:
		enemy_notice_timer = maxf(0.0, enemy_notice_timer - delta)
		if enemy_notice_timer <= 0.0 and enemy_notice_label != null:
			enemy_notice_label.text = ""

	if not game_started or game_cleared or patrol_enemy == null:
		return

	var current_visible := false
	var has_visible := false
	if patrol_enemy.has_method("is_target_visible"):
		current_visible = bool(patrol_enemy.call("is_target_visible"))
		has_visible = true
		if current_visible != last_enemy_visible:
			_queue_enemy_notice("敵視線: 視認" if current_visible else "敵視線: 見失った")
			last_enemy_visible = current_visible

	if patrol_enemy.has_method("get_state_name"):
		var state_name := String(patrol_enemy.call("get_state_name"))
		if state_name != last_enemy_state:
			if state_name == "追跡":
				_queue_enemy_notice("敵状態: 追跡開始。視線を切れ。", 3.1)
			elif state_name == "捜索":
				_queue_enemy_notice("敵状態: 捜索中。足音を抑えよう。", 2.6)
			elif state_name == "巡回":
				_queue_enemy_notice("敵状態: 巡回へ戻った。", 2.2)
			last_enemy_state = state_name

	if not has_visible:
		last_enemy_visible = false

func _update_objective_text() -> void:
	if objective_label == null:
		return

	var controls_text := "操作: WASD移動 / Shift走る / E調べる / Qステルス / Escマウス解除"
	if mobile_controls_enabled:
		controls_text = "操作: 左下ドラッグ移動 / 右下ドラッグ視点 / ボタンで走る・ステルス・調べる"

	if not game_started:
		objective_label.text = "目的:\n1) モードを選んで開始\n2) ブレーカー3個を復旧\n3) 出口端末を起動\n4) Eで脱出\n%s" % controls_text
		return

	if game_cleared:
		if escape_sequence_running:
			objective_label.text = "目的: 脱出シーケンス進行中..."
		else:
			objective_label.text = "目的: 脱出完了。タイトルに戻るか再挑戦できます。"
		return

	if onboarding_active:
		objective_label.text = "チュートリアル進行中 (残り %d秒)\n1) ブレーカー3個を復旧\n2) 出口端末を起動\n3) 端末前で E で脱出\n%s" % [int(ceil(onboarding_timer)), controls_text]
		return

	if not _is_power_restored():
		objective_label.text = "現在の目的: ブレーカーを復旧する (%d/%d)\nヒント: 近づいて E で起動\n%s" % [_power_fuse_active_count(), POWER_FUSE_REQUIRED, controls_text]
		return

	if not terminal_unlocked:
		objective_label.text = "現在の目的: 出口端末を起動する\nヒント: 端末の前で E\n%s" % controls_text
		return

	objective_label.text = "現在の目的: 出口から脱出する\nヒント: 端末前で E\n%s" % controls_text
func _update_prompt_text() -> void:
	if not game_started:
		return

	if game_cleared:
		if escape_sequence_running:
			prompt_label.text = "脱出中..."
			return
		prompt_label.text = ""
		return

	if is_player_hidden:
		prompt_label.text = "ロッカー内。視点を動かせます。E で出る。"
		return

	if code_entry_open:
		prompt_label.text = "端末操作中。Esc で閉じる。"
		return

	var locker_index := _get_nearby_locker_index()
	if locker_index >= 0:
		prompt_label.text = "Eでロッカーに隠れる。"
		return

	var nearby_stealth_spot_index := _get_nearby_stealth_spot_index()
	if nearby_stealth_spot_index >= 0:
		if stealth_charges >= stealth_capacity:
			prompt_label.text = "ステルス在庫は最大。使ってから補給。"
		else:
			prompt_label.text = "Eでステルスを補給。"
		return

	if stealth_active:
		prompt_label.text = "ステルス使用中。足音と視認を抑制。"
		return
	if stealth_charges > 0:
		if stealth_cooldown_timer > 0.0:
			prompt_label.text = "ステルスはクールダウン中..."
		else:
			prompt_label.text = "Qで一定時間ステルスを発動。"
		return

	var nearby_fuse := _get_nearby_power_fuse_index()
	if nearby_fuse >= 0:
		prompt_label.text = "Eでブレーカーを復旧。"
		return

	if _is_player_near_terminal():
		if not _is_power_restored():
			prompt_label.text = "ブレーカーを復旧 (%d/%d)" % [_power_fuse_active_count(), POWER_FUSE_REQUIRED]
			return
		if not terminal_unlocked:
			prompt_label.text = "Eで出口端末を起動。"
		else:
			prompt_label.text = "Eで脱出する。"
		return

	prompt_label.text = ""
func _open_terminal_panel() -> void:
	if not _is_power_restored():
		terminal_info_label.text = "端末オフライン。ブレーカーを復旧してください。"
		return
	if terminal_lockout_timer > 0.0:
		terminal_info_label.text = "アラームロック中: %s" % _format_run_time(terminal_lockout_timer)
		return
	code_entry_open = true
	terminal_panel.visible = true
	_set_mobile_controls_visible(false)
	terminal_info_label.text = "集めた3文字を入力してください（順不同）。"
	code_edit.clear()
	_refresh_terminal_entry_ui()
	_set_player_controls(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	code_edit.grab_focus()

func _close_terminal_panel() -> void:
	code_entry_open = false
	terminal_panel.visible = false
	_refresh_terminal_entry_ui()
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
	catch_count += 1
	if catch_count >= _catch_limit_for_difficulty():
		_trigger_game_over("巡回者に捕まりすぎた。")
		return

	if is_player_hidden:
		_leave_locker()

	if code_entry_open:
		_close_terminal_panel()

	if patrol_enemy != null and patrol_enemy.has_method("notify_player_caught"):
		patrol_enemy.call("notify_player_caught")

	if stealth_charges > 0:
		stealth_charges -= 1
		clear_label.text = "巡回者に捕まった。ステルス在庫を1つ失いました。"
	else:
		clear_label.text = "巡回者に捕まった。開始地点に戻されました。"

	if player.has_method("reset_to"):
		player.call("reset_to", start_spawn.global_position, 180.0)
	else:
		player.global_position = start_spawn.global_position
		player.velocity = Vector3.ZERO

	_move_enemy_spawn_to_exit_if_needed()
	_update_status_text()
func _catch_limit_for_difficulty() -> int:
	var settings := _selected_difficulty_settings()
	return maxi(1, int(settings.get("catches_limit", 5)))

func _build_game_over_result_text(reason: String) -> String:
	return "理由: %s\n時間: %s\n捕獲: %d / %d\n停電回数: %d\n掃討回数: %d\n封鎖回数: %d\n難易度: %s\n次の一手: %s" % [
		reason,
		_format_run_time(run_time_sec),
		catch_count,
		_catch_limit_for_difficulty(),
		blackout_count,
		security_sweep_count,
		shutter_count,
		_difficulty_label(selected_difficulty),
		_next_run_tip()
	]

func _show_result_panel(title: String, stats_text: String, allow_retry: bool) -> void:
	prompt_label.text = ""
	if clear_panel == null:
		return
	clear_title_label.text = title
	if clear_stats_label != null:
		clear_stats_label.text = stats_text
	if retry_run_button != null:
		retry_run_button.visible = allow_retry
	clear_panel.visible = true

func _trigger_game_over(reason: String) -> void:
	if game_cleared:
		return
	_complete_first_run_tutorial()
	game_cleared = true
	escape_sequence_running = false
	code_entry_open = false
	is_player_hidden = false
	hidden_locker_index = -1
	terminal_panel.visible = false
	_set_mobile_controls_visible(false)
	_set_blackout_active(false)
	_set_security_sweep_active(false)
	_set_shutter_active(false)
	_set_enemy_target_hidden(true)
	if patrol_enemy != null and patrol_enemy.has_method("set_enemy_active"):
		patrol_enemy.call("set_enemy_active", false)
	_set_player_controls(false)
	_set_player_movement_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	clear_label.text = reason
	_show_result_panel("ゲームオーバー", _build_game_over_result_text(reason), true)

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

	_complete_first_run_tutorial()
	game_cleared = true
	escape_sequence_running = true
	terminal_panel.visible = false
	_set_mobile_controls_visible(false)
	code_entry_open = false
	is_player_hidden = false
	hidden_locker_index = -1
	_set_blackout_active(false)
	_set_security_sweep_active(false)
	_set_shutter_active(false)
	clear_label.text = "認証成功。出口ゲートを開放中..."
	prompt_label.text = "最終シーケンス: 認証確定"
	_set_enemy_target_hidden(true)
	if patrol_enemy != null and patrol_enemy.has_method("set_enemy_active"):
		patrol_enemy.call("set_enemy_active", false)
	_set_player_controls(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _play_escape_sequence()

func _play_escape_sequence() -> void:
	prompt_label.text = "最終シーケンス: 警報停止を実行中..."
	if is_instance_valid(exit_door_collision):
		exit_door_collision.disabled = true

	if is_instance_valid(exit_door) and is_instance_valid(exit_door_open_target):
		var door_tween := create_tween()
		door_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		door_tween.tween_property(exit_door, "global_position", exit_door_open_target.global_position, 0.9)
		await door_tween.finished

	prompt_label.text = "最終シーケンス: 脱出口を開放"
	clear_label.text = "脱出経路を確保。移動開始..."
	if is_instance_valid(escape_walk_point):
		var move_tween := create_tween()
		move_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		move_tween.tween_property(player, "global_position", escape_walk_point.global_position, 1.4)
		await move_tween.finished

	prompt_label.text = "最終シーケンス: 退避中..."
	clear_label.text = "施設からの脱出に成功。"
	if escape_fade_rect != null:
		var fade_tween := create_tween()
		fade_tween.tween_property(escape_fade_rect, "modulate:a", 1.0, 1.3)
		await fade_tween.finished
	clear_label.text = "脱出完了。プロトタイプクリア。"
	prompt_label.text = "最終シーケンス: 完了"
	var result_text := _build_clear_result_text()
	_show_result_panel("ゲームクリア", result_text, true)
	escape_sequence_running = false

func _setup_japanese_font_support() -> void:
	ui_font_jp = BUNDLED_JP_FONT

	if ui_font_jp == null:
		var system_font := SystemFont.new()
		system_font.font_names = UI_FONT_NAMES_JP
		ui_font_jp = system_font

	ui_theme_jp = Theme.new()
	ui_theme_jp.set_default_font(ui_font_jp)
	ui_font_size = 18
	if OS.has_feature("web"):
		ui_font_size = 24
	elif mobile_controls_enabled:
		ui_font_size = 20
	ui_theme_jp.set_default_font_size(ui_font_size)

	# Web でも日本語が崩れにくいよう、フォントフォールバックを明示する。
	ThemeDB.fallback_font = ui_font_jp
	ThemeDB.fallback_font_size = ui_font_size
	if ui_root != null:
		ui_root.theme = ui_theme_jp
		_apply_japanese_font_to_controls(ui_root)

func _configure_ui_layout_for_platform() -> void:
	if ui_root == null:
		return

	var web_mode := OS.has_feature("web")
	var header_width := 1280.0
	var line_height := 34.0
	if web_mode:
		header_width = 1560.0
		line_height = 46.0
	elif mobile_controls_enabled:
		header_width = 1400.0
		line_height = 40.0

	if status_label != null:
		status_label.position = Vector2(16, 10)
		status_label.size = Vector2(header_width, line_height)
		status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if prompt_label != null:
		prompt_label.position = Vector2(16, 10 + line_height)
		prompt_label.size = Vector2(header_width, line_height)
		prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if clear_label != null:
		clear_label.position = Vector2(16, 10 + line_height * 2.0)
		clear_label.size = Vector2(header_width, line_height)
		clear_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if objective_label != null:
		objective_label.position = Vector2(16, 18 + line_height * 3.0)
		objective_label.size = Vector2(header_width, 160 if web_mode else 136)
		objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if enemy_notice_label != null:
		enemy_notice_label.position = Vector2(980 if web_mode else 820, 12)
		enemy_notice_label.size = Vector2(560 if web_mode else 420, line_height * 1.2)
		enemy_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		enemy_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	if terminal_panel != null and web_mode:
		terminal_panel.position = Vector2(16, 220)
		terminal_panel.custom_minimum_size = Vector2(560, 0)

func _apply_japanese_font_to_controls(root: Control) -> void:
	if root == null or ui_font_jp == null:
		return

	var node_stack: Array[Control] = [root]
	while not node_stack.is_empty():
		var current: Control = node_stack.pop_back()
		current.add_theme_font_override("font", ui_font_jp)
		if current is OptionButton:
			var popup := (current as OptionButton).get_popup()
			if popup != null:
				popup.add_theme_font_override("font", ui_font_jp)

		for child in current.get_children():
			if child is Control:
				node_stack.append(child)

func _apply_japanese_font_to_world_labels() -> void:
	if map_root == null or ui_font_jp == null:
		return

	var node_stack: Array[Node] = [map_root]
	while not node_stack.is_empty():
		var current: Node = node_stack.pop_back() as Node
		if current is Label3D:
			var label: Label3D = current as Label3D
			label.font = ui_font_jp

		for child in current.get_children():
			if child is Node:
				node_stack.append(child)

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

	objective_label = Label.new()
	objective_label.position = Vector2(16, 96)
	objective_label.size = Vector2(1100, 120)
	objective_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui_root.add_child(objective_label)

	enemy_notice_label = Label.new()
	enemy_notice_label.position = Vector2(820, 12)
	enemy_notice_label.size = Vector2(420, 34)
	enemy_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	enemy_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	enemy_notice_label.text = ""
	ui_root.add_child(enemy_notice_label)

	terminal_panel = PanelContainer.new()
	terminal_panel.visible = false
	terminal_panel.position = Vector2(16, 212)
	terminal_panel.custom_minimum_size = Vector2(420, 0)
	terminal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(terminal_panel)

	var panel_contents := VBoxContainer.new()
	panel_contents.add_theme_constant_override("separation", 8)
	terminal_panel.add_child(panel_contents)

	var title := Label.new()
	title.text = "出口端末"
	panel_contents.add_child(title)

	terminal_info_label = Label.new()
	panel_contents.add_child(terminal_info_label)

	code_edit = LineEdit.new()
	code_edit.max_length = 3
	code_edit.placeholder_text = "ABC"
	code_edit.text_submitted.connect(_on_code_submitted)
	code_edit.text_changed.connect(_on_terminal_text_changed)
	panel_contents.add_child(code_edit)

	var keypad_row := HBoxContainer.new()
	keypad_row.add_theme_constant_override("separation", 6)
	panel_contents.add_child(keypad_row)

	terminal_letter_buttons.clear()
	for index in 3:
		var letter_button := Button.new()
		letter_button.text = "-"
		letter_button.focus_mode = Control.FOCUS_NONE
		letter_button.custom_minimum_size = Vector2(56, 0)
		letter_button.pressed.connect(_on_terminal_letter_button_pressed.bind(index))
		keypad_row.add_child(letter_button)
		terminal_letter_buttons.append(letter_button)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	panel_contents.add_child(action_row)

	terminal_backspace_button = Button.new()
	terminal_backspace_button.text = "削除"
	terminal_backspace_button.focus_mode = Control.FOCUS_NONE
	terminal_backspace_button.pressed.connect(_on_terminal_backspace_pressed)
	action_row.add_child(terminal_backspace_button)

	terminal_submit_button = Button.new()
	terminal_submit_button.text = "決定"
	terminal_submit_button.focus_mode = Control.FOCUS_NONE
	terminal_submit_button.pressed.connect(_on_terminal_submit_pressed)
	action_row.add_child(terminal_submit_button)
	_refresh_terminal_entry_ui()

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
	mode_panel.offset_top = -250
	mode_panel.offset_right = 190
	mode_panel.offset_bottom = 250
	mode_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(mode_panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	mode_panel.add_child(content)

	var title := Label.new()
	title.text = "出撃設定"
	content.add_child(title)

	var difficulty_title := Label.new()
	difficulty_title.text = "難易度"
	content.add_child(difficulty_title)

	difficulty_option = OptionButton.new()
	for mode_name in DIFFICULTY_ORDER:
		difficulty_option.add_item(_difficulty_label(mode_name))
	difficulty_option.item_selected.connect(_on_difficulty_selected)
	difficulty_option.selected = max(0, DIFFICULTY_ORDER.find(selected_difficulty))
	content.add_child(difficulty_option)

	var design_title := Label.new()
	design_title.text = "デザイン"
	content.add_child(design_title)

	design_option = OptionButton.new()
	for style_name in DESIGN_STYLE_ORDER:
		design_option.add_item(_design_style_label(style_name))
	design_option.item_selected.connect(_on_design_selected)
	design_option.selected = max(0, DESIGN_STYLE_ORDER.find(selected_design_style))
	content.add_child(design_option)

	mode_info_label = Label.new()
	mode_info_label.text = ""
	mode_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(mode_info_label)

	var stage_select_title := Label.new()
	stage_select_title.text = "ステージ選択（ここを押す）"
	stage_select_title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.55, 1.0))
	content.add_child(stage_select_title)

	fixed_mode_button = Button.new()
	fixed_mode_button.text = "固定(練習)"
	fixed_mode_button.pressed.connect(_on_select_fixed_mode)
	_apply_mode_button_style(
		fixed_mode_button,
		Color(0.18, 0.48, 0.33, 0.98),
		Color(0.58, 0.9, 0.72, 1.0)
	)
	content.add_child(fixed_mode_button)

	complex_mode_button = Button.new()
	complex_mode_button.text = "固定(複雑)"
	complex_mode_button.pressed.connect(_on_select_complex_mode)
	_apply_mode_button_style(
		complex_mode_button,
		Color(0.42, 0.26, 0.12, 0.98),
		Color(0.97, 0.73, 0.43, 1.0)
	)
	content.add_child(complex_mode_button)

	random_mode_button = Button.new()
	random_mode_button.text = "ランダムレイアウト"
	random_mode_button.pressed.connect(_on_select_random_mode)
	_apply_mode_button_style(
		random_mode_button,
		Color(0.13, 0.3, 0.47, 0.98),
		Color(0.5, 0.82, 1.0, 1.0)
	)
	content.add_child(random_mode_button)

func _apply_mode_button_style(button: Button, base_color: Color, accent_color: Color) -> void:
	if button == null:
		return

	button.custom_minimum_size = Vector2(0.0, 54.0)
	button.add_theme_color_override("font_color", Color(0.97, 0.99, 1.0, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = base_color
	normal.border_color = accent_color
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	button.add_theme_stylebox_override("normal", normal)

	var hover := StyleBoxFlat.new()
	hover.bg_color = base_color.lightened(0.08)
	hover.border_color = accent_color.lightened(0.12)
	hover.set_border_width_all(2)
	hover.set_corner_radius_all(8)
	button.add_theme_stylebox_override("hover", hover)

	var pressed := StyleBoxFlat.new()
	pressed.bg_color = base_color.darkened(0.12)
	pressed.border_color = accent_color
	pressed.set_border_width_all(2)
	pressed.set_corner_radius_all(8)
	button.add_theme_stylebox_override("pressed", pressed)

func _build_clear_panel() -> void:
	clear_panel = PanelContainer.new()
	clear_panel.visible = false
	clear_panel.anchor_left = 0.5
	clear_panel.anchor_top = 0.5
	clear_panel.anchor_right = 0.5
	clear_panel.anchor_bottom = 0.5
	clear_panel.offset_left = -230
	clear_panel.offset_top = -150
	clear_panel.offset_right = 230
	clear_panel.offset_bottom = 150
	clear_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(clear_panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	clear_panel.add_child(content)

	clear_title_label = Label.new()
	clear_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clear_title_label.text = "ゲームクリア"
	content.add_child(clear_title_label)

	clear_stats_label = Label.new()
	clear_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clear_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clear_stats_label.text = ""
	content.add_child(clear_stats_label)

	retry_run_button = Button.new()
	retry_run_button.text = "同条件で再挑戦"
	retry_run_button.pressed.connect(_on_retry_run_pressed)
	content.add_child(retry_run_button)

	return_title_button = Button.new()
	return_title_button.text = "タイトルに戻る"
	return_title_button.pressed.connect(_on_return_to_title_pressed)
	content.add_child(return_title_button)

func _on_difficulty_selected(index: int) -> void:
	if index < 0 or index >= DIFFICULTY_ORDER.size():
		return
	selected_difficulty = DIFFICULTY_ORDER[index]
	_refresh_mode_info_text()

func _on_design_selected(index: int) -> void:
	if index < 0 or index >= DESIGN_STYLE_ORDER.size():
		return
	selected_design_style = DESIGN_STYLE_ORDER[index]
	_refresh_mode_info_text()

func _refresh_mode_info_text() -> void:
	if mode_info_label == null:
		return
	var fixed_tutorial_best := _best_time_text_for(selected_difficulty, "fixed_tutorial")
	var fixed_complex_best := _best_time_text_for(selected_difficulty, "fixed_complex")
	var random_best := _best_time_text_for(selected_difficulty, "random")
	mode_info_label.text = "順番: ステージ → 難易度 → デザイン\nベスト 練習:%s / 複雑:%s / ランダム:%s\n捕獲上限:%d  デザイン:%s" % [
		fixed_tutorial_best,
		fixed_complex_best,
		random_best,
		_catch_limit_for_difficulty(),
		_design_style_label(selected_design_style)
	]

func _difficulty_label(mode_name: String) -> String:
	if DIFFICULTY_LABELS.has(mode_name):
		return String(DIFFICULTY_LABELS[mode_name])
	return mode_name

func _design_style_label(style_name: String) -> String:
	if DESIGN_STYLE_LABELS.has(style_name):
		return String(DESIGN_STYLE_LABELS[style_name])
	return style_name

func _selected_difficulty_settings() -> Dictionary:
	if DIFFICULTY_SETTINGS.has(selected_difficulty):
		return DIFFICULTY_SETTINGS[selected_difficulty]
	return DIFFICULTY_SETTINGS["NORMAL"]

func _current_layout_record_id() -> String:
	if current_layout_random:
		return "random"
	if current_layout_complex:
		return "fixed_complex"
	return "fixed_tutorial"

func _run_record_key(mode_name: String, layout_id: String) -> String:
	return "%s_%s" % [mode_name, layout_id]

func _best_time_for(mode_name: String, layout_id: String) -> float:
	var key := _run_record_key(mode_name, layout_id)
	if not best_time_by_mode.has(key):
		return -1.0
	return float(best_time_by_mode[key])

func _best_time_text_for(mode_name: String, layout_id: String) -> String:
	return _format_run_time(_best_time_for(mode_name, layout_id))

func _load_run_records() -> void:
	best_time_by_mode.clear()
	first_run_tutorial_seen = false
	var config := ConfigFile.new()
	if config.load(RUN_RECORD_CONFIG_PATH) != OK:
		return
	var value: Variant = config.get_value("records", "best_time_by_mode", {})
	if value is Dictionary:
		best_time_by_mode = (value as Dictionary).duplicate(true)
	first_run_tutorial_seen = bool(config.get_value("records", "first_run_tutorial_seen", false))

func _save_run_records() -> void:
	var config := ConfigFile.new()
	config.set_value("records", "best_time_by_mode", best_time_by_mode)
	config.set_value("records", "first_run_tutorial_seen", first_run_tutorial_seen)
	config.save(RUN_RECORD_CONFIG_PATH)

func _format_run_time(seconds: float) -> String:
	if seconds < 0.0:
		return "--:--"
	var total_seconds: int = maxi(0, int(round(seconds)))
	var minutes: int = int(total_seconds / 60)
	var remain_seconds: int = total_seconds % 60
	return "%02d:%02d" % [minutes, remain_seconds]

func _compute_run_rank() -> String:
	var difficulty_scale := 1.0
	if selected_difficulty == "CASUAL":
		difficulty_scale = 0.92
	elif selected_difficulty == "HARD":
		difficulty_scale = 1.16

	var effective_time := run_time_sec / difficulty_scale
	var score := effective_time + float(catch_count) * 35.0 + float(blackout_count) * 6.0 + float(security_sweep_count) * 12.0 + float(shutter_count) * 8.0
	if score <= 155.0:
		return "S"
	if score <= 260.0:
		return "A"
	if score <= 380.0:
		return "B"
	if score <= 520.0:
		return "C"
	return "D"

func _build_clear_result_text() -> String:
	var rank := _compute_run_rank()
	var layout_id := _current_layout_record_id()
	var key := _run_record_key(selected_difficulty, layout_id)
	var previous_best := _best_time_for(selected_difficulty, layout_id)
	var is_new_record := previous_best < 0.0 or run_time_sec < previous_best
	if is_new_record:
		best_time_by_mode[key] = run_time_sec
		_save_run_records()

	var layout_name := "ランダム"
	if not current_layout_random:
		layout_name = "固定(複雑)" if current_layout_complex else "固定(練習)"
	var best_text := _best_time_text_for(selected_difficulty, layout_id)
	var record_text := "ベスト: %s%s" % [best_text, " (更新)" if is_new_record else ""]
	return "ランク: %s\n時間: %s\n捕獲回数: %d\n停電回数: %d\n掃討回数: %d\n封鎖回数: %d\n難易度: %s (%s)\nデザイン: %s\n%s\n次の目標: %s" % [
		rank,
		_format_run_time(run_time_sec),
		catch_count,
		blackout_count,
		security_sweep_count,
		shutter_count,
		_difficulty_label(selected_difficulty),
		layout_name,
		_design_style_label(selected_design_style),
		record_text,
		_next_run_tip()
	]

func _next_run_tip() -> String:
	if catch_count >= _catch_limit_for_difficulty() - 1:
		return "見つかった直後は無理せず、視線を切ってから再行動する。"
	if not _is_power_restored():
		return "最短でブレーカー3個を確認して復旧する。"
	if not terminal_unlocked:
		return "出口端末の前で周囲確認してから起動する。"
	return "次は捕獲回数を減らしてAランク以上を狙う。"
func _build_mobile_controls() -> void:
	mobile_controls_root = Control.new()
	mobile_controls_root.name = "MobileControls"
	mobile_controls_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	mobile_controls_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(mobile_controls_root)

	mobile_move_hint = Label.new()
	mobile_move_hint.text = "左下ドラッグ: 移動 | 右ドラッグ: 視点"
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
	mobile_run_button.text = "走る"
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
	mobile_lure_button.text = "ステルス"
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
	mobile_interact_button.text = "使う"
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
	_sync_mobile_touch_exclusion_rect()

func _on_mobile_interact_pressed() -> void:
	_request_audio_unlock()
	if game_started:
		_handle_interact_action()

func _on_mobile_run_button_down() -> void:
	_request_audio_unlock()
	_set_mobile_run_pressed(true)

func _on_mobile_run_button_up() -> void:
	_set_mobile_run_pressed(false)

func _on_mobile_lure_pressed() -> void:
	_request_audio_unlock()
	if game_started:
		_try_use_stealth()

func _set_mobile_run_pressed(pressed: bool) -> void:
	if player.has_method("set_mobile_run_pressed"):
		player.call("set_mobile_run_pressed", pressed)

func _set_mobile_controls_visible(visible: bool) -> void:
	if mobile_controls_root != null:
		mobile_controls_root.visible = visible
	_update_mobile_lure_button()
	_sync_mobile_touch_exclusion_rect()

func _sync_mobile_touch_exclusion_rect() -> void:
	if not mobile_controls_enabled:
		return
	if not player.has_method("set_mobile_ui_exclusion_rect"):
		return

	var has_exclusion := false
	var exclusion_rect := Rect2(0.0, 0.0, 0.0, 0.0)
	for candidate in [mobile_run_button, mobile_lure_button, mobile_interact_button]:
		var button := candidate as Button
		if button == null or not button.visible:
			continue
		var expanded := button.get_global_rect().grow(16.0)
		if not has_exclusion:
			exclusion_rect = expanded
			has_exclusion = true
		else:
			exclusion_rect = exclusion_rect.merge(expanded)

	if has_exclusion:
		player.call("set_mobile_ui_exclusion_rect", exclusion_rect)
	else:
		player.call("set_mobile_ui_exclusion_rect", Rect2(0.0, 0.0, 0.0, 0.0))

func _update_mobile_lure_button() -> void:
	if mobile_lure_button == null:
		return

	var can_use_lure := game_started and not game_cleared and not code_entry_open and not escape_sequence_running and not is_player_hidden
	can_use_lure = can_use_lure and stealth_charges > 0 and stealth_cooldown_timer <= 0.0 and not stealth_active
	mobile_lure_button.disabled = not can_use_lure
	if stealth_active:
		mobile_lure_button.text = "ステルス中"
	elif stealth_cooldown_timer > 0.0:
		mobile_lure_button.text = "ステルス..."
	else:
		mobile_lure_button.text = "ステルス"

func _on_code_submitted(text: String) -> void:
	if terminal_lockout_timer > 0.0:
		terminal_info_label.text = "アラームロック中: %s" % _format_run_time(terminal_lockout_timer)
		return

	var typed_code := text.strip_edges().to_upper()
	if typed_code.length() != 3:
		terminal_info_label.text = "コードは3文字で入力してください。"
		code_edit.grab_focus()
		return

	if _signature_from_code(typed_code) == required_signature:
		terminal_unlocked = true
		terminal_failed_attempts = 0
		_update_status_text()
		_close_terminal_panel()
	else:
		terminal_failed_attempts += 1
		terminal_info_label.text = "コードが違います。"
		code_edit.select_all()
		code_edit.grab_focus()
		if patrol_enemy != null and terminal_point != null and patrol_enemy.has_method("investigate_sound"):
			patrol_enemy.call("investigate_sound", terminal_point.global_position, 1.0)
		if terminal_failed_attempts >= 2:
			terminal_failed_attempts = 0
			terminal_lockout_timer = TERMINAL_ALARM_LOCKOUT
			clear_label.text = "端末アラーム作動。ロック開始。"
			_close_terminal_panel()
	_refresh_terminal_entry_ui()

func _on_terminal_text_changed(_new_text: String) -> void:
	_refresh_terminal_entry_ui()

func _on_terminal_letter_button_pressed(index: int) -> void:
	if not code_entry_open:
		return
	if index < 0 or index >= collected_letters.size():
		return
	if code_edit == null:
		return
	if code_edit.text.length() >= code_edit.max_length:
		return
	code_edit.text += collected_letters[index]
	_refresh_terminal_entry_ui()

func _on_terminal_backspace_pressed() -> void:
	if not code_entry_open or code_edit == null:
		return
	if code_edit.text.is_empty():
		return
	var current_text := code_edit.text
	code_edit.text = current_text.substr(0, current_text.length() - 1)
	_refresh_terminal_entry_ui()

func _on_terminal_submit_pressed() -> void:
	if not code_entry_open or code_edit == null:
		return
	_on_code_submitted(code_edit.text)

func _refresh_terminal_entry_ui() -> void:
	if code_edit == null:
		return
	var typed_len := code_edit.text.length()
	for index in terminal_letter_buttons.size():
		var button := terminal_letter_buttons[index]
		if button == null:
			continue
		if index < collected_letters.size():
			button.text = collected_letters[index]
			button.disabled = not code_entry_open or typed_len >= code_edit.max_length
		else:
			button.text = "-"
			button.disabled = true

	if terminal_backspace_button != null:
		terminal_backspace_button.disabled = not code_entry_open or typed_len <= 0
	if terminal_submit_button != null:
		terminal_submit_button.disabled = not code_entry_open or typed_len != code_edit.max_length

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

	if blackout_active:
		threat = minf(1.0, threat + 0.08)
	if security_sweep_active:
		threat = minf(1.0, threat + 0.09)
	if shutter_active:
		threat = minf(1.0, threat + 0.05)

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

func _request_audio_unlock() -> void:
	audio_unlock_retry_timer = 0.0
	_unlock_audio_playback()

func _update_mobile_audio_unlock(delta: float) -> void:
	if audio_unlocked:
		return
	if not game_started:
		return

	audio_unlock_retry_timer -= delta
	if audio_unlock_retry_timer > 0.0:
		return

	audio_unlock_retry_timer = AUDIO_UNLOCK_RETRY_INTERVAL
	_unlock_audio_playback()

func _unlock_audio_playback() -> void:
	if bgm_player == null or heartbeat_player == null:
		return

	if not bgm_player.playing:
		bgm_player.play()
	if not heartbeat_player.playing:
		heartbeat_player.play()

	audio_unlocked = bgm_player.playing or heartbeat_player.playing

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
	if patrol_enemy != null and patrol_enemy.has_method("is_target_visible"):
		if bool(patrol_enemy.call("is_target_visible")):
			clear_label.text = "見られている間はロッカーに入れない。"
			return

	is_player_hidden = true
	hidden_locker_index = locker_index
	player.global_position = locker_hide_points[locker_index].global_position
	player.velocity = Vector3.ZERO
	_refresh_enemy_hidden_state()
	_set_player_controls(true)
	_set_player_movement_enabled(false)
	if mobile_controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	clear_label.text = "ロッカーに潜伏中。Eで出る。"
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
	_refresh_enemy_hidden_state()
	_set_player_controls(true)
	_set_player_movement_enabled(true)
	if not game_cleared and not code_entry_open:
		if mobile_controls_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	clear_label.text = "ロッカーから出た。"
	_update_status_text()

func _get_nearby_stealth_spot_index() -> int:
	var nearest_index := -1
	var nearest_distance := STEALTH_PICKUP_DISTANCE
	for index in stealth_spot_markers.size():
		if index >= stealth_spot_available.size() or not stealth_spot_available[index]:
			continue
		var marker := stealth_spot_markers[index]
		if not is_instance_valid(marker):
			continue
		var distance := player.global_position.distance_to(marker.global_position)
		if distance <= nearest_distance:
			nearest_index = index
			nearest_distance = distance
	return nearest_index

func _collect_stealth_item(spot_index: int) -> void:
	if spot_index < 0 or spot_index >= stealth_spot_markers.size():
		return
	if spot_index >= stealth_spot_available.size():
		return
	if not stealth_spot_available[spot_index]:
		return
	if stealth_charges >= stealth_capacity:
		clear_label.text = "ステルス所持が上限。先に使ってから補給しよう。"
		return

	stealth_spot_available[spot_index] = false
	stealth_charges += 1
	clear_label.text = "ステルスカートリッジを取得。所持 %d/%d" % [stealth_charges, stealth_capacity]
	_update_status_text()

func _try_use_stealth() -> bool:
	if not game_started or game_cleared:
		return false
	if code_entry_open or escape_sequence_running:
		return false
	if is_player_hidden:
		return false
	if stealth_active:
		clear_label.text = "すでにステルス発動中。"
		return false
	if stealth_charges <= 0:
		clear_label.text = "ステルスアイテムを持っていない。補給地点でE。"
		return false
	if stealth_cooldown_timer > 0.0:
		clear_label.text = "ステルスはクールダウン中..."
		return false

	stealth_charges -= 1
	stealth_active = true
	stealth_timer = STEALTH_DURATION
	stealth_cooldown_timer = STEALTH_COOLDOWN
	_refresh_enemy_hidden_state()
	clear_label.text = "ステルス発動。%0.1f秒だけ見失わせる。" % STEALTH_DURATION
	_queue_enemy_notice("能力: ステルス発動", 2.2)
	_update_status_text()
	return true

func _update_stealth_state(delta: float) -> void:
	if stealth_cooldown_timer > 0.0:
		stealth_cooldown_timer = maxf(0.0, stealth_cooldown_timer - delta)
	if not stealth_active:
		return

	stealth_timer = maxf(0.0, stealth_timer - delta)
	if stealth_timer <= 0.0:
		stealth_active = false
		_refresh_enemy_hidden_state()
		clear_label.text = "ステルス終了。"
		_queue_enemy_notice("能力: ステルス終了", 1.8)

func _update_hidden_locker_risk() -> void:
	if not is_player_hidden:
		return
	if hidden_locker_index < 0 or hidden_locker_index >= locker_hide_points.size():
		return
	# In this prototype, lockers are a full concealment state.
	_refresh_enemy_hidden_state()

func _refresh_enemy_hidden_state() -> void:
	_set_enemy_target_hidden(is_player_hidden or stealth_active)

func _on_return_to_title_pressed() -> void:
	_return_to_title()

func _on_retry_run_pressed() -> void:
	_restart_current_run()

func _restart_current_run() -> void:
	if code_entry_open:
		_close_terminal_panel()
	game_started = false
	game_cleared = false
	escape_sequence_running = false
	is_player_hidden = false
	hidden_locker_index = -1
	audio_threat_level = 0.0
	_set_blackout_active(false)
	_set_security_sweep_active(false)
	_set_shutter_active(false)
	if clear_panel != null:
		clear_panel.visible = false
	if escape_fade_rect != null:
		escape_fade_rect.modulate.a = 0.0
	_set_player_controls(false)
	_set_player_movement_enabled(false)
	_start_game(current_layout_random, current_layout_complex)

func _return_to_title() -> void:
	if code_entry_open:
		_close_terminal_panel()

	game_started = false
	game_cleared = false
	escape_sequence_running = false
	is_player_hidden = false
	hidden_locker_index = -1
	audio_threat_level = 0.0
	_set_blackout_active(false)
	_set_security_sweep_active(false)
	_set_shutter_active(false)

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




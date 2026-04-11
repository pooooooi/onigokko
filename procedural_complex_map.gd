extends Node3D

const MAP_HALF_EXTENT: float = 30.0
const CELL_COUNT: int = 6
const CELL_SIZE: float = (MAP_HALF_EXTENT * 2.0) / float(CELL_COUNT)
const FLOOR_THICKNESS: float = 1.0
const WALL_THICKNESS: float = 1.0
const WALL_HEIGHT: float = 3.0
const CEILING_Y: float = 4.5
const DOOR_WIDTH: float = 2.6
const EXTRA_LOOP_EDGES: int = 8
const FIXED_COMPLEX_SEED: int = 742019

const ALPHABET_NAMES: Array[String] = ["A", "B", "C", "D", "E", "F", "G", "H"]

var rng := RandomNumberGenerator.new()

var floor_material: StandardMaterial3D
var wall_material: StandardMaterial3D
var start_material: StandardMaterial3D
var exit_material: StandardMaterial3D
var code_material: StandardMaterial3D
var locker_material: StandardMaterial3D
var locker_trim_material: StandardMaterial3D
var beacon_material: StandardMaterial3D
var ceiling_material: StandardMaterial3D
var gate_material: StandardMaterial3D

func generate() -> void:
	rng.seed = FIXED_COMPLEX_SEED
	for child in get_children():
		child.queue_free()

	_create_materials()

	var map_geometry := Node3D.new()
	map_geometry.name = "MapGeometry"
	add_child(map_geometry)

	var landmarks := Node3D.new()
	landmarks.name = "Landmarks"
	add_child(landmarks)

	var facility_lights := Node3D.new()
	facility_lights.name = "FacilityLights"
	add_child(facility_lights)

	_build_shell(map_geometry)
	var open_edges := _generate_open_edges()
	_build_inner_walls(map_geometry, open_edges)
	_build_lights(facility_lights)

	var start_cell := Vector2i(0, CELL_COUNT - 1)
	var exit_cell := Vector2i(CELL_COUNT - 1, 0)
	_build_start_area(landmarks, start_cell)
	_build_exit_terminal_area(landmarks, exit_cell)

	var reserved := {}
	reserved[_cell_key(start_cell)] = true
	reserved[_cell_key(exit_cell)] = true

	var code_cells := _pick_cells(3, reserved)
	for cell in code_cells:
		reserved[_cell_key(cell)] = true
	_build_code_spots(landmarks, code_cells)

	var locker_cells := _pick_cells(5, reserved)
	for cell in locker_cells:
		reserved[_cell_key(cell)] = true
	_build_hide_spots(landmarks, locker_cells)

	var lure_cells := _pick_cells(4, reserved)
	_build_lure_spots(landmarks, lure_cells)

	var patrol_walk := _build_patrol_walk(start_cell, open_edges)
	_build_patrol_route(landmarks, patrol_walk)

func _create_materials() -> void:
	floor_material = StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.1, 0.125, 0.15, 1)
	floor_material.roughness = 0.88

	wall_material = StandardMaterial3D.new()
	wall_material.albedo_color = Color(0.33, 0.38, 0.43, 1)
	wall_material.roughness = 0.82

	start_material = StandardMaterial3D.new()
	start_material.albedo_color = Color(0.18, 0.62, 0.34, 1)
	start_material.roughness = 0.9

	exit_material = StandardMaterial3D.new()
	exit_material.albedo_color = Color(0.78, 0.44, 0.11, 1)
	exit_material.roughness = 0.85

	code_material = StandardMaterial3D.new()
	code_material.albedo_color = Color(0.28, 0.7, 0.94, 1)
	code_material.roughness = 0.4
	code_material.emission_enabled = true
	code_material.emission = Color(0.1, 0.38, 0.65, 1)
	code_material.emission_energy_multiplier = 1.6

	locker_material = StandardMaterial3D.new()
	locker_material.albedo_color = Color(0.22, 0.28, 0.34, 1)
	locker_material.metallic = 0.5
	locker_material.roughness = 0.45

	locker_trim_material = StandardMaterial3D.new()
	locker_trim_material.albedo_color = Color(0.95, 0.52, 0.23, 1)
	locker_trim_material.roughness = 0.2
	locker_trim_material.emission_enabled = true
	locker_trim_material.emission = Color(0.9, 0.4, 0.1, 1)
	locker_trim_material.emission_energy_multiplier = 1.9

	beacon_material = StandardMaterial3D.new()
	beacon_material.albedo_color = Color(0.86, 0.86, 0.24, 1)
	beacon_material.roughness = 0.2
	beacon_material.emission_enabled = true
	beacon_material.emission = Color(1, 0.9, 0.2, 1)
	beacon_material.emission_energy_multiplier = 2.8

	ceiling_material = StandardMaterial3D.new()
	ceiling_material.albedo_color = Color(0.12, 0.15, 0.18, 1)
	ceiling_material.roughness = 0.9

	gate_material = StandardMaterial3D.new()
	gate_material.albedo_color = Color(0.8, 0.24, 0.18, 1)
	gate_material.roughness = 0.55

func _build_shell(parent: Node3D) -> void:
	var map_size := MAP_HALF_EXTENT * 2.0
	_add_static_box(parent, "Floor", Vector3(0, -FLOOR_THICKNESS * 0.5, 0), Vector3(map_size, FLOOR_THICKNESS, map_size), floor_material)
	_add_static_box(parent, "Ceiling", Vector3(0, CEILING_Y, 0), Vector3(map_size, FLOOR_THICKNESS, map_size), ceiling_material)

	var outer_walls := Node3D.new()
	outer_walls.name = "OuterWalls"
	parent.add_child(outer_walls)

	_add_static_box(outer_walls, "WallNorth", Vector3(0, WALL_HEIGHT * 0.5, -MAP_HALF_EXTENT), Vector3(map_size, WALL_HEIGHT, WALL_THICKNESS), wall_material)
	_add_static_box(outer_walls, "WallSouth", Vector3(0, WALL_HEIGHT * 0.5, MAP_HALF_EXTENT), Vector3(map_size, WALL_HEIGHT, WALL_THICKNESS), wall_material)
	_add_static_box(outer_walls, "WallWest", Vector3(-MAP_HALF_EXTENT, WALL_HEIGHT * 0.5, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, map_size), wall_material)
	_add_static_box(outer_walls, "WallEast", Vector3(MAP_HALF_EXTENT, WALL_HEIGHT * 0.5, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, map_size), wall_material)

func _build_inner_walls(parent: Node3D, open_edges: Dictionary) -> void:
	var inner_walls := Node3D.new()
	inner_walls.name = "InnerWalls"
	parent.add_child(inner_walls)

	var side_segment_length := (CELL_SIZE - DOOR_WIDTH) * 0.5

	for y in CELL_COUNT:
		for x in CELL_COUNT - 1:
			var left_cell := Vector2i(x, y)
			var right_cell := Vector2i(x + 1, y)
			var wall_x := -MAP_HALF_EXTENT + CELL_SIZE * float(x + 1)
			var z_center := _cell_center(left_cell).z
			if _is_edge_open(left_cell, right_cell, open_edges):
				var north_z := z_center - (DOOR_WIDTH * 0.5 + side_segment_length * 0.5)
				var south_z := z_center + (DOOR_WIDTH * 0.5 + side_segment_length * 0.5)
				_add_static_box(inner_walls, "V_%d_%d_A" % [x, y], Vector3(wall_x, WALL_HEIGHT * 0.5, north_z), Vector3(WALL_THICKNESS, WALL_HEIGHT, side_segment_length), wall_material)
				_add_static_box(inner_walls, "V_%d_%d_B" % [x, y], Vector3(wall_x, WALL_HEIGHT * 0.5, south_z), Vector3(WALL_THICKNESS, WALL_HEIGHT, side_segment_length), wall_material)
			else:
				_add_static_box(inner_walls, "V_%d_%d" % [x, y], Vector3(wall_x, WALL_HEIGHT * 0.5, z_center), Vector3(WALL_THICKNESS, WALL_HEIGHT, CELL_SIZE), wall_material)

	for y in CELL_COUNT - 1:
		for x in CELL_COUNT:
			var top_cell := Vector2i(x, y)
			var bottom_cell := Vector2i(x, y + 1)
			var wall_z := -MAP_HALF_EXTENT + CELL_SIZE * float(y + 1)
			var x_center := _cell_center(top_cell).x
			if _is_edge_open(top_cell, bottom_cell, open_edges):
				var west_x := x_center - (DOOR_WIDTH * 0.5 + side_segment_length * 0.5)
				var east_x := x_center + (DOOR_WIDTH * 0.5 + side_segment_length * 0.5)
				_add_static_box(inner_walls, "H_%d_%d_A" % [x, y], Vector3(west_x, WALL_HEIGHT * 0.5, wall_z), Vector3(side_segment_length, WALL_HEIGHT, WALL_THICKNESS), wall_material)
				_add_static_box(inner_walls, "H_%d_%d_B" % [x, y], Vector3(east_x, WALL_HEIGHT * 0.5, wall_z), Vector3(side_segment_length, WALL_HEIGHT, WALL_THICKNESS), wall_material)
			else:
				_add_static_box(inner_walls, "H_%d_%d" % [x, y], Vector3(x_center, WALL_HEIGHT * 0.5, wall_z), Vector3(CELL_SIZE, WALL_HEIGHT, WALL_THICKNESS), wall_material)

func _build_lights(parent: Node3D) -> void:
	for y in CELL_COUNT:
		for x in CELL_COUNT:
			if (x + y) % 2 != 0:
				continue
			var light := OmniLight3D.new()
			light.name = "Light_%d_%d" % [x, y]
			light.position = _cell_center(Vector2i(x, y)) + Vector3(0, 3.2, 0)
			light.light_color = Color(0.55, 0.78, 1, 1)
			light.light_energy = 1.0
			light.omni_range = 13.0
			parent.add_child(light)

func _build_start_area(landmarks: Node3D, start_cell: Vector2i) -> void:
	var start_area := Node3D.new()
	start_area.name = "StartArea"
	start_area.position = _cell_center(start_cell)
	landmarks.add_child(start_area)

	_add_box_mesh(start_area, "StartPad", Vector3(0, 0.05, 0), Vector3(3, 0.1, 3), start_material)

	var spawn_point := Marker3D.new()
	spawn_point.name = "SpawnPoint"
	spawn_point.position = Vector3(0, 1, 0)
	start_area.add_child(spawn_point)

	var start_sign := Label3D.new()
	start_sign.name = "StartSign"
	start_sign.position = Vector3(0, 2, -1.4)
	start_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	start_sign.text = "開始エリア"
	start_area.add_child(start_sign)

func _build_exit_terminal_area(landmarks: Node3D, exit_cell: Vector2i) -> void:
	var exit_area := Node3D.new()
	exit_area.name = "ExitTerminalArea"
	exit_area.position = _cell_center(exit_cell)
	landmarks.add_child(exit_area)

	_add_box_mesh(exit_area, "ExitPad", Vector3(0, 0.05, 0), Vector3(3, 0.1, 3), exit_material)
	_add_static_box(exit_area, "TerminalBase", Vector3(0, 0.75, 0), Vector3(1.2, 1.5, 0.6), exit_material)
	_add_box_mesh(exit_area, "TerminalScreen", Vector3(0, 1.8, -0.35), Vector3(0.9, 0.5, 0.05), code_material)

	var code_input := Marker3D.new()
	code_input.name = "CodeInputPoint"
	code_input.position = Vector3(0, 1.2, 1.4)
	exit_area.add_child(code_input)

	var exit_sign := Label3D.new()
	exit_sign.name = "ExitSign"
	exit_sign.position = Vector3(0, 2.3, -1.9)
	exit_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	exit_sign.text = "非常口"
	exit_area.add_child(exit_sign)

	var exit_door := AnimatableBody3D.new()
	exit_door.name = "ExitDoor"
	exit_door.position = Vector3(0, 1.2, -1.7)
	exit_area.add_child(exit_door)

	var door_shape := CollisionShape3D.new()
	door_shape.name = "CollisionShape3D"
	var door_box := BoxShape3D.new()
	door_box.size = Vector3(1.8, 2.4, 0.3)
	door_shape.shape = door_box
	exit_door.add_child(door_shape)

	var door_mesh := MeshInstance3D.new()
	door_mesh.name = "MeshInstance3D"
	var door_box_mesh := BoxMesh.new()
	door_box_mesh.size = Vector3(1.8, 2.4, 0.3)
	door_mesh.mesh = door_box_mesh
	door_mesh.material_override = gate_material
	exit_door.add_child(door_mesh)

	var open_target := Marker3D.new()
	open_target.name = "DoorOpenTarget"
	open_target.position = Vector3(2.5, 1.2, -1.7)
	exit_area.add_child(open_target)

	var escape_walk := Marker3D.new()
	escape_walk.name = "EscapeWalkPoint"
	escape_walk.position = Vector3(0, 0.2, -3.2)
	exit_area.add_child(escape_walk)

func _build_code_spots(landmarks: Node3D, code_cells: Array[Vector2i]) -> void:
	var code_spots := Node3D.new()
	code_spots.name = "CodeLetterSpots"
	landmarks.add_child(code_spots)

	for index in code_cells.size():
		var cell := code_cells[index]
		var spot := Node3D.new()
		spot.name = "CodeSpot%s" % ALPHABET_NAMES[index]
		spot.position = _cell_center(cell)
		code_spots.add_child(spot)

		_add_static_box(spot, "Pedestal", Vector3(0, 0.6, 0), Vector3(1, 1.2, 1), wall_material)
		_add_box_mesh(spot, "Socket", Vector3(0, 1.25, 0), Vector3(0.45, 0.18, 0.45), code_material)

		var spawn_point := Marker3D.new()
		spawn_point.name = "LetterSpawnPoint"
		spawn_point.position = Vector3(0, 1.4, 0)
		spot.add_child(spawn_point)

func _build_patrol_route(landmarks: Node3D, patrol_cells: Array[Vector2i]) -> void:
	var route := Node3D.new()
	route.name = "EnemyPatrolRoute"
	landmarks.add_child(route)

	for index in patrol_cells.size():
		var marker := Marker3D.new()
		marker.name = "Point%02d" % index
		marker.position = _cell_center(patrol_cells[index]) + Vector3(0, 0.2, 0)
		route.add_child(marker)

func _build_hide_spots(landmarks: Node3D, locker_cells: Array[Vector2i]) -> void:
	var hide_spots := Node3D.new()
	hide_spots.name = "HideSpots"
	landmarks.add_child(hide_spots)

	for index in locker_cells.size():
		var cell := locker_cells[index]
		var center := _cell_center(cell)
		var facing := _facing_to_map_center(center)
		var locker_position := center - facing * (CELL_SIZE * 0.32)

		var locker := Node3D.new()
		locker.name = "Locker%s" % ALPHABET_NAMES[index]
		locker.position = locker_position
		locker.rotation.y = atan2(facing.x, facing.z)
		hide_spots.add_child(locker)

		_add_static_box(locker, "LockerBody", Vector3(0, 1, 0), Vector3(1.2, 2.0, 0.3), locker_material)
		_add_box_mesh(locker, "LockerTrim", Vector3(0, 1.15, 0.17), Vector3(0.85, 1.15, 0.08), locker_trim_material)

		var locker_label := Label3D.new()
		locker_label.name = "LockerLabel"
		locker_label.position = Vector3(0, 2.35, 0.45)
		locker_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		locker_label.text = "ロッカー"
		locker.add_child(locker_label)

		var area := Area3D.new()
		area.name = "InteractArea"
		area.position = Vector3(0, 1, 1.15)
		locker.add_child(area)

		var area_shape := CollisionShape3D.new()
		area_shape.name = "CollisionShape3D"
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(1.2, 2.0, 1.0)
		area_shape.shape = box_shape
		area.add_child(area_shape)

		var hide_point := Marker3D.new()
		hide_point.name = "HidePoint"
		hide_point.position = Vector3(0, 0.2, -0.9)
		locker.add_child(hide_point)

		var exit_point := Marker3D.new()
		exit_point.name = "ExitPoint"
		exit_point.position = Vector3(0, 0.2, 1.8)
		locker.add_child(exit_point)

func _build_lure_spots(landmarks: Node3D, lure_cells: Array[Vector2i]) -> void:
	var lure_spots := Node3D.new()
	lure_spots.name = "LureSpots"
	landmarks.add_child(lure_spots)

	for index in lure_cells.size():
		var cell := lure_cells[index]
		var spot := Node3D.new()
		spot.name = "LureSpot%s" % ALPHABET_NAMES[index]
		spot.position = _cell_center(cell)
		lure_spots.add_child(spot)

		_add_static_box(spot, "BeaconBody", Vector3(0, 0.6, 0), Vector3(0.8, 1.2, 0.8), beacon_material)
		_add_box_mesh(spot, "BeaconTop", Vector3(0, 1.45, 0), Vector3(0.35, 0.2, 0.35), code_material)

		var beacon_label := Label3D.new()
		beacon_label.name = "BeaconLabel"
		beacon_label.position = Vector3(0, 2.15, 0)
		beacon_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		beacon_label.text = "ベルポイント"
		spot.add_child(beacon_label)

		var lure_point := Marker3D.new()
		lure_point.name = "LurePoint"
		lure_point.position = Vector3(0, 1.1, 0)
		spot.add_child(lure_point)

func _generate_open_edges() -> Dictionary:
	var open_edges := {}
	var visited := {}
	var start := Vector2i(rng.randi_range(0, CELL_COUNT - 1), rng.randi_range(0, CELL_COUNT - 1))
	var stack: Array[Vector2i] = []
	stack.append(start)
	visited[_cell_key(start)] = true

	while not stack.is_empty():
		var current: Vector2i = stack[stack.size() - 1]
		var candidates: Array[Vector2i] = _unvisited_neighbors(current, visited)
		if candidates.is_empty():
			stack.pop_back()
			continue

		var next_cell: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
		open_edges[_edge_key(current, next_cell)] = true
		visited[_cell_key(next_cell)] = true
		stack.append(next_cell)

	# Add extra loop connections to make routes less predictable and more maze-like.
	var candidate_edges: Array[Dictionary] = []
	for y in CELL_COUNT:
		for x in CELL_COUNT:
			var cell := Vector2i(x, y)
			var edge_directions: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]
			for direction in edge_directions:
				var next_cell: Vector2i = cell + direction
				if not _is_in_bounds(next_cell):
					continue
				var key := _edge_key(cell, next_cell)
				if open_edges.has(key):
					continue
				candidate_edges.append({"a": cell, "b": next_cell})

	candidate_edges.shuffle()
	var loops_to_add := mini(EXTRA_LOOP_EDGES, candidate_edges.size())
	for index in range(loops_to_add):
		var edge: Dictionary = candidate_edges[index]
		open_edges[_edge_key(edge["a"], edge["b"])] = true

	return open_edges

func _build_patrol_walk(start_cell: Vector2i, open_edges: Dictionary) -> Array[Vector2i]:
	var visited := {}
	var walk: Array[Vector2i] = []
	_walk_dfs(start_cell, open_edges, visited, walk)
	if walk.is_empty():
		walk.append(start_cell)

	var compact_walk: Array[Vector2i] = []
	for cell in walk:
		if compact_walk.is_empty() or compact_walk[compact_walk.size() - 1] != cell:
			compact_walk.append(cell)
	return compact_walk

func _walk_dfs(cell: Vector2i, open_edges: Dictionary, visited: Dictionary, walk: Array[Vector2i]) -> void:
	visited[_cell_key(cell)] = true
	walk.append(cell)
	var neighbors := _open_neighbors(cell, open_edges)
	neighbors.shuffle()
	for neighbor in neighbors:
		if visited.has(_cell_key(neighbor)):
			continue
		_walk_dfs(neighbor, open_edges, visited, walk)
		walk.append(cell)

func _unvisited_neighbors(cell: Vector2i, visited: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var directions: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	for direction in directions:
		var next_cell: Vector2i = cell + direction
		if not _is_in_bounds(next_cell):
			continue
		if visited.has(_cell_key(next_cell)):
			continue
		result.append(next_cell)
	return result

func _open_neighbors(cell: Vector2i, open_edges: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var directions: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	for direction in directions:
		var next_cell: Vector2i = cell + direction
		if not _is_in_bounds(next_cell):
			continue
		if _is_edge_open(cell, next_cell, open_edges):
			result.append(next_cell)
	return result

func _pick_cells(count: int, reserved: Dictionary) -> Array[Vector2i]:
	var pool: Array[Vector2i] = []
	for y in CELL_COUNT:
		for x in CELL_COUNT:
			var cell := Vector2i(x, y)
			if reserved.has(_cell_key(cell)):
				continue
			pool.append(cell)

	pool.shuffle()

	var picked: Array[Vector2i] = []
	var pick_count := mini(count, pool.size())
	for index in pick_count:
		picked.append(pool[index])
	return picked

func _facing_to_map_center(point: Vector3) -> Vector3:
	var to_center := -point
	if absf(to_center.x) > absf(to_center.z):
		var x_dir := signf(to_center.x)
		if is_zero_approx(x_dir):
			x_dir = 1.0
		return Vector3(x_dir, 0, 0)

	var z_dir := signf(to_center.z)
	if is_zero_approx(z_dir):
		z_dir = 1.0
	return Vector3(0, 0, z_dir)

func _cell_center(cell: Vector2i) -> Vector3:
	var x := -MAP_HALF_EXTENT + CELL_SIZE * (float(cell.x) + 0.5)
	var z := -MAP_HALF_EXTENT + CELL_SIZE * (float(cell.y) + 0.5)
	return Vector3(x, 0, z)

func _is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < CELL_COUNT and cell.y >= 0 and cell.y < CELL_COUNT

func _is_edge_open(a: Vector2i, b: Vector2i, open_edges: Dictionary) -> bool:
	return open_edges.has(_edge_key(a, b))

func _cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]

func _edge_key(a: Vector2i, b: Vector2i) -> String:
	var first := a
	var second := b
	if b.x < a.x or (b.x == a.x and b.y < a.y):
		first = b
		second = a
	return "%d,%d|%d,%d" % [first.x, first.y, second.x, second.y]

func _add_static_box(parent: Node3D, name: String, position: Vector3, size: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.position = position
	parent.add_child(body)

	var collision_shape := CollisionShape3D.new()
	collision_shape.name = "CollisionShape3D"
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	collision_shape.shape = box_shape
	body.add_child(collision_shape)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "MeshInstance3D"
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = material
	body.add_child(mesh_instance)

	return body

func _add_box_mesh(parent: Node3D, name: String, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = name
	mesh_instance.position = position
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)
	return mesh_instance

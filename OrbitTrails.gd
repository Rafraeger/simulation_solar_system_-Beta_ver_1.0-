# OrbitTrails.gd — Godot 4.x (typed, POP fix + CameraDistance mode)
extends Node3D
class_name OrbitTrails

# ==== Ukuran dasar titik (world) ====
@export_enum("Constant_AU", "Relative_To_Body_Radius") var size_mode: int = 1
@export var dot_radius_au: float = 0.005
@export var dot_radius_body_factor: float = 0.30
@export var dot_radius_min_au: float = 5e-5
@export var dot_radius_max_au: float = 0.01   # naikin dikit biar kelihatan dari jauh

# ==== Scaling dinamis ====
@export_enum("None","ScreenSpaceMin","ZDepth","CameraDistance") var dynamic_scale_mode: int = 3

# (A) Screen-space minimum
@export var ensure_min_screen_px: float = 3.0
@export var cap_max_screen_px: float = 12.0
@export var camera_path: NodePath

# (B) ZDepth (fungsi: |cam.z - z_plane|)
@export var z_plane: float = 0.0
@export var z_near: float = 0.0
@export var z_far: float = 30.0
@export var z_scale_near: float = 1.0
@export var z_scale_far: float = 28.0
@export var z_ease_exp: float = 1.7
@export var combine_with_screen_min: bool = true

# (C) CameraDistance (fungsi: jarak kamera ke titik orbit)
@export var d_near: float = 1.0     # AU → skala ~ dist_scale_near
@export var d_far: float = 60.0     # AU → skala ~ dist_scale_far
@export var dist_scale_near: float = 0.8
@export var dist_scale_far: float = 10.0
@export var dist_ease_exp: float = 1.3

# ==== Sampling & panjang jejak ====
@export var max_points_per_body: int = 900
@export var min_step_distance_au: float = 0.05
@export var record_every_seconds: float = 0.0

# ==== Lain-lain ====
@export var include_stars: bool = false
@export_range(0.0, 1.0, 0.01) var tint_strength: float = 0.8

# ---------- data per planet ----------
class TrailData:
	var body: Body
	var mmi: MultiMeshInstance3D
	var mm: MultiMesh
	var positions_world: PackedVector3Array
	var head: int = 0
	var count: int = 0
	var last_pos_world: Vector3 = Vector3.ZERO
	var has_last: bool = false
	var t_accum: float = 0.0
	var base_dot_r_au: float = 0.001

var _trails: Array[TrailData] = []
var _sphere_mesh: SphereMesh
var _cam: Camera3D

func _ready() -> void:
	_build_dot_mesh_base()
	_scan_bodies_fresh()
	_resolve_camera()

func _process(_dt: float) -> void:
	_resolve_camera()
	_apply_dynamic_scaling()  # transform SELALU di-update di sini (POP fix)

func _physics_process(dt: float) -> void:
	if _needs_rescan():
		_clear_all()
		_scan_bodies_fresh()

	for tr: TrailData in _trails:
		if not is_instance_valid(tr.body): continue

		var pos_world: Vector3 = tr.body.position_au
		var add: bool = false

		if not tr.has_last:
			add = true
		else:
			var moved: float = pos_world.distance_to(tr.last_pos_world)
			if moved >= min_step_distance_au:
				add = true
			elif record_every_seconds > 0.0:
				tr.t_accum += dt
				if tr.t_accum >= record_every_seconds:
					add = true

		if add:
			tr.t_accum = 0.0
			tr.last_pos_world = pos_world
			tr.has_last = true
			_push_point(tr, pos_world)

# ---------- helpers ----------
func _build_dot_mesh_base() -> void:
	_sphere_mesh = SphereMesh.new()
	_sphere_mesh.radius = 1.0
	_sphere_mesh.height = 2.0
	_sphere_mesh.is_hemisphere = false
	_sphere_mesh.radial_segments = 8
	_sphere_mesh.rings = 6

func _resolve_camera() -> void:
	_cam = null
	if camera_path != NodePath():
		var n := get_node_or_null(camera_path)
		if n is Camera3D: _cam = n as Camera3D
	if _cam == null:
		_cam = get_viewport().get_camera_3d()

func _create_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.unshaded = true
	mat.emission_enabled = true
	mat.emission = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	return mat

func _effective_dot_radius_for(b: Body) -> float:
	if size_mode == 0:
		return dot_radius_au
	var r: float = maxf(1e-6, b.visual_radius_au)
	var eff: float = r * dot_radius_body_factor
	return clampf(eff, dot_radius_min_au, dot_radius_max_au)

func _push_point(tr: TrailData, pos_world: Vector3) -> void:
	# HANYA catat data; JANGAN menulis transform di sini (menghindari "pop")
	if tr.positions_world.size() != max_points_per_body:
		tr.positions_world.resize(max_points_per_body)
	tr.positions_world[tr.head] = pos_world
	tr.head = (tr.head + 1) % max_points_per_body
	tr.count = min(tr.count + 1, max_points_per_body)
	tr.mm.visible_instance_count = tr.count
	# transform akan di-update di _apply_dynamic_scaling() pada frame yang sama

func _scan_bodies_fresh() -> void:
	var bodies: Array[Body] = []
	for n: Node in get_tree().get_nodes_in_group("nbody_bodies"):
		if n is Body and is_instance_valid(n):
			var b := n as Body
			if (not include_stars) and b.is_star: continue
			bodies.append(b)

	for b: Body in bodies:
		var tr := TrailData.new()
		tr.body = b
		tr.positions_world = PackedVector3Array()
		tr.base_dot_r_au = _effective_dot_radius_for(b)

		tr.mm = MultiMesh.new()
		tr.mm.mesh = _sphere_mesh
		tr.mm.transform_format = MultiMesh.TRANSFORM_3D
		tr.mm.instance_count = max_points_per_body
		tr.mm.visible_instance_count = 0

		tr.mmi = MultiMeshInstance3D.new()
		tr.mmi.name = "Trail_" + b.name
		tr.mmi.multimesh = tr.mm
		tr.mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var base_col: Color = b.star_emission if b.is_star else b.planet_color
		var col: Color = Color(
			lerpf(1.0, base_col.r, tint_strength),
			lerpf(1.0, base_col.g, tint_strength),
			lerpf(1.0, base_col.b, tint_strength)
		)
		tr.mmi.material_override = _create_material(col)

		add_child(tr.mmi)
		_trails.append(tr)

func _apply_dynamic_scaling() -> void:
	match dynamic_scale_mode:
		0: _apply_base_scale()
		1: _apply_screen_space_scaling()
		2: _apply_zdepth_scaling()
		3: _apply_camera_distance_scaling()

func _iter_indices(tr: TrailData) -> Array[int]:
	var arr: Array[int] = []
	arr.resize(tr.count)
	var start: int = (tr.head - tr.count + max_points_per_body) % max_points_per_body
	for i in tr.count:
		arr[i] = (start + i) % max_points_per_body
	return arr

func _apply_base_scale() -> void:
	for tr: TrailData in _trails:
		var s: float = tr.base_dot_r_au
		var basis: Basis = Basis.IDENTITY.scaled(Vector3(s, s, s))
		for idx in _iter_indices(tr):
			var p_local: Vector3 = to_local(tr.positions_world[idx])
			tr.mm.set_instance_transform(idx, Transform3D(basis, p_local))

func _apply_screen_space_scaling() -> void:
	if _cam == null: return
	var view_h: float = float(get_viewport().get_visible_rect().size.y)
	if view_h <= 0.0: return
	var fov_rad: float = deg_to_rad(_cam.fov)
	var tan_half: float = tan(fov_rad * 0.5)

	for tr: TrailData in _trails:
		for idx in _iter_indices(tr):
			var p_world: Vector3 = tr.positions_world[idx]
			var dist: float = _cam.global_position.distance_to(p_world)
			var r_px_min_world: float = (ensure_min_screen_px / view_h) * dist * tan_half
			var r_px_max_world: float = (cap_max_screen_px / view_h) * dist * tan_half
			var s_final: float = clampf(maxf(tr.base_dot_r_au, r_px_min_world),
										dot_radius_min_au, minf(dot_radius_max_au, r_px_max_world))
			var basis: Basis = Basis.IDENTITY.scaled(Vector3(s_final, s_final, s_final))
			var p_local: Vector3 = to_local(p_world)
			tr.mm.set_instance_transform(idx, Transform3D(basis, p_local))

func _apply_zdepth_scaling() -> void:
	var cam_z: float = 0.0
	if _cam != null: cam_z = _cam.global_position.z
	var z_abs: float = absf(cam_z - z_plane)
	var t: float = 0.0
	if z_far > z_near:
		t = clampf((z_abs - z_near) / (z_far - z_near), 0.0, 1.0)
	var te: float = pow(t, maxf(0.01, z_ease_exp))
	var z_factor: float = lerpf(z_scale_near, z_scale_far, te)

	# opsi gabung dgn minimum px
	var have_cam: bool = _cam != null
	var view_h: float = 0.0
	var tan_half: float = 0.0
	if combine_with_screen_min and have_cam:
		view_h = float(get_viewport().get_visible_rect().size.y)
		if view_h > 0.0:
			var fov_rad: float = deg_to_rad(_cam.fov)
			tan_half = tan(fov_rad * 0.5)

	for tr: TrailData in _trails:
		for idx in _iter_indices(tr):
			var s_world: float = clampf(tr.base_dot_r_au * z_factor, dot_radius_min_au, dot_radius_max_au)
			var s_final: float = s_world
			if combine_with_screen_min and have_cam and view_h > 0.0:
				var p_world: Vector3 = tr.positions_world[idx]
				var dist: float = _cam.global_position.distance_to(p_world)
				var r_px_min_world: float = (ensure_min_screen_px / view_h) * dist * tan_half
				var r_px_max_world: float = (cap_max_screen_px / view_h) * dist * tan_half
				var s_px: float = clampf(r_px_min_world, dot_radius_min_au, minf(dot_radius_max_au, r_px_max_world))
				s_final = maxf(s_world, s_px)
			var basis: Basis = Basis.IDENTITY.scaled(Vector3(s_final, s_final, s_final))
			var p_local: Vector3 = to_local(tr.positions_world[idx])
			tr.mm.set_instance_transform(idx, Transform3D(basis, p_local))

func _apply_camera_distance_scaling() -> void:
	if _cam == null:
		_apply_base_scale()
		return
	for tr: TrailData in _trails:
		for idx in _iter_indices(tr):
			var p_world: Vector3 = tr.positions_world[idx]
			var dist: float = _cam.global_position.distance_to(p_world)
			var t: float = 0.0
			if d_far > d_near:
				t = clampf((dist - d_near) / (d_far - d_near), 0.0, 1.0)
			var te: float = pow(t, maxf(0.01, dist_ease_exp))
			var factor: float = lerpf(dist_scale_near, dist_scale_far, te)
			var s_world: float = clampf(tr.base_dot_r_au * factor, dot_radius_min_au, dot_radius_max_au)

			# (opsional) gabung dengan minimum px biar tetap kelihatan
			if combine_with_screen_min:
				var view_h: float = float(get_viewport().get_visible_rect().size.y)
				if view_h > 0.0:
					var fov_rad: float = deg_to_rad(_cam.fov)
					var tan_half: float = tan(fov_rad * 0.5)
					var r_px_min_world: float = (ensure_min_screen_px / view_h) * dist * tan_half
					var r_px_max_world: float = (cap_max_screen_px / view_h) * dist * tan_half
					var s_px: float = clampf(r_px_min_world, dot_radius_min_au, minf(dot_radius_max_au, r_px_max_world))
					s_world = maxf(s_world, s_px)

			var basis: Basis = Basis.IDENTITY.scaled(Vector3(s_world, s_world, s_world))
			var p_local: Vector3 = to_local(p_world)
			tr.mm.set_instance_transform(idx, Transform3D(basis, p_local))

func _clear_all() -> void:
	for tr: TrailData in _trails:
		if is_instance_valid(tr.mmi): tr.mmi.queue_free()
	_trails.clear()

func _needs_rescan() -> bool:
	var count_group: int = 0
	for n: Node in get_tree().get_nodes_in_group("nbody_bodies"):
		if n is Body and is_instance_valid(n):
			var bb := n as Body
			if (not include_stars) and bb.is_star: continue
			count_group += 1
	if count_group != _trails.size(): return true
	for tr: TrailData in _trails:
		if not is_instance_valid(tr.body): return true
	return false

func clear_trails() -> void:
	for tr: TrailData in _trails:
		tr.head = 0
		tr.count = 0
		tr.has_last = false
		tr.mm.visible_instance_count = 0

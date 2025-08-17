# CircularOrbitSpawner.gd — real-scale, fixed (no has_variable), Godot 4.x
extends Node3D

const G: float = 4.0 * PI * PI  # unit: AU, tahun, massa Matahari

@export var clear_existing_bodies: bool = true
@export var spawn_on_ready: bool = true
@export var ccw_from_plusY: bool = true                  # arah orbit dilihat dari +Y
@export var spawn_root_path: NodePath                    # set ke node SolarSystem (optional)

# Preset real: semi-major axis (a, AU), mass (massa Matahari), radius_km
var PRESETS: Array = [
	{"name":"Sun",     "a":0.0,    "mass":1.0,      "radius_km":696_340.0, "color": Color(1.0,0.95,0.6), "is_star": true, "static": true},
	{"name":"Mercury", "a":0.3871, "mass":1.651e-7, "radius_km":2_440.0,    "color": Color(0.75,0.72,0.66)},
	{"name":"Venus",   "a":0.7233, "mass":2.447e-6, "radius_km":6_052.0,    "color": Color(0.93,0.85,0.66)},
	{"name":"Earth",   "a":1.0000, "mass":3.003e-6, "radius_km":6_371.0,    "color": Color(0.45,0.60,1.00)},
	{"name":"Mars",    "a":1.5237, "mass":3.230e-7, "radius_km":3_390.0,    "color": Color(0.90,0.53,0.33)},
	{"name":"Jupiter", "a":5.2044, "mass":9.545e-4, "radius_km":69_911.0,   "color": Color(0.86,0.78,0.67)},
	{"name":"Saturn",  "a":9.5826, "mass":2.858e-4, "radius_km":58_232.0,   "color": Color(0.95,0.88,0.70)},
	{"name":"Uranus",  "a":19.2184,"mass":4.366e-5, "radius_km":25_362.0,   "color": Color(0.70,0.88,0.92)},
	{"name":"Neptune", "a":30.110, "mass":5.149e-5, "radius_km":24_622.0,   "color": Color(0.44,0.62,0.97)}
]

func _ready() -> void:
	if spawn_on_ready:
		await spawn_system()

func spawn_system() -> void:
	if clear_existing_bodies:
		await _delete_existing_bodies()

	var root_node: Node = get_node_or_null(spawn_root_path)
	if root_node == null:
		root_node = get_parent()
	var root: Node3D = root_node as Node3D
	if root == null:
		push_error("spawn_root_path harus mengarah ke Node3D (mis. SolarSystem).")
		return

	# 1) Buat semua benda
	var bodies := {}
	for p in PRESETS:
		var b: Body = _make_body(p)
		root.add_child(b)
		b.owner = get_tree().edited_scene_root
		bodies[p.name] = b

	# 2) Set posisi/kecepatan circular relatif ke Sun
	var sun: Body = bodies.get("Sun", null)
	if sun == null:
		push_warning("Sun tidak ada di PRESETS.")
		return
	var sign: float = 1.0 if ccw_from_plusY else -1.0

	for p in PRESETS:
		if p.name == "Sun":
			continue
		var a: float = p.a
		if a <= 0.0:
			continue
		var b: Body = bodies[p.name]
		b.position_au = Vector3(a, 0.0, 0.0)
		b.sync_transform()
		var v: float = sqrt(G * sun.mass_solar / a)  # v_circ
		b.velocity_au_per_year = Vector3(0.0, 0.0, sign * v)

	# >>> FIX: update central_body_path hanya bila root = GravitySystem.gd
	# GravitySystem.gd yang kita pakai sebelumnya punya method _get_central()
	# NBodySystem.gd tidak perlu di-set apa pun.
	if root.has_method("_get_central"):
		# asumsikan ia punya export "central_body_path"
		root.set("central_body_path", sun.get_path())

func _make_body(p: Dictionary) -> Body:
	var b := Body.new()
	b.name = p.name
	b.mass_solar = p.mass
	b.radius_km = p.radius_km
	b.is_star = p.get("is_star", false)
	b.is_static = p.get("static", false)
	if not b.is_star:
		b.planet_color = p.color
	return b

func _delete_existing_bodies() -> void:
	var to_del: Array[Node] = []
	for n in get_parent().get_children():
		if n is Body:
			to_del.append(n)
	for n in to_del:
		n.queue_free()
	# beri 2 frame agar queue_free terselesaikan sebelum spawn baru
	await get_tree().process_frame
	await get_tree().process_frame

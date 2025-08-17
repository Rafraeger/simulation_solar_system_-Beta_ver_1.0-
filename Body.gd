# Body.gd — Real scale (Godot 4.x)
extends Node3D
class_name Body

# ===== FISIKA (AU, tahun, massa Matahari) =====
@export_range(0.0, 10.0, 1e-9) var mass_solar: float = 1.0
@export var velocity_au_per_year: Vector3 = Vector3.ZERO
@export var is_static: bool = false  # true: menarik yang lain tapi tidak bergerak

# ===== UKURAN REAL =====
@export var radius_km: float = 6371.0  # Earth default; Sun: 696340
@export var is_star: bool = false      # Sun = true

# ===== TAMPILAN =====
@export var planet_color: Color = Color(0.45, 0.6, 1.0)
@export var star_emission: Color = Color(1.0, 0.95, 0.6)
@export var add_light_for_star: bool = true
@export var star_light_energy: float = 8.0
@export var star_light_range: float = 1500.0

const AU_KM: float = 149_597_870.0

var position_au: Vector3
var visual_radius_au: float = 0.0  # diset saat _ready()

func _ready() -> void:
	# posisi editor dianggap AU
	position_au = global_position
	scale = Vector3.ONE

	# bersihkan visual lama (kalau ada)
	for c in get_children():
		if c is MeshInstance3D:
			c.queue_free()

	# hitung radius AU asli
	visual_radius_au = max(0.0, radius_km / AU_KM)

	# buat sphere baru (benar-benar bulat)
	var mi := MeshInstance3D.new()
	add_child(mi)
	mi.scale = Vector3.ONE

	var sphere := SphereMesh.new()
	sphere.radius = max(0.001, visual_radius_au)  # jangan 0 supaya tetap bisa dirender saat sangat dekat
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	sphere.is_hemisphere = false
	mi.mesh = sphere
# Tambah margin AABB supaya tidak ke-cull ketika sangat kecil/dekat near-plane
# Nilai AU: ambil beberapa kali radius, minimal nilai absolut kecil.
	mi.extra_cull_margin = max(5e-6, sphere.radius * 10.0)
	# material
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	if is_star:
		mat.unshaded = true
		mat.emission_enabled = true
		mat.emission = star_emission
		mi.material_override = mat
		if add_light_for_star:
			_attach_omni_light()
	else:
		mat.unshaded = false
		mat.roughness = 1.0
		mat.albedo_color = planet_color
		mi.material_override = mat

	add_to_group("nbody_bodies")

func sync_transform() -> void:
	global_position = position_au

func _attach_omni_light() -> void:
	if has_node("SunLight"):
		return
	var l := OmniLight3D.new()
	l.name = "SunLight"
	l.light_energy = star_light_energy
	l.omni_range = star_light_range
	add_child(l)

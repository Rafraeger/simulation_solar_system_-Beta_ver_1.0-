# NBodySystem.gd — Godot 4.x
extends Node3D

# Unit: jarak=AU, waktu=tahun, massa=massa Matahari → G*M_sun = 4π²
const G: float = 4.0 * PI * PI

@export var sim_days_per_second: float = 15.0   # kecepatan waktu
@export var softening_au: float = 1e-4          # epsilon buat hindari "meledak" saat sangat dekat
@export var print_energy: bool = false          # nyalakan kalau mau cek stabilitas
@export var energy_every_sec: float = 2.0

var _bodies: Array[Body] = []
var _last_energy_t: float = 0.0

func _ready() -> void:
	_bodies.clear()
	for n in get_tree().get_nodes_in_group("nbody_bodies"):
		if n is Body:
			_bodies.append(n)

func _physics_process(delta: float) -> void:
	if _bodies.is_empty(): return

	var dt_yr: float = (sim_days_per_second / 365.25) * delta
	if dt_yr <= 0.0: return

	# --- KICK (½) ---
	var acc0 := _compute_acc()
	for i in _bodies.size():
		var b: Body = _bodies[i]
		if b.is_static: continue
		b.velocity_au_per_year += acc0[i] * (0.5 * dt_yr)

	# --- DRIFT ---
	for b in _bodies:
		if b.is_static: continue
		b.position_au += b.velocity_au_per_year * dt_yr
		b.sync_transform()

	# --- KICK (½) ---
	var acc1 := _compute_acc()
	for i in _bodies.size():
		var b: Body = _bodies[i]
		if b.is_static: continue
		b.velocity_au_per_year += acc1[i] * (0.5 * dt_yr)

	# (opsional) cek energi total (harus hampir konstan)
	if print_energy:
		_last_energy_t += delta
		if _last_energy_t >= energy_every_sec:
			_last_energy_t = 0.0
			var e := _total_energy()
			print("Total energy ≈ ", e)

func _compute_acc() -> Array[Vector3]:
	var n := _bodies.size()
	var acc: Array[Vector3] = []
	acc.resize(n)
	for i in n: acc[i] = Vector3.ZERO

	var eps2: float = softening_au * softening_au

	for i in n:
		for j in i+1: # j > i
			if j >= n: break
			var bi: Body = _bodies[i]
			var bj: Body = _bodies[j]
			var rij: Vector3 = bj.position_au - bi.position_au
			var r2: float = rij.length_squared() + eps2
			var inv_r3: float = 1.0 / pow(r2, 1.5)

			# a_i karena massa j, a_j karena massa i (aksi=reaksi)
			var a_i: Vector3 = (G * bj.mass_solar) * rij * inv_r3
			var a_j: Vector3 = -(G * bi.mass_solar) * rij * inv_r3
			acc[i] += a_i
			acc[j] += a_j
	return acc

func _total_energy() -> float:
	# cuma buat debug/cek stabilitas
	var ke: float = 0.0
	var pe: float = 0.0
	for i in _bodies.size():
		var b := _bodies[i]
		ke += 0.5 * b.mass_solar * b.velocity_au_per_year.length_squared()
		for j in i+1:
			if j >= _bodies.size(): break
			var rij := (_bodies[j].position_au - b.position_au).length()
			pe -= (G * b.mass_solar * _bodies[j].mass_solar) / max(rij, softening_au)
	return ke + pe

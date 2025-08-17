# NBodySystem.gd — Godot 4.x (Leapfrog; anti "previously freed")
extends Node3D

const G: float = 4.0 * PI * PI  # unit: AU, tahun, massa Matahari

@export var sim_days_per_second: float = 15.0
@export var softening_au: float = 1e-4
@export var print_energy: bool = false
@export var energy_every_sec: float = 2.0

var _last_energy_t: float = 0.0

func _physics_process(delta: float) -> void:
	# Ambil daftar body FRESH tiap frame; skip yang invalid
	var bodies: Array[Body] = []
	for n in get_tree().get_nodes_in_group("nbody_bodies"):
		if n is Body and is_instance_valid(n):
			bodies.append(n)
	if bodies.size() == 0:
		return

	var dt_yr: float = (sim_days_per_second / 365.25) * delta
	if dt_yr <= 0.0:
		return

	# KICK (1/2)
	var a0 := _compute_acc(bodies)
	for i in bodies.size():
		var b := bodies[i]
		if b.is_static: continue
		b.velocity_au_per_year += a0[i] * (0.5 * dt_yr)

	# DRIFT
	for b in bodies:
		if b.is_static: continue
		b.position_au += b.velocity_au_per_year * dt_yr
		b.sync_transform()

	# KICK (1/2)
	var a1 := _compute_acc(bodies)
	for i in bodies.size():
		var b := bodies[i]
		if b.is_static: continue
		b.velocity_au_per_year += a1[i] * (0.5 * dt_yr)

	# (Opsional) cek energi
	if print_energy:
		_last_energy_t += delta
		if _last_energy_t >= energy_every_sec:
			_last_energy_t = 0.0
			print("Total energy ≈ ", _total_energy(bodies))

func _compute_acc(bodies: Array[Body]) -> Array[Vector3]:
	var n := bodies.size()
	var acc: Array[Vector3] = []
	acc.resize(n)
	for i in n: acc[i] = Vector3.ZERO

	var eps2: float = softening_au * softening_au
	for i in n:
		var bi := bodies[i]
		if not is_instance_valid(bi): continue
		for j in i+1:
			if j >= n: break
			var bj := bodies[j]
			if not is_instance_valid(bj): continue
			var rij: Vector3 = bj.position_au - bi.position_au
			var r2: float = rij.length_squared() + eps2
			var inv_r3: float = 1.0 / pow(r2, 1.5)
			acc[i] += (G * bj.mass_solar) * rij * inv_r3
			acc[j] += -(G * bi.mass_solar) * rij * inv_r3
	return acc

func _total_energy(bodies: Array[Body]) -> float:
	var ke := 0.0
	var pe := 0.0
	for i in bodies.size():
		var b := bodies[i]
		if not is_instance_valid(b): continue
		ke += 0.5 * b.mass_solar * b.velocity_au_per_year.length_squared()
		for j in i+1:
			if j >= bodies.size(): break
			var bj := bodies[j]
			if not is_instance_valid(bj): continue
			var rij := (bj.position_au - b.position_au).length()
			pe -= (G * b.mass_solar * bj.mass_solar) / max(rij, softening_au)
	return ke + pe

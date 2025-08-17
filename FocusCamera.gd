# FocusCamera.gd — Godot 4.x (typed)
extends Camera3D
class_name FocusCamera

# ========= Target cycle (TAB & dropdown HUD) =========
@export var cycle_names: PackedStringArray = [
	"Sun","Mercury","Venus","Earth","Mars","Jupiter","Saturn","Uranus","Neptune"
]

# ========= Kontrol & parameter =========
# Orbit/lock
@export var frame_kali_radius: float = 5.0          # F → jarak awal = k × radius target
@export var rotate_sens: float = 0.01               # RMB drag
@export var zoom_sens: float = 1.0                  # scroll: delta jarak = sens × radius

# Batas jarak saat lock (hindari terlalu dekat)
@export var zoom_min_multiplier: float = 1.2        # min jarak = 1.2 × R + offset
@export var max_distance_factor: float = 200.0      # max jarak = 200 × R
@export var min_surface_offset_km: float = 1500.0   # offset aman di atas permukaan

# Free-fly
@export var move_speed: float = 8.0                 # AU/s (diubah HUD dalam satuan "c")
@export var sprint_mult: float = 4.0
@export var freefly_dolly_step_au: float = 0.5      # scroll saat unlock

# Lock toggle dengan SETTER via backing variable (tanpa 'field')
var _lock_to_target: bool = true
@export var lock_to_target: bool:
	set(value):
		_lock_to_target = value
		if _lock_to_target and is_instance_valid(_target):
			_frame_target()       # pasang jarak aman + arahkan kamera
		_update_clipplanes()      # pastikan planet & trails langsung terlihat
	get:
		return _lock_to_target

# Opsional: otomatis menghadap sisi siang saat frame
@export var sun_path: NodePath

const AU_KM: float = 149_597_870.0

# ========= State =========
var _target: Body
var _sun: Node3D
var _yaw: float = 0.0
var _pitch: float = -0.25
var _drag: bool = false
var _idx: int = 0
var _orbit_distance: float = 1.0   # AU

func _ready() -> void:
	make_current()
	if sun_path != NodePath():
		_sun = get_node_or_null(sun_path) as Node3D
	if cycle_names.size() > 0:
		_select_target_by_index(0)
	_update_clipplanes()

func _unhandled_input(e: InputEvent) -> void:
	# Mouse look (RMB drag)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		_yaw   -= e.relative.x * rotate_sens
		_pitch  = clamp(_pitch - e.relative.y * rotate_sens, -1.2, 1.2)

	# Scroll = zoom/dolly
	if e is InputEventMouseButton and e.pressed and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var dir: int = -1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		_dolly(dir)

	# Keyboard hotkeys
	if e is InputEventKey and e.pressed:
		match e.physical_keycode:
			KEY_TAB:
				_idx = (_idx + 1) % cycle_names.size()
				_select_target_by_index(_idx)
			KEY_F:
				_frame_target()
			KEY_R:
				_yaw = 0.0
				_pitch = -0.25
				_frame_target()
			KEY_L:
				lock_to_target = !lock_to_target   # setter handle frame+clip
			KEY_EQUAL, KEY_KP_ADD:
				move_speed *= 1.25
			KEY_MINUS, KEY_KP_SUBTRACT:
				move_speed = max(0.1, move_speed / 1.25)

func _process(dt: float) -> void:
	# arah dari yaw/pitch
	var dir: Vector3 = Vector3(
		cos(_pitch) * sin(_yaw),
		sin(_pitch),
		cos(_pitch) * cos(_yaw)
	)

	if is_instance_valid(_target) and lock_to_target:
		# mode orbit (lock)
		var pivot: Vector3 = _target.global_position
		global_position = pivot - dir * _orbit_distance
		look_at(pivot, Vector3.UP)
	else:
		# mode free-fly
		look_at(global_position + dir, Vector3.UP)
		var spd: float = move_speed * (sprint_mult if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		var move: Vector3 = Vector3.ZERO
		if Input.is_key_pressed(KEY_W): move -= transform.basis.z
		if Input.is_key_pressed(KEY_S): move += transform.basis.z
		if Input.is_key_pressed(KEY_A): move -= transform.basis.x
		if Input.is_key_pressed(KEY_D): move += transform.basis.x
		if Input.is_key_pressed(KEY_Q): move -= transform.basis.y
		if Input.is_key_pressed(KEY_E): move += transform.basis.y
		if move != Vector3.ZERO:
			global_translate(move.normalized() * spd * dt)
			_update_clipplanes()

# ============ API untuk GameHUD ============
func _select_target_by_index(i: int) -> void:
	if i < 0 or i >= cycle_names.size():
		return
	var nm: String = cycle_names[i]
	var node: Node = get_tree().get_root().find_child(nm, true, false)
	if node is Body:
		_target = node as Body
		_frame_target()

func _frame_target() -> void:
	if not is_instance_valid(_target):
		return
	var r: float = max(1e-6, _target.visual_radius_au)  # AU
	var off_au: float = max(0.0, min_surface_offset_km / AU_KM)
	# jarak aman (k × radius + offset)
	_orbit_distance = max(_orbit_distance, frame_kali_radius * r + off_au)

	# arahkan kamera — jika ada Sun, pilih sisi siang
	var pivot := _target.global_position
	var dir: Vector3
	if is_instance_valid(_sun):
		var to_sun := (_sun.global_position - pivot).normalized()
		dir = -to_sun
		_yaw = atan2(dir.x, dir.z)
		_pitch = asin(dir.y)
	else:
		dir = Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw))

	global_position = pivot - dir * _orbit_distance
	look_at(pivot, Vector3.UP)
	_update_clipplanes()

# ============ Helpers internal ============
func _dolly(dir_sign: int) -> void:
	if is_instance_valid(_target) and lock_to_target:
		var r: float = max(1e-6, _target.visual_radius_au)
		var step: float = zoom_sens * r
		_orbit_distance += float(dir_sign) * step

		# clamp jarak orbit: tidak boleh menembus permukaan
		var off_au: float = max(0.0, min_surface_offset_km / AU_KM)
		var min_dist: float = zoom_min_multiplier * r + off_au
		var max_dist: float = max_distance_factor * r
		_orbit_distance = clamp(_orbit_distance, min_dist, max_dist)

		# reposisi mengelilingi target
		var dir: Vector3 = Vector3(
			cos(_pitch) * sin(_yaw),
			sin(_pitch),
			cos(_pitch) * cos(_yaw)
		)
		global_position = _target.global_position - dir * _orbit_distance
		look_at(_target.global_position, Vector3.UP)
	else:
		# free-fly: dolly sepanjang arah pandang
		var dir_vec: Vector3 = -transform.basis.z
		global_translate(dir_vec * float(dir_sign) * freefly_dolly_step_au)

	_update_clipplanes()

func _update_clipplanes() -> void:
	var near_t: float = 1e-4
	var far_t: float = 200.0

	if is_instance_valid(_target):
		var r: float = max(1e-6, _target.visual_radius_au)
		if lock_to_target:
			var gap: float = max(1e-6, _orbit_distance - r)  # kamera → permukaan
			# Pakai jarak ORBIT untuk menentukan near agar presisi bagus di planet kecil.
			# 10% dari jarak orbit, diklem supaya tidak memotong planet.
			var near_by_dist := 0.1 * _orbit_distance
			near_t = clamp(near_by_dist, 1e-5, gap * 0.4)
			# Far cukup besar relatif jarak orbit (memperbaiki presisi dibanding 200 AU fix)
			far_t = max(50.0, _orbit_distance * 100.0)
		else:
			near_t = 1e-3
			far_t = max(200.0, global_position.length() * 2.0)

	near = near_t
	far  = far_t

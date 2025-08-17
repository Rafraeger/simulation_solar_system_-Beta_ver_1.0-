# FreeOrbitCamera.gd
extends Camera3D

@export var target_path: NodePath
@export var distance: float = 8.0
@export var rotate_sens := 0.01
@export var zoom_sens := 1.0
@export var move_speed := 8.0
@export var sprint_mult := 4.0

var _t: Node3D
var _yaw := 0.0
var _pitch := -0.25
var _drag := false
var _orbit_mode := true
var _pivot := Vector3.ZERO

func _ready() -> void:
	make_current()
	if target_path != NodePath():
		_t = get_node(target_path)
	_orbit_mode = _t != null
	_pivot = _t.global_position if _t else global_position - transform.basis.z * distance

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		_yaw   -= e.relative.x * rotate_sens
		_pitch  = clamp(_pitch - e.relative.y * rotate_sens, -1.2, 1.2)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed and _orbit_mode:
		distance = max(1.0, distance - zoom_sens)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed and _orbit_mode:
		distance += zoom_sens
	elif e is InputEventKey and e.pressed and e.physical_keycode == KEY_O:
		_orbit_mode = !_orbit_mode

func _process(dt: float) -> void:
	if _t:
		_pivot = _t.global_position

	var forward := Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw))

	if _orbit_mode:
		global_position = _pivot - forward * distance
		look_at(_pivot, Vector3.UP)
	else:
		# free-fly: arahkan kamera lalu gerakkan dengan WASD + QE
		look_at(global_position + forward, Vector3.UP)
		var spd := move_speed * (sprint_mult if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		var move := Vector3.ZERO
		if Input.is_key_pressed(KEY_W): move -= transform.basis.z
		if Input.is_key_pressed(KEY_S): move += transform.basis.z
		if Input.is_key_pressed(KEY_A): move -= transform.basis.x
		if Input.is_key_pressed(KEY_D): move += transform.basis.x
		if Input.is_key_pressed(KEY_Q): move -= transform.basis.y
		if Input.is_key_pressed(KEY_E): move += transform.basis.y
		global_translate(move * spd * dt)

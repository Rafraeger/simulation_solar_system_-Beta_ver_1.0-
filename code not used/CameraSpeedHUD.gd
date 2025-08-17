# CameraSpeedHUD.gd — Godot 4.x (typed)
extends CanvasLayer

# NodePath ke komponen UI & kamera
@export var camera_path: NodePath
@export var slider_path: NodePath
@export var readout_label_path: NodePath

# Konversi kecepatan cahaya
const AU_PER_YEAR_C: float = 63241.0
const SECONDS_PER_YEAR: float = 365.25 * 24.0 * 3600.0
const C_AU_PER_SEC: float = AU_PER_YEAR_C / SECONDS_PER_YEAR  # ≈ 0.002005 AU/s

# Rentang & skala slider (dalam "c")
@export var c_min: float = 0.001
@export var c_max: float = 20.0
@export var default_c: float = 0.1
@export var use_log_scale: bool = true  # log-scale biar enak dari lambat s/d cepat

var _cam: Node
var _slider: HSlider
var _label: Label

func _ready() -> void:
	_cam = get_node_or_null(camera_path)
	_slider = get_node_or_null(slider_path) as HSlider
	_label = get_node_or_null(readout_label_path) as Label

	if _cam == null:
		push_error("CameraSpeedHUD: 'camera_path' belum diisi (harus ke FocusCamera).")
		return
	if _slider == null or _label == null:
		push_error("CameraSpeedHUD: 'slider_path' / 'readout_label_path' belum diisi.")
		return

	# Setup slider [0..1] → mapping ke [c_min..c_max]
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.001
	_slider.value_changed.connect(_on_slider_changed)

	# Set nilai awal
	_slider.value = _c_to_ui(default_c)
	_apply_speed_from_ui(_slider.value)

func _on_slider_changed(val: float) -> void:
	_apply_speed_from_ui(val)

func _apply_speed_from_ui(t: float) -> void:
	var c_mult: float = _ui_to_c(t)
	var v_au_s: float = c_mult * C_AU_PER_SEC
	_cam.set("move_speed", v_au_s)  # FocusCamera.gd punya export var move_speed: float
	_refresh_readout(c_mult, v_au_s)

func _refresh_readout(c_mult: float, v_au_s: float) -> void:
	_label.text = "Speed: %.3f c (%.6f AU/s)" % [c_mult, v_au_s]

# --- mapping helper ---
func _ui_to_c(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return pow(10.0, lerpf(_log10(c_min), _log10(c_max), t)) if use_log_scale \
		else lerpf(c_min, c_max, t)

func _c_to_ui(c_mult: float) -> float:
	c_mult = clampf(c_mult, c_min, c_max)
	return inverse_lerp(_log10(c_min), _log10(c_max), _log10(c_mult)) if use_log_scale \
		else inverse_lerp(c_min, c_max, c_mult)

func _log10(x: float) -> float:
	return log(x) / log(10.0)

# GameHUD.gd — Godot 4.x (typed, all-in-one HUD + Frame/Offset sliders)
extends CanvasLayer
class_name GameHUD

# ==== TARGET NODES ====
@export var trails_path: NodePath          # OrbitTrails
@export var camera_path: NodePath          # Camera3D (FocusCamera.gd)

# ==== UI NODES ====
@export var toggle_button_path: NodePath   # Button "Trails: ON/OFF"
@export var clear_button_path: NodePath    # Button "Clear"
@export var slider_path: NodePath          # HSlider "Speed"
@export var readout_label_path: NodePath   # Label "Speed readout"
@export var lock_button_path: NodePath     # Button "Lock"
@export var target_dropdown_path: NodePath # OptionButton "Target"

# NEW: sliders untuk jarak frame & offset permukaan
@export var frame_mult_slider_path: NodePath        # HSlider "Frame Distance"
@export var frame_mult_readout_path: NodePath       # Label "Frame readout"
@export var offset_km_slider_path: NodePath         # HSlider "Min Surface Offset (km)"
@export var offset_km_readout_path: NodePath        # Label "Offset readout"

# ==== SPEED (in c) ====
const AU_PER_YEAR_C: float = 63241.0
const SECONDS_PER_YEAR: float = 365.25 * 24.0 * 3600.0
const C_AU_PER_SEC: float = AU_PER_YEAR_C / SECONDS_PER_YEAR  # ≈ 0.002005 AU/s
@export var c_min: float = 0.001
@export var c_max: float = 20.0
@export var default_c: float = 0.1
@export var use_log_scale: bool = true

# Hotkeys (untuk Trails)
@export var enable_hotkeys: bool = true    # T=toggle trails, Y=clear trails

# ==== Range slider baru ====
@export var frame_mult_min: float = 1.0
@export var frame_mult_max: float = 15.0
@export var frame_mult_step: float = 0.1
@export var frame_mult_default: float = 5.0

@export var offset_km_min: float = 0.0
@export var offset_km_max: float = 50000.0
@export var offset_km_step: float = 100.0
@export var offset_km_default: float = 1500.0

# ---- refs ----
var _trails: Node3D
var _cam: Node
var _btn_toggle: Button
var _btn_clear: Button
var _slider: HSlider
var _label: Label
var _btn_lock: Button
var _dd_target: OptionButton

var _frame_slider: HSlider
var _frame_label: Label
var _offset_slider: HSlider
var _offset_label: Label

func _ready() -> void:
	# Ambil node
	_trails = get_node_or_null(trails_path) as Node3D
	_cam = get_node_or_null(camera_path)
	_btn_toggle = get_node_or_null(toggle_button_path) as Button
	_btn_clear  = get_node_or_null(clear_button_path) as Button
	_slider     = get_node_or_null(slider_path) as HSlider
	_label      = get_node_or_null(readout_label_path) as Label
	_btn_lock   = get_node_or_null(lock_button_path) as Button
	_dd_target  = get_node_or_null(target_dropdown_path) as OptionButton

	_frame_slider = get_node_or_null(frame_mult_slider_path) as HSlider
	_frame_label  = get_node_or_null(frame_mult_readout_path) as Label
	_offset_slider = get_node_or_null(offset_km_slider_path) as HSlider
	_offset_label  = get_node_or_null(offset_km_readout_path) as Label

	# Validasi minimal
	if _trails == null: push_error("GameHUD: trails_path belum diisi."); return
	if _cam == null:    push_error("GameHUD: camera_path belum diisi."); return
	if _btn_toggle == null or _btn_clear == null or _slider == null or _label == null:
		push_error("GameHUD: path tombol/slider/label speed belum diisi."); return
	if _btn_lock == null or _dd_target == null:
		push_error("GameHUD: path tombol Lock/Target belum diisi."); return
	if _frame_slider == null or _frame_label == null or _offset_slider == null or _offset_label == null:
		push_error("GameHUD: path slider/label Frame/Offset belum diisi."); return

	# --- Trails ---
	_btn_toggle.pressed.connect(_on_toggle_trails)
	_btn_clear.pressed.connect(_on_clear_trails)
	_refresh_trails_button_text()

	# --- Speed slider (0..1 → c_min..c_max) ---
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.001
	_slider.value_changed.connect(_on_speed_slider_changed)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.custom_minimum_size.x = 300.0
	_slider.value = _c_to_ui(default_c)
	_apply_speed_from_ui(_slider.value)

	# --- Lock + Targets ---
	_btn_lock.pressed.connect(_on_lock_toggle)
	_refresh_lock_text()
	_fill_targets_from_camera()

	# --- Frame Distance slider ---
	_frame_slider.min_value = frame_mult_min
	_frame_slider.max_value = frame_mult_max
	_frame_slider.step = frame_mult_step
	_frame_slider.value_changed.connect(_on_frame_mult_changed)
	# ambil nilai awal dari kamera jika ada; kalau tidak, pakai default
	var fm := float(_cam.get("frame_kali_radius")) if _cam.has_method("get") else frame_mult_default
	if fm <= 0.0: fm = frame_mult_default
	_frame_slider.value = clampf(fm, frame_mult_min, frame_mult_max)
	_on_frame_mult_changed(_frame_slider.value)

	# --- Offset (km) slider ---
	_offset_slider.min_value = offset_km_min
	_offset_slider.max_value = offset_km_max
	_offset_slider.step = offset_km_step
	_offset_slider.value_changed.connect(_on_offset_km_changed)
	var off := float(_cam.get("min_surface_offset_km")) if _cam.has_method("get") else offset_km_default
	if off < 0.0: off = offset_km_default
	_offset_slider.value = clampf(off, offset_km_min, offset_km_max)
	_on_offset_km_changed(_offset_slider.value)

	# Hotkeys Trails
	if enable_hotkeys:
		_ensure_input_actions()

func _unhandled_input(e: InputEvent) -> void:
	if not enable_hotkeys: return
	if e.is_action_pressed("toggle_trails"):
		_on_toggle_trails()
	elif e.is_action_pressed("clear_trails"):
		_on_clear_trails()

# ===== Trails =====
func _on_toggle_trails() -> void:
	_trails.visible = not _trails.visible
	if _trails.has_method("set_record_enabled"):
		_trails.call("set_record_enabled", _trails.visible)
	_refresh_trails_button_text()

func _on_clear_trails() -> void:
	if _trails.has_method("clear_trails"):
		_trails.call("clear_trails")

func _refresh_trails_button_text() -> void:
	_btn_toggle.text = "Trails: ON" if _trails.visible else "Trails: OFF"

# ===== Speed (c) =====
func _on_speed_slider_changed(val: float) -> void:
	_apply_speed_from_ui(val)

func _apply_speed_from_ui(t: float) -> void:
	var c_mult: float = _ui_to_c(t)
	var v_au_s: float = c_mult * C_AU_PER_SEC
	_cam.set("move_speed", v_au_s)
	_label.text = "Speed: %.3f c (%.6f AU/s)" % [c_mult, v_au_s]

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

# ===== Lock / Target =====
func _on_lock_toggle() -> void:
	var locked := not bool(_cam.get("lock_to_target"))
	_cam.set("lock_to_target", locked)
	if locked and _cam.has_method("_frame_target"):
		_cam.call("_frame_target")
	_refresh_lock_text()

func _refresh_lock_text() -> void:
	var locked := bool(_cam.get("lock_to_target"))
	_btn_lock.text = "Lock: ON" if locked else "Lock: OFF"

func _fill_targets_from_camera() -> void:
	_dd_target.clear()
	var names: PackedStringArray = []
	var prop = _cam.get("cycle_names")
	if typeof(prop) == TYPE_PACKED_STRING_ARRAY:
		names = prop
	if names.is_empty():
		for n in get_tree().get_nodes_in_group("nbody_bodies"):
			if n is Node: names.append(n.name)
	for i in names.size():
		_dd_target.add_item(names[i], i)
	_dd_target.item_selected.connect(_on_target_selected)

func _on_target_selected(index: int) -> void:
	if _cam.has_method("_select_target_by_index"):
		_cam.call("_select_target_by_index", index)
	if _cam.has_method("_frame_target"):
		_cam.call("_frame_target")

# ===== Frame / Offset sliders =====
func _on_frame_mult_changed(val: float) -> void:
	_cam.set("frame_kali_radius", val)
	if is_instance_valid(_frame_label):
		_frame_label.text = "Frame Distance: %.1f × R" % val
	# re-frame agar jarak baru langsung dipakai
	if _cam.has_method("_frame_target"):
		_cam.call("_frame_target")

func _on_offset_km_changed(val: float) -> void:
	_cam.set("min_surface_offset_km", val)
	if is_instance_valid(_offset_label):
		_offset_label.text = "Min Surface Offset: %.0f km" % val
	# re-frame untuk menerapkan clamp offset baru
	if _cam.has_method("_frame_target"):
		_cam.call("_frame_target")

# ===== Hotkeys (T/Y) =====
func _ensure_input_actions() -> void:
	if not InputMap.has_action("toggle_trails"):
		InputMap.add_action("toggle_trails")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_T
		InputMap.action_add_event("toggle_trails", ev)
	if not InputMap.has_action("clear_trails"):
		InputMap.add_action("clear_trails")
		var ev2 := InputEventKey.new()
		ev2.physical_keycode = KEY_Y
		InputMap.action_add_event("clear_trails", ev2)

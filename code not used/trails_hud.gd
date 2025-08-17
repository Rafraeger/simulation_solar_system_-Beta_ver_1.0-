# TrailsHUD.gd — Godot 4.x (typed, robust NodePath wiring)
extends CanvasLayer

# Drag ini ke node OrbitTrails kamu
@export var trails_path: NodePath

# Drag masing-masing ke tombol di scene-mu (apa pun nama & lokasinya)
@export var toggle_button_path: NodePath
@export var clear_button_path: NodePath

var _trails: Node3D
var _btn_toggle: Button
var _btn_clear: Button

func _ready() -> void:
	# Ambil referensi node yang diekspor
	_trails = get_node_or_null(trails_path) as Node3D
	_btn_toggle = get_node_or_null(toggle_button_path) as Button
	_btn_clear  = get_node_or_null(clear_button_path) as Button

	# Cek semua ada
	if _trails == null:
		push_error("TrailsHUD: 'trails_path' belum diisi (OrbitTrails).")
		return
	if _btn_toggle == null:
		push_error("TrailsHUD: 'toggle_button_path' belum diisi atau bukan Button.")
		return
	if _btn_clear == null:
		push_error("TrailsHUD: 'clear_button_path' belum diisi atau bukan Button.")
		return

	# Hubungkan tombol
	_btn_toggle.pressed.connect(_on_toggle_pressed)
	_btn_clear.pressed.connect(_on_clear_pressed)

	# (opsional) hotkeys T/Y — aman walau sudah ada di Input Map
	_ensure_input_actions()
	_refresh_button()

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("toggle_trails"):
		_on_toggle_pressed()
	elif e.is_action_pressed("clear_trails"):
		_on_clear_pressed()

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

func _on_toggle_pressed() -> void:
	_trails.visible = not _trails.visible
	if _trails.has_method("set_record_enabled"):
		_trails.call("set_record_enabled", _trails.visible)  # pause/lanjut rekam
	_refresh_button()

func _on_clear_pressed() -> void:
	if _trails.has_method("clear_trails"):
		_trails.call("clear_trails")

func _refresh_button() -> void:
	_btn_toggle.text = "Trails: ON" if _trails.visible else "Trails: OFF"

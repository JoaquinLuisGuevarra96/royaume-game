extends Camera3D

const PAN_SPEED := 400.0
const ZOOM_IN_FACTOR := 0.85
const ZOOM_MIN := 200.0
const ZOOM_MAX := 1200.0
const ZOOM_DURATION := 0.22
const ROTATE_STEP := PI / 4.0
const DEFAULT_PIVOT := Vector3(768.0, 0.0, 512.0)
# Length of the old offset (0, 1200, 816); the camera always sits on this orbit.
const ORBIT_RADIUS := 1451.16
# DST zoom: pitch is a plain linear map of the zoom distance, not eased itself.
# The curved feel comes from the ease-out cubic on the zoom size.
# Zoomed in (size min): 30 degrees, low and flat. Zoomed out: 60 degrees, top-down.
const MIN_PITCH_DEG := 30.0
const MAX_PITCH_DEG := 60.0
# DST keeps FOV fixed; zoom comes from distance and pitch, not from FOV.
const FOV_DEG := 35.0
var _yaw := 0.0
var _pivot := DEFAULT_PIVOT
var _zoom_start := 700.0
var _zoom_target := 700.0
var _zoom_elapsed := 0.0
var _zooming := false
# T-075: micro view (view inside a building). The macro view state is saved on
# entry and restored on exit, so the town view returns exactly as it was.
const MICRO_SIZE := 260.0
const DEFAULT_SIZE := 700.0
var _micro_active := false
var _saved_pivot := DEFAULT_PIVOT
var _saved_size := DEFAULT_SIZE
var _saved_zoom_start := DEFAULT_SIZE
var _saved_zoom_target := DEFAULT_SIZE
var _saved_zoom_elapsed := 0.0
var _saved_zooming := false
var _saved_yaw := 0.0
var _dragging := false
var _drag_start_pivot := Vector3.ZERO

func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	fov = FOV_DEG
	size = 700.0
	_zoom_start = size
	_zoom_target = size
	_pivot = DEFAULT_PIVOT
	_apply_rotation()

func _unhandled_input(event: InputEvent) -> void:
	# T-075: the micro view holds a fixed camera; it ignores zoom, yaw and pan keys.
	if _micro_active:
		_dragging = false
		return
	# T-069: right/middle mouse drag pans the view.
	if event is InputEventMouseButton:
		if event.pressed and (event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE):
			_dragging = true
			_drag_start_pivot = _pivot
			return
		if not event.pressed and (event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE):
			_dragging = false
			return
	if event is InputEventMouseMotion and _dragging:
		var viewport := get_viewport()
		var vp_size := Vector2(1280.0, 720.0)
		if viewport != null:
			var r := viewport.get_visible_rect().size
			if r.y > 0.0:
				vp_size = r
		var scale := size / maxf(vp_size.y, 1.0)
		var basis := Basis(Vector3.UP, _yaw)
		var pan := basis * Vector3(event.relative.x * scale, 0.0, event.relative.y * scale)
		_pivot += pan
		_apply_rotation()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(-1.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_EQUAL or event.keycode == KEY_PLUS:
			_zoom_by(1.0)
		elif event.keycode == KEY_MINUS:
			_zoom_by(-1.0)
		elif event.keycode == KEY_Q or event.keycode == KEY_E:
			_yaw += ROTATE_STEP if event.keycode == KEY_E else -ROTATE_STEP
			_apply_rotation()

# Standard ease-out cubic: fast at first, then slows down and levels off.
func _ease_out_cubic(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)

# A wheel notch sets a new zoom target. The view eases to it in _process.
# Each notch changes the view size by the same ratio (exponential).
# Zoom stays centered on the pivot (the screen center ground point), not on
# the mouse cursor, so the view never drifts while zooming.
func _zoom_by(direction: float) -> void:
	_zoom_target = clampf(_zoom_target * pow(ZOOM_IN_FACTOR, direction), ZOOM_MIN, ZOOM_MAX)
	_zoom_start = size
	_zoom_elapsed = 0.0
	_zooming = true

# Pitch from zoom distance: 30 degrees at min zoom, 60 degrees at max zoom,
# linear in between. It follows the eased zoom size, so it moves smoothly.
func _pitch_for_size(view_size: float) -> float:
	var t := clampf((view_size - ZOOM_MIN) / (ZOOM_MAX - ZOOM_MIN), 0.0, 1.0)
	return deg_to_rad(lerpf(MIN_PITCH_DEG, MAX_PITCH_DEG, t))

# Orbit the camera around the ground pivot point so the view turns in place.
func _apply_rotation() -> void:
	var pitch := _pitch_for_size(size)
	var offset := Vector3(0.0, sin(pitch), cos(pitch)) * ORBIT_RADIUS
	position = _pivot + Basis(Vector3.UP, _yaw) * offset
	look_at(_pivot, Vector3.UP)

func _process(delta: float) -> void:
	# T-075: no pan or zoom easing while the micro view is shown.
	if _micro_active:
		return
	var moved := false
	var dir := Vector3.ZERO
	if Input.is_action_pressed("move_left"):
		dir.x -= 1.0
	if Input.is_action_pressed("move_right"):
		dir.x += 1.0
	if Input.is_action_pressed("move_up"):
		dir.z -= 1.0
	if Input.is_action_pressed("move_down"):
		dir.z += 1.0
	if dir != Vector3.ZERO:
		var basis := Basis(Vector3.UP, _yaw)
		var pan := basis * dir.normalized() * PAN_SPEED * delta
		_pivot += pan
		moved = true
	if _zooming:
		_zoom_elapsed += delta
		var t := clampf(_zoom_elapsed / ZOOM_DURATION, 0.0, 1.0)
		var e := _ease_out_cubic(t)
		size = lerpf(_zoom_start, _zoom_target, e)
		moved = true
		if t >= 1.0:
			_zooming = false
	if moved:
		_apply_rotation()

func is_micro_active() -> bool:
	return _micro_active

# T-075: save the macro view, then aim the camera close at the building cell.
# The micro view keeps the macro yaw for its starting side.
func enter_micro(cell: Vector2i) -> void:
	if _micro_active:
		return
	_saved_pivot = _pivot
	_saved_size = size
	_saved_zoom_start = _zoom_start
	_saved_zoom_target = _zoom_target
	_saved_zoom_elapsed = _zoom_elapsed
	_saved_zooming = _zooming
	_saved_yaw = _yaw
	_micro_active = true
	_zooming = false
	size = MICRO_SIZE
	_zoom_start = MICRO_SIZE
	_zoom_target = MICRO_SIZE
	_zoom_elapsed = 0.0
	_pivot = Vector3((cell.x + 0.5) * 64.0, 0.0, (cell.y + 0.5) * 64.0)
	_apply_rotation()

# T-075: restore the macro view exactly as it was before entering.
func exit_micro() -> void:
	if not _micro_active:
		return
	_micro_active = false
	_pivot = _saved_pivot
	size = _saved_size
	_zoom_start = _saved_zoom_start
	_zoom_target = _saved_zoom_target
	_zoom_elapsed = _saved_zoom_elapsed
	_zooming = _saved_zooming
	_yaw = _saved_yaw
	_apply_rotation()

# T-075 AC-5: a load always opens the macro view at the default camera.
func reset_to_default() -> void:
	_micro_active = false
	_pivot = DEFAULT_PIVOT
	size = DEFAULT_SIZE
	_zoom_start = DEFAULT_SIZE
	_zoom_target = DEFAULT_SIZE
	_zoom_elapsed = 0.0
	_zooming = false
	_yaw = 0.0
	_apply_rotation()

# T-073: save the macro view state. While in the micro view, the saved macro
# state is used so a save never stores the close-up camera.
func get_save_state() -> Dictionary:
	if _micro_active:
		return {
			"pivot_x": _saved_pivot.x,
			"pivot_y": _saved_pivot.y,
			"pivot_z": _saved_pivot.z,
			"size": _saved_size,
			"yaw": _saved_yaw,
			"zoom_start": _saved_zoom_start,
			"zoom_target": _saved_zoom_target,
			"zoom_elapsed": _saved_zoom_elapsed,
			"zooming": _saved_zooming,
		}
	return {
		"pivot_x": _pivot.x,
		"pivot_y": _pivot.y,
		"pivot_z": _pivot.z,
		"size": size,
		"yaw": _yaw,
		"zoom_start": _zoom_start,
		"zoom_target": _zoom_target,
		"zoom_elapsed": _zoom_elapsed,
		"zooming": _zooming,
	}

# T-073: restore a saved macro view. Falls back to defaults for missing keys.
func apply_save_state(state: Dictionary) -> void:
	_micro_active = false
	_pivot = Vector3(
		float(state.get("pivot_x", DEFAULT_PIVOT.x)),
		float(state.get("pivot_y", DEFAULT_PIVOT.y)),
		float(state.get("pivot_z", DEFAULT_PIVOT.z)))
	size = float(state.get("size", DEFAULT_SIZE))
	_yaw = float(state.get("yaw", 0.0))
	_zoom_start = float(state.get("zoom_start", size))
	_zoom_target = float(state.get("zoom_target", size))
	_zoom_elapsed = float(state.get("zoom_elapsed", 0.0))
	_zooming = bool(state.get("zooming", false))
	_apply_rotation()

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
# Map bounds (24 x 16 cells of 64), so focus stays on the map.
const MAP_MIN := Vector2(0.0, 0.0)
const MAP_MAX := Vector2(1536.0, 1024.0)

var _yaw := 0.0
var _pivot := DEFAULT_PIVOT
var _zoom_start := 700.0
var _zoom_target := 700.0
var _zoom_elapsed := 0.0
var _focus_start := DEFAULT_PIVOT
var _focus_target := DEFAULT_PIVOT
var _zooming := false

func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	fov = FOV_DEG
	size = 700.0
	_zoom_start = size
	_zoom_target = size
	_pivot = DEFAULT_PIVOT
	_apply_rotation()

func _unhandled_input(event: InputEvent) -> void:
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
func _zoom_by(direction: float) -> void:
	_zoom_target = clampf(_zoom_target * pow(ZOOM_IN_FACTOR, direction), ZOOM_MIN, ZOOM_MAX)
	_zoom_start = size
	_zoom_elapsed = 0.0
	# Focus eases toward the ground point under the cursor, so the zoom
	# is centered on what the player looks at.
	_focus_start = _pivot
	_focus_target = _clamp_to_map(_cursor_ground_point())
	_zooming = true

# Ground point (y = 0 plane) under a screen position.
func _ground_point_at(screen_pos: Vector2) -> Vector3:
	var from := project_ray_origin(screen_pos)
	var dir := project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return _pivot
	var hit := from + dir * (-from.y / dir.y)
	return Vector3(hit.x, 0.0, hit.z)

func _cursor_ground_point() -> Vector3:
	var vp := get_viewport()
	if vp == null:
		return _pivot
	return _ground_point_at(vp.get_mouse_position())

func _clamp_to_map(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, MAP_MIN.x, MAP_MAX.x), 0.0, clampf(p.z, MAP_MIN.y, MAP_MAX.y))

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
		if _zooming:
			_focus_start += pan
			_focus_target += pan
		moved = true
	if _zooming:
		_zoom_elapsed += delta
		var t := clampf(_zoom_elapsed / ZOOM_DURATION, 0.0, 1.0)
		var e := _ease_out_cubic(t)
		size = lerpf(_zoom_start, _zoom_target, e)
		_pivot = _focus_start.lerp(_focus_target, e)
		moved = true
		if t >= 1.0:
			_zooming = false
	if moved:
		_apply_rotation()

extends Camera3D

const PAN_SPEED := 400.0
const ZOOM_IN_FACTOR := 0.85
const ZOOM_MIN := 200.0
const ZOOM_MAX := 1200.0
const ROTATE_STEP := PI / 4.0
const DEFAULT_PIVOT := Vector3(768.0, 0.0, 512.0)
const DEFAULT_OFFSET := Vector3(0.0, 1200.0, 816.0)

var _yaw := 0.0
var _pivot := DEFAULT_PIVOT

func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	size = 700.0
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

# Exponential zoom: each step changes the view by the same ratio, so zoom is
# fast far away and slow when close (curve-like, not linear).
func _zoom_by(direction: float) -> void:
	size = clampf(size * pow(ZOOM_IN_FACTOR, direction), ZOOM_MIN, ZOOM_MAX)

# Orbit the camera around the ground pivot point so the view turns in place.
func _apply_rotation() -> void:
	position = _pivot + Basis(Vector3.UP, _yaw) * DEFAULT_OFFSET
	look_at(_pivot, Vector3.UP)

func _process(delta: float) -> void:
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
		var world_dir := basis * dir.normalized()
		_pivot += world_dir * PAN_SPEED * delta
		position = _pivot + Basis(Vector3.UP, _yaw) * DEFAULT_OFFSET

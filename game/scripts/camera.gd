extends Camera3D

const PAN_SPEED := 400.0
const ZOOM_STEP := 0.1
const ZOOM_MIN := 200.0
const ZOOM_MAX := 1200.0
const ROTATE_STEP := PI / 4.0

var _yaw := 0.0

func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	size = 700.0
	rotation_degrees = Vector3(-60.0, 0.0, 0.0)
	look_at(Vector3(768.0, 0.0, 512.0), Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(-ZOOM_STEP)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_EQUAL or event.keycode == KEY_PLUS:
			_zoom_by(ZOOM_STEP)
		elif event.keycode == KEY_MINUS:
			_zoom_by(-ZOOM_STEP)
		elif event.keycode == KEY_Q or event.keycode == KEY_E:
			_yaw += ROTATE_STEP if event.keycode == KEY_E else -ROTATE_STEP
			_apply_rotation()

func _zoom_by(delta: float) -> void:
	size = clampf(size - delta * 100.0, ZOOM_MIN, ZOOM_MAX)

func _apply_rotation() -> void:
	rotation = Vector3(deg_to_rad(-60.0), _yaw, 0.0)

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
		position += world_dir * PAN_SPEED * delta
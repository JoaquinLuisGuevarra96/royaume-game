extends Camera2D

const PAN_SPEED := 400.0
const ZOOM_STEP := 0.1
const ZOOM_MIN := 0.5
const ZOOM_MAX := 2.0
const ROTATE_STEP := PI / 4.0  # 45 degrees; 8 directions.

func _ready() -> void:
	# T-058: Camera2D ignores rotation by default; apply the Q/E rotation to the view.
	ignore_rotation = false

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
			rotation += ROTATE_STEP if event.keycode == KEY_E else -ROTATE_STEP
			_queue_grid_redraw()

func _queue_grid_redraw() -> void:
	var main = get_parent()
	if main != null and main.has_node("GridMap"):
		main.get_node("GridMap").queue_redraw()

func _zoom_by(delta: float) -> void:
	var s := clampf(zoom.x + delta, ZOOM_MIN, ZOOM_MAX)
	zoom = Vector2(s, s)

func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_action_pressed("move_left"):
		dir.x -= 1.0
	if Input.is_action_pressed("move_right"):
		dir.x += 1.0
	if Input.is_action_pressed("move_up"):
		dir.y -= 1.0
	if Input.is_action_pressed("move_down"):
		dir.y += 1.0
	if dir != Vector2.ZERO:
		position += dir.normalized() * PAN_SPEED * delta / zoom.x
extends Node

var paused: bool = false
var speed: float = 1.0
var hour: float = 8.0
var day: int = 1

var _day_night: CanvasModulate

func _ready() -> void:
	_day_night = get_parent().get_node_or_null("DayNight")

func _process(delta: float) -> void:
	if paused:
		return
	# 1 real minute (60s) = 1 in-game hour at 1x speed.
	hour += delta * speed / 60.0
	if hour >= 24.0:
		hour -= 24.0
		day += 1
	_update_light()

func set_paused(v: bool) -> void:
	paused = v

func set_speed(s: float) -> void:
	speed = clampf(s, 1.0, 4.0)

func _update_light() -> void:
	if _day_night == null:
		_day_night = get_parent().get_node_or_null("DayNight")
		if _day_night == null:
			return
	var t := hour / 24.0
	var brightness: float = 0.35 + 0.65 * (1.0 - abs(2.0 * t - 1.0))
	_day_night.color = Color(brightness, brightness, brightness * 1.05, 1.0)

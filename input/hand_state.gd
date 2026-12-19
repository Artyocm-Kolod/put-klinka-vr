class_name HandState
extends RefCounted
## Состояние одного контроллера на текущий кадр (в мировых координатах).
## Источник данных — XRController3D, бот или симулятор на ПК: остальной код
## не знает, откуда пришли позы, поэтому логику можно тестировать без шлема.

const LEFT := 0
const RIGHT := 1
const GRIP_ON := 0.62
const GRIP_OFF := 0.38
const TRIGGER_ON := 0.6
const TRIGGER_OFF := 0.35

var side := RIGHT
var tracked := false
var xform := Transform3D()        # поза хвата (grip pose)
var aim := Transform3D()          # поза луча (aim pose)
var lin_vel := Vector3.ZERO
var ang_vel := Vector3.ZERO
var grip := 0.0
var trigger := 0.0
var stick := Vector2.ZERO
var ax := false                   # A / X
var by := false                   # B / Y
var menu := false
var stick_click := false

# Состояния с гистерезисом и фронты (true только в кадре изменения)
var grip_down := false
var trigger_down := false
var grip_pressed := false
var grip_released := false
var trigger_pressed := false
var trigger_released := false
var ax_pressed := false
var by_pressed := false
var menu_pressed := false
var stick_click_pressed := false

var _prev_ax := false
var _prev_by := false
var _prev_menu := false
var _prev_stick := false

# Вибрация: заполняется логикой, отправляется провайдером
var haptic_amp := 0.0
var haptic_dur := 0.0
var haptic_freq := 0.0


func _init(s := RIGHT) -> void:
	side = s


## Пересчитать гистерезис и фронты после записи сырых значений.
func update_edges() -> void:
	var g_prev := grip_down
	if grip_down:
		grip_down = grip > GRIP_OFF
	else:
		grip_down = grip > GRIP_ON
	grip_pressed = grip_down and not g_prev
	grip_released = g_prev and not grip_down

	var t_prev := trigger_down
	if trigger_down:
		trigger_down = trigger > TRIGGER_OFF
	else:
		trigger_down = trigger > TRIGGER_ON
	trigger_pressed = trigger_down and not t_prev
	trigger_released = t_prev and not trigger_down

	ax_pressed = ax and not _prev_ax
	by_pressed = by and not _prev_by
	menu_pressed = menu and not _prev_menu
	stick_click_pressed = stick_click and not _prev_stick
	_prev_ax = ax
	_prev_by = by
	_prev_menu = menu
	_prev_stick = stick_click


## Запросить вибрацию (берётся максимум из запросов за кадр).
func rumble(amplitude: float, duration: float, frequency := 0.0) -> void:
	if amplitude > haptic_amp:
		haptic_amp = amplitude
		haptic_dur = duration
		haptic_freq = frequency


func other_side() -> int:
	return LEFT if side == RIGHT else RIGHT


## Скорость точки, жёстко связанной с контроллером.
func velocity_of(point: Vector3) -> Vector3:
	return lin_vel + ang_vel.cross(point - xform.origin)

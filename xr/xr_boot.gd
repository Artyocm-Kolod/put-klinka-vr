class_name XRBoot
extends Node
## Запуск OpenXR: включает XR во вьюпорте, выставляет частоту экрана
## (90 Гц, 120 — опция), синхронизирует частоту физики с частотой кадров,
## включает фовеацию. Если шлема нет (запуск на ПК), возвращает false.

signal session_started
signal session_focus_changed(focused: bool)
signal refresh_rate_changed(hz: float)

var xr_interface: OpenXRInterface
var active := false
var focused := false


func start(viewport: Viewport) -> bool:
	var iface := XRServer.find_interface("OpenXR")
	if iface == null or not iface.is_initialized():
		return false
	xr_interface = iface as OpenXRInterface
	viewport.use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	xr_interface.session_begun.connect(_on_session_begun)
	xr_interface.session_visible.connect(func() -> void:
		focused = false
		session_focus_changed.emit(false))
	xr_interface.session_focussed.connect(func() -> void:
		focused = true
		session_focus_changed.emit(true))
	xr_interface.session_stopping.connect(func() -> void: active = false)
	if xr_interface.has_method("set_foveation_level"):
		xr_interface.set("foveation_level", 3)
		xr_interface.set("foveation_dynamic", true)
	active = true
	return true


func _on_session_begun() -> void:
	apply_refresh_rate(float(Store.get_setting("refresh_rate", 90)))
	session_started.emit()


## Выбирает ближайшую доступную частоту к желаемой и подстраивает физику.
func apply_refresh_rate(wanted: float) -> void:
	if xr_interface == null:
		Engine.physics_ticks_per_second = 90
		return
	var rates := xr_interface.get_available_display_refresh_rates()
	var best := 0.0
	for r in rates:
		var rf := float(r)
		if best == 0.0 or absf(rf - wanted) < absf(best - wanted):
			best = rf
	if best > 0.0:
		xr_interface.display_refresh_rate = best
	else:
		best = 90.0
	Engine.physics_ticks_per_second = int(round(best))
	Engine.max_physics_steps_per_frame = 3
	refresh_rate_changed.emit(best)


func current_refresh_rate() -> float:
	if xr_interface:
		return xr_interface.display_refresh_rate
	return float(Engine.physics_ticks_per_second)

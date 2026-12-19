class_name GameMode
extends Node
## Базовый режим. Режимы получают доступ к общим службам через app:
## app.rig, app.grab, app.hall, app.mirror, app.metrics, app.notice,
## app.spawn_weapon(), app.panel_for_mode и т. д.

var app: Node
var id := ""
var title := ""


func enter(a: Node) -> void:
	app = a


func exit() -> void:
	pass


## Вызывается каждый кадр из App.
func tick(_delta: float) -> void:
	pass


## Мода хочет, чтобы главное меню не открывалось поверх неё (калибровка).
func blocks_menu() -> bool:
	return false

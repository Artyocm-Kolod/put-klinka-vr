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


## Поменялись настройки: ведущая рука, меч, рост.
func refresh() -> void:
	pass


## Зал пересобран: режим заново ставит игрока и свои предметы.
func world_changed() -> void:
	refresh()


## Можно ли притянуть это оружие издалека.
func allows_remote(_w: Weapon) -> bool:
	return true


## Мода хочет, чтобы главное меню не открывалось поверх неё (калибровка).
func blocks_menu() -> bool:
	return false

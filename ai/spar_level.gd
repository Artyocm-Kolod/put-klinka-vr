class_name SparLevel
extends RefCounted
## Уровни противника. Время — в секундах, доли — вероятности.
##   speed    — темп ударов и шагов, prep — сколько длится видимый замах;
##   reaction — через сколько замечает ваш удар, defence — как часто успевает
##   закрыться, counter — отвечает после защиты, feint — обманывает,
##   combo    — продолжает связку, recover — стоит открытым после удара,
##   pause    — отдых между атаками.

const LEVELS := [
	{"title": "Новичок", "speed": 0.35, "prep": 1.0, "reaction": 0.7, "defence": 0.10, "counter": 0.1, "feint": 0.0, "combo": 0.0, "recover": 1.7, "pause": 2.6, "attacks": 2},
	{"title": "Ученик", "speed": 0.5, "prep": 0.75, "reaction": 0.5, "defence": 0.30, "counter": 0.25, "feint": 0.0, "combo": 0.15, "recover": 1.3, "pause": 2.0, "attacks": 4},
	{"title": "Боец", "speed": 0.65, "prep": 0.55, "reaction": 0.36, "defence": 0.50, "counter": 0.4, "feint": 0.15, "combo": 0.3, "recover": 0.95, "pause": 1.5, "attacks": 6},
	{"title": "Опытный", "speed": 0.8, "prep": 0.38, "reaction": 0.26, "defence": 0.65, "counter": 0.6, "feint": 0.25, "combo": 0.45, "recover": 0.7, "pause": 1.1, "attacks": 6},
	{"title": "Мастер", "speed": 1.0, "prep": 0.25, "reaction": 0.18, "defence": 0.80, "counter": 0.75, "feint": 0.35, "combo": 0.6, "recover": 0.5, "pause": 0.8, "attacks": 6},
]


static func of(n: int) -> Dictionary:
	return (LEVELS[clampi(n, 1, LEVELS.size()) - 1] as Dictionary).duplicate()

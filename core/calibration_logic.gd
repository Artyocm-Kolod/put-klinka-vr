class_name CalibrationLogic
extends RefCounted
## Расчёт антропометрии по замерам при калибровке. Без сцены — тестируется.
##
## Шаг 1: пользователь стоит прямо — высота шлема даёт рост.
## Шаг 2: Т-поза — расстояние между контроллерами даёт длину рук.
## Шаг 3: выбор ведущей руки.

const EYE_RATIO := 0.936
const MIN_HEIGHT := 1.2
const MAX_HEIGHT := 2.2


## Рост по высоте глаз над полом. Сглаживается медианой выборок.
static func height_from_eye_samples(samples: PackedFloat32Array) -> float:
	if samples.is_empty():
		return 1.75
	var arr := Array(samples)
	arr.sort()
	var median: float = arr[arr.size() / 2]
	return clampf(median / EYE_RATIO, MIN_HEIGHT, MAX_HEIGHT)


## Длина руки (плечевой сустав → центр хвата) по Т-позе.
## span — расстояние между центрами хвата контроллеров.
static func arm_length_from_span(span: float, height: float) -> float:
	var shoulders := height * 0.2
	var arm := (span - shoulders) * 0.5
	# защита от плохой позы: допустимый диапазон 0.3..0.45 роста
	return clampf(arm, height * 0.30, height * 0.45)


## Оценка ширины плеч по росту (плечевые суставы).
static func shoulder_width_for(height: float) -> float:
	return height * 0.2


## Проверка качества Т-позы: руки на уровне плеч и разведены почти горизонтально.
## Возвращает пустую строку, если поза хорошая, иначе подсказку.
static func check_tpose(left: Vector3, right: Vector3, head: Vector3, height: float) -> String:
	var shoulder_y := head.y - height * (EYE_RATIO - 0.818)
	var mid_y := (left.y + right.y) * 0.5
	if absf(left.y - right.y) > 0.15:
		return "Держите руки на одной высоте"
	if absf(mid_y - shoulder_y) > 0.2:
		return "Поднимите руки на уровень плеч" if mid_y < shoulder_y else "Опустите руки до уровня плеч"
	var span := Vector2(left.x - right.x, left.z - right.z).length()
	if span < height * 0.6:
		return "Разведите руки шире в стороны"
	return ""


static func build_metrics(eye_samples: PackedFloat32Array, span: float, left_handed: bool) -> BodyMetrics:
	var m := BodyMetrics.new()
	m.height = height_from_eye_samples(eye_samples)
	m.arm_length = arm_length_from_span(span, m.height) if span > 0.5 else 0.0
	m.shoulder_width = shoulder_width_for(m.height)
	m.left_handed = left_handed
	return m

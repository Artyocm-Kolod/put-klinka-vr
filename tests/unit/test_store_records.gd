extends GutTest
## Статистика уроков и субури: счёт попыток, стороны, «освоено», сохранение.

var _old := {}


func before_each() -> void:
	_old = Store.data
	Store.data = SaveSchema.default_data()


func after_each() -> void:
	Store.data = _old


func test_attempts_best_and_average() -> void:
	for s in [60.0, 90.0, 75.0]:
		Store.record_attempt("men", s)
	var st := Store.technique_stats("men")
	assert_eq(int(st["attempts"]), 3)
	assert_almost_eq(float(st["best"]), 90.0, 0.01)
	assert_almost_eq(float(st["avg"]), 75.0, 0.01)
	assert_almost_eq(float(st["last"]), 75.0, 0.01)
	assert_eq(Store.data["history"].size(), 3)


func test_mastered_needs_five_good_in_a_row() -> void:
	for s in [85.0, 85.0, 85.0, 85.0, 70.0, 85.0, 85.0, 85.0, 85.0]:
		Store.record_attempt("do", s)
	assert_false(Store.technique_stats("do")["mastered"])
	Store.record_attempt("do", 85.0)
	assert_true(Store.technique_stats("do")["mastered"])
	Store.record_attempt("do", 10.0)
	assert_true(Store.technique_stats("do")["mastered"], "освоенное не отбирается")


func test_sides_are_weighted_by_reps() -> void:
	Store.record_attempt("kesa_giri_right", 80.0, "right")
	assert_eq(int(Store.technique_stats("kesa_giri_right")["side"]["right"][0]), 1)
	Store.record_suburi("sayu_men", {"score": 80.0, "reps": 30, "clean": 25, "time": 61.23, "weak_side": "left",
		"sides": {"right": {"reps": 20, "score": 90.0}, "left": {"reps": 10, "score": 60.0}}})
	Store.record_suburi("sayu_men", {"score": 80.0, "reps": 10, "clean": 9, "time": 20.0, "weak_side": "",
		"sides": {"left": {"reps": 10, "score": 80.0}}})
	var side: Dictionary = Store.technique_stats("sayu_men")["side"]
	assert_eq(int(side["right"][0]), 20)
	assert_eq(int(side["left"][0]), 20)
	assert_almost_eq(float(side["left"][1]), 70.0, 0.01)
	assert_eq(Store.data["history"].back()["kind"], "suburi")


## Оценка целиком переживает запись в файл и чтение.
func test_result_survives_json() -> void:
	var res := TestStudent.of("men").result()
	Store.record_attempt("men", res["score"], "center", res["measures"])
	var back: Variant = JSON.parse_string(JSON.stringify(Store.data))
	assert_true(back is Dictionary)
	assert_almost_eq(float(back["history"][0]["score"]), float(res["score"]), 0.1)
	assert_true(back["history"][0]["m"] is Dictionary)

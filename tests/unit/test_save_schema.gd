extends GutTest
## Схема сохранения: версия, миграции, починка типов.


func test_default_has_current_version() -> void:
	var d := SaveSchema.default_data()
	assert_eq(int(d["schema_version"]), SaveSchema.CURRENT_VERSION)
	assert_true(d["settings"] is Dictionary)
	assert_true(d["profile"] is Dictionary)


func test_migrate_v0_root_keys_to_sections() -> void:
	var old := {"katana_grip_mode": "one", "height": 1.9, "left_handed": true, "stats": {"x": {"reps": 3}}}
	var d := SaveSchema.migrate(old)
	assert_eq(int(d["schema_version"]), SaveSchema.CURRENT_VERSION)
	assert_eq(d["settings"]["katana_grip_mode"], "one")
	assert_almost_eq(float(d["profile"]["height"]), 1.9, 1e-6)
	assert_true(bool(d["profile"]["left_handed"]))
	assert_eq(int(d["stats"]["x"]["reps"]), 3)


func test_fill_defaults_repairs_types_and_missing() -> void:
	var raw := SaveSchema.default_data()
	raw["settings"].erase("haptics")
	raw["settings"]["refresh_rate"] = 120.0          # JSON вернул float
	raw["profile"]["height"] = "сломано"
	raw["history"] = "не массив"
	var d := SaveSchema.migrate(raw)
	assert_true(d["settings"].has("haptics"))
	assert_eq(typeof(d["settings"]["refresh_rate"]), TYPE_INT)
	assert_eq(int(d["settings"]["refresh_rate"]), 120)
	assert_eq(typeof(d["profile"]["height"]), TYPE_FLOAT)
	assert_true(d["history"] is Array)


func test_json_roundtrip() -> void:
	var d := SaveSchema.default_data()
	d["profile"]["height"] = 1.68
	var back: Dictionary = JSON.parse_string(JSON.stringify(d))
	var m := SaveSchema.migrate(back)
	assert_almost_eq(float(m["profile"]["height"]), 1.68, 1e-6)
	assert_eq(int(m["schema_version"]), SaveSchema.CURRENT_VERSION)

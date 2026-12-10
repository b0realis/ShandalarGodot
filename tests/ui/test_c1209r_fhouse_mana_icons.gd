extends GutTest
## THE COST ROW'S PATTERN IS COMPILED ONCE (campaign 2026-12-09, fhouse H1;
## duel-098; docs/code-review-2026-09.md, the `mana_icons.gd` row).
## [method ManaIcons.cost_row] runs for every permanent with an ability on
## each badge rebuild and for every card the Showcase shows, and it
## compiled its `{...}` RegEx on every call. It now reads one built as the
## script loads — never on a first ask, the way `text_guard.gd` builds its
## own: a static filled lazily can be raced by a worker thread (the
## 2026-12-06 lesson, tests/unit/test_c13_G3_thread_caches.gd).
##
## The skin is a scratch folder with a fixture sheet, so this file runs
## with or without the imported 1997 skin.

const SCRIPT_PATH := "res://game/duel/mana_icons.gd"
const SCRATCH := "user://test_c1209r_fhouse_mana_icons"
const SKIN := SCRATCH + "/skin"
const KEYS: Array[String] = [GamePaths.KEY_SKIN_FOLDER, GamePaths.KEY_USE_SKIN_FOLDER]

var _saved: Dictionary = {}
var _was_worn := false


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(SKIN)
	_saved = {}
	for key in KEYS:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	Settings.set_value(GamePaths.KEY_SKIN_FOLDER, SKIN)
	_was_worn = GameSkin.zip_worn
	GameSkin.zip_worn = false
	# A sheet of nineteen 18-pixel cells, each its own grey.
	var sheet := Image.create_empty(19 * 18, 18, false, Image.FORMAT_RGBA8)
	for cell in 19:
		sheet.fill_rect(Rect2i(cell * 18, 0, 18, 18), Color(cell / 19.0, 0.5, 0.5))
	sheet.save_png(ProjectSettings.globalize_path(SKIN.path_join("mana_symbols.png")))
	GameSkin.clear_caches()
	assert_not_null(GameSkin.texture("mana_symbols"), "control: the fixture sheet is worn")


func after_each() -> void:
	for key in KEYS:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	GameSkin.zip_worn = _was_worn
	for file in DirAccess.get_files_at(SKIN):
		DirAccess.remove_absolute(SKIN.path_join(file))
	DirAccess.remove_absolute(SKIN)
	DirAccess.remove_absolute(SCRATCH)
	GameSkin.clear_caches()


func _pattern() -> Variant:
	return (load(SCRIPT_PATH) as GDScript).get("_cost_symbol")


func test_the_cost_pattern_is_built_as_the_script_loads() -> void:
	var pattern: Variant = _pattern()
	assert_true(pattern is RegEx, "a compiled pattern is kept on the script")
	if not (pattern is RegEx):
		return
	assert_true((pattern as RegEx).is_valid(), "and it compiled")
	var found: PackedStringArray = []
	for m in (pattern as RegEx).search_all("{2}{W}{W}"):
		found.append(m.get_string(1))
	assert_eq(found, PackedStringArray(["2", "W", "W"]), "it reads the braces")


func test_cost_row_compiles_nothing_per_call() -> void:
	var source := FileAccess.get_file_as_string(SCRIPT_PATH)
	var start := source.find("static func cost_row(")
	assert_gt(start, -1, "control: cost_row is in the file")
	var end := source.find("\nstatic func ", start + 1)
	var body := source.substr(start, end - start if end > start else -1)
	assert_false(body.contains("RegEx"), "cost_row makes no RegEx of its own")
	assert_true(source.contains("static var _cost_symbol: RegEx = _compiled("),
		"the pattern is built by the static's initializer, as the script loads")


func test_the_rows_are_the_rows_they_were() -> void:
	var pattern: Variant = _pattern()
	var row := ManaIcons.cost_row("{2}{W}{W}", 14)
	assert_not_null(row, "a row for a known cost")
	if row == null:
		return
	assert_eq(row.get_child_count(), 3)
	var want := ["2", "W", "W"]
	for i in 3:
		var icon := row.get_child(i) as TextureRect
		assert_same(icon.texture, ManaIcons.symbol(want[i]), "icon %d is the %s symbol" % [i, want[i]])
		assert_eq(icon.custom_minimum_size, Vector2(14, 14))
	row.free()
	var x := ManaIcons.cost_row("{X}{R}", 13)
	assert_eq(x.get_child_count(), 2)
	x.free()
	assert_null(ManaIcons.cost_row("", 14), "no cost, no row")
	assert_null(ManaIcons.cost_row("{Q}", 14), "an unknown symbol: the caller's text")
	assert_same(_pattern(), pattern, "the same pattern after the calls")

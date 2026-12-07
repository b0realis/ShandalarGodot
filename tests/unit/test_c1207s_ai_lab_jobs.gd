extends GutTest
## THE DECK LAB SAYS WHEN --jobs IS SLOWER (smoothness campaign 2026-12-07,
## smoothai 4). Eight threads in one process played a 240-game matrix in
## 196 s where four took 64 s, and nothing said so where the number is
## chosen. An explicit --jobs over 4 now prints a note on stderr
## ([method jobs_note]); the line is played as asked (no clamp — the games
## are the same at any count), and 0, the default, and 1–4 say nothing.

const Lab := preload("res://DeckLab/simulate.gd")
const OUT := "user://c1207s_ai_jobs_plan"

var _before: Array[String] = []
var _had_value := false


func before_each() -> void:
	_had_value = Settings.has_value("enabled_card_packs")
	_before = Settings.enabled_card_packs()


func after_each() -> void:
	if _had_value:
		Settings.set_value("enabled_card_packs", _before, false)
	elif Settings.has_value("enabled_card_packs"):
		Settings.set_value("enabled_card_packs", [] as Array[String], false)


func test_the_note_says_more_than_four_is_slower() -> void:
	for quiet in [0, 1, 2, 4]:
		assert_eq(Lab.jobs_note(quiet), "", "--jobs %d says nothing" % quiet)
	var note := Lab.jobs_note(8)
	assert_string_contains(note, "--jobs 8")
	assert_string_contains(note, "slower, not faster")
	assert_string_contains(note, "the results are the same at any count")
	assert_string_contains(note, "--procs N")
	assert_string_contains(Lab.jobs_note(5), "--jobs 5")


func test_the_line_is_played_as_asked() -> void:
	var lab = autofree(Lab.new())
	assert_eq(lab._parse_args(PackedStringArray(["--deck-a", "big_green.deck", "--deck-b",
		"white_knights.deck", "--jobs", "8"])).jobs, 8, "parsed as typed")
	var code: int = lab._main(PackedStringArray(["--deck-a", "big_green.deck", "--deck-b",
		"white_knights.deck", "--games", "2", "--procs", "1", "--jobs", "8", "--quiet", "--no-elo",
		"--no-svg", "--dry-run", "--out", OUT]))
	assert_eq(code, 0)
	assert_eq(int(lab.last_plan.jobs), 8, "no clamp: eight threads, as asked")
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)), "a dry run makes no folder")

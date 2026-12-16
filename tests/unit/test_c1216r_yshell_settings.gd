extends GutTest
## TWO HAND-EDITED SETTINGS (robustness campaign 2026-12-16).
##
## rshell-5: `ai_pace` was read as any finite number. Options' slider runs
## from 0.1 to 1.5 seconds and shows a stored 100 at its right end, but the
## duels waited 100 × their dwell before each computer act (minutes a
## step; 1e300 never). Now [method Settings.ai_pace] is held to the
## slider's range.
##
## rshell's note: a whole-number key holding a digit string too long for a
## 64-bit number ("999999999999999999999") read as its default, but
## printed an engine ERROR on the way ([method Settings.coerce]); the run
## fails on any such error, so that test failed before the fix on it alone.

const PATH := "user://settings.cfg"

var _had := false
var _old := PackedByteArray()


func before_all() -> void:
	Settings.flush()
	_had = FileAccess.file_exists(PATH)
	if _had:
		_old = FileAccess.get_file_as_bytes(PATH)


func after_all() -> void:
	if _had:
		Settings.write_atomically(PATH, _old)
	elif FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Settings.reload_file()


func _boot_with(body: String) -> void:
	Settings.write_atomically(PATH, ("[options]\n" + body + "\n").to_utf8_buffer())
	Settings.reload_file()


func test_the_ai_pace_is_held_to_the_options_slider() -> void:
	for case: Array in [["100", 1.5], ["1e300", 1.5], ["2.5", 1.5], ["-5", 0.1], ["0", 0.1],
			["0.35", 0.35], ["1.5", 1.5], ["0.1", 0.1], ["0.8", 0.8], ["\"fast\"", 0.35]]:
		_boot_with("ai_pace=%s" % case[0])
		assert_almost_eq(Settings.ai_pace(), float(case[1]), 0.0001, "ai_pace=%s" % case[0])
	Settings.clear_value("ai_pace")
	assert_almost_eq(Settings.ai_pace(), 0.35, 0.0001, "no key: the default")


func test_the_pace_a_duel_is_dealt_reads_the_held_value() -> void:
	_boot_with("ai_pace=100")
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	assert_almost_eq(config.pace, 1.5, 0.0001, "the duel waits the slider's longest, not minutes")


func test_an_over_long_whole_number_reads_as_the_default_without_an_error() -> void:
	for text: String in ["999999999999999999999", "-99999999999999999999", "+123456789012345678901"]:
		assert_eq(Settings.coerce(text, 7), 7, text)
	assert_eq(Settings.coerce("123456789012345678", 7), 123456789012345678, "eighteen digits still read")
	assert_eq(Settings.coerce("-123456789012345678", 7), -123456789012345678, "and with a sign")
	assert_eq(Settings.coerce(" 250 ", 7), 250, "a plain number as before")
	# As the hunt met it: Duel Screen Options' hover pause, stored so.
	_boot_with("duel_hover_pause_ms=\"999999999999999999999\"")
	assert_eq(Settings.get_value("duel_hover_pause_ms", 250), 250, "the default")

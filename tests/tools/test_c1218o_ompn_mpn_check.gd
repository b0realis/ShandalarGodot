extends GutTest
## THE COMMAND LINE: tools/mpn_check.sh (campaign 2026-12-18, builder-065
## and builder-067). [method run] of tools/mpn_check.gd is the whole tool
## (the shell starts it with Godot's `--script`; its own Python test holds
## that line): every problem a line, `FILE:LINE: reason`, a line for each
## file, exit 0 for valid, 1 for not, 2 for a wrong command line; and
## `--repair`, which writes a repaired copy to a new file and never
## changes the one it reads.

const Tool := preload("res://tools/mpn_check.gd")
const Rules := preload("res://tests/unit/test_c1218o_ompn_validator.gd")
const FOLDER := "user://c1218o_ompn_check"


func before_each() -> void:
	_clear()
	DirAccess.make_dir_recursive_absolute(FOLDER)


func after_each() -> void:
	_clear()


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for name in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(name))
	DirAccess.remove_absolute(FOLDER)


func _file(name: String, text: String) -> String:
	var path := FOLDER.path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _run(argv: Array) -> Dictionary:
	return Tool.run(PackedStringArray(argv))


func test_a_check_says_each_problem_on_its_line_and_each_file() -> void:
	var good := _file("good.mpn", Rules.good())
	var twice := _file("twice.mpn", Rules.good().replace("{\"turn\":1,", "{\"turn\":1,\"turn\":1,"))
	var spaced := _file("spaced.mpn", Rules.good().replace("3 cast", "  3 cast"))
	var done := _run([good])
	assert_eq(int(done.code), 0)
	assert_eq(Array(done.out), ["%s: valid MPN/0.2 record, 7 events, finished" % good])
	assert_eq(Array(done.err), [])
	done = _run([good, twice, spaced])
	assert_eq(int(done.code), 1, "one file that is not valid")
	assert_eq(Array(done.out), [
		"%s: valid MPN/0.2 record, 7 events, finished" % good,
		"%s:10: The data of this state event has the key \"turn\" twice in one object." % twice,
		"%s: not valid: 1 problem, 0 warnings" % twice,
		"%s:12: warning: Spaces before or after the line's text: readers may accept them, writers should not write them." % spaced,
		"%s: valid MPN/0.2 record, 7 events, finished, 1 warning" % spaced])


func test_the_shipped_examples_are_valid_and_the_broken_ones_are_not() -> void:
	var good: Array = []
	for name in DirAccess.get_files_at("res://docs/mpn-examples/"):
		if name.ends_with(".mpn"):
			good.append("res://docs/mpn-examples/" + name)
	var done := _run(good)
	assert_eq(int(done.code), 0, "\n".join(done.out))
	for name in DirAccess.get_files_at("res://docs/mpn-examples/invalid/"):
		var one := _run(["res://docs/mpn-examples/invalid/" + name])
		assert_eq(int(one.code), 1, name)
		assert_true(String(one.out[-1]).ends_with(": not valid: 1 problem, 0 warnings") or String(one.out[-1]).contains(": not valid:"), name)


func test_a_wrong_command_line_is_exit_2_and_says_why() -> void:
	var good := _file("good.mpn", Rules.good())
	for case: Array in [
			[[], "expected FILE.mpn"],
			[[FOLDER.path_join("none.mpn")], "no such file"],
			[["--fast", good], "unknown switch --fast"],
			[["--out", "x.mpn", good], "--out goes with --repair"],
			[["--repair", good, good], "--repair takes one FILE"],
			[["--repair", good, "--out"], "--out needs a file name"]]:
		var done := _run(case[0])
		assert_eq(int(done.code), 2, str(case[0]))
		assert_eq(Array(done.out), [], "nothing on stdout")
		assert_string_contains(String(done.err[0]), case[1])
		assert_string_contains(String(done.err[0]), "(try --help)")
	var help := _run(["--help"])
	assert_eq(int(help.code), 0)
	assert_string_contains(String(help.out[0]), "--repair FILE.mpn [--out REPAIRED.mpn]")


func test_repair_writes_a_new_file_and_never_changes_the_one_it_reads() -> void:
	var text: String = Rules.good()
	var cut := _file("cut.mpn", text.substr(0, text.length() - 12))
	var before := FileAccess.get_file_as_bytes(cut)
	var done := _run(["--repair", cut])
	assert_eq(int(done.code), 0, "\n".join(done.err))
	var repaired := FOLDER.path_join("cut-repaired.mpn")
	assert_eq(Array(done.out), [
		"%s: Line 16: %s" % [cut, MpnValidator.CUT_OFF],
		"%s: kept 15 whole lines (6 events); left out 1 line (45 bytes) from line 16" % cut,
		"wrote %s: valid MPN record, 8 events, ended with a comment and close {\"reason\":\"recording-cut-off\"}; %s is unchanged" % [repaired, cut]])
	assert_eq(FileAccess.get_file_as_bytes(cut), before, "the cut file is not changed")
	var result := MpnValidator.validate_file(repaired)
	assert_true(result.ok, MpnValidator.describe(result))
	# The copy is never written over; --out names another.
	var again := _run(["--repair", cut])
	assert_eq(int(again.code), 1)
	assert_string_contains(String(again.err[0]), "cut-repaired.mpn exists and is not written over")
	var named := FOLDER.path_join("mine.mpn")
	assert_eq(int(_run(["--repair", cut, "--out", named]).code), 0)
	assert_eq(FileAccess.get_file_as_bytes(named), FileAccess.get_file_as_bytes(repaired))


func test_repair_of_a_whole_file_or_of_too_little_writes_nothing() -> void:
	var good := _file("good.mpn", Rules.good())
	var whole := _run(["--repair", good])
	assert_eq(int(whole.code), 0)
	assert_eq(Array(whole.out), ["%s: valid; nothing to repair, no file written" % good])
	assert_false(FileAccess.file_exists(FOLDER.path_join("good-repaired.mpn")))
	var headers := _file("headers.mpn", Rules.good().substr(0, 60))
	var little := _run(["--repair", headers])
	assert_eq(int(little.code), 1)
	assert_string_contains(String(little.out[0]), "cannot be repaired: Nothing before the cut can be kept")
	assert_false(FileAccess.file_exists(FOLDER.path_join("headers-repaired.mpn")))

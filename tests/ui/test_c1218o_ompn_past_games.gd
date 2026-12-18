extends GameTest
## PAST GAMES MEETS A CUT RECORDING; OPEN MPN… CHECKS STRICTLY (campaign
## 2026-12-18, builder-065 and builder-067).
##  - A recording cut off in the middle of its last line (a crash while it
##    was written) is said as such when chosen, and Repair is offered —
##    asked first, Cancel holding the focus, as Delete asks. Repaired, it
##    opens in its place, its end marked; the cut file is kept beside it.
##    A recording damaged elsewhere is not offered it, nor is a file opened
##    from elsewhere: not this screen's to change.
##  - Open MPN… (a file from anywhere, the browser's import, a match file)
##    refuses a record the specification does not allow, line and reason,
##    before anything shows — even one the game's own reader would take.

const FOLDER := "user://c1218o_ompn_past"
const Rules := preload("res://tests/unit/test_c1218o_ompn_validator.gd")


func before_each() -> void:
	super.before_each()
	_clear()
	DirAccess.make_dir_recursive_absolute(FOLDER)


func after_each() -> void:
	_clear()


func _clear() -> void:
	for folder in [FOLDER.path_join("records"), FOLDER]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(name))
		DirAccess.remove_absolute(folder)


## A recording named as the archive names its own, [param minute] past
## ten, holding [param text]. Its path.
func _recording(minute: int, text: String) -> String:
	var path := FOLDER.path_join("20261218T10%02d00Z-%s.mpn" % [minute, MpnArchive.new_id()])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


## The small game of the validator's tests, its last line cut short.
func _cut_text() -> String:
	var text: String = Rules.good()
	return text.substr(0, text.length() - 12)


func _screen() -> PastGamesScreen:
	var screen := PastGamesScreen.new()
	screen.archive_directory = FOLDER
	add_child_autofree(screen)
	return screen


func _button(popup: Control, name: String) -> Button:
	return popup.find_child(name, true, false) as Button


func _said(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func test_a_cut_recording_is_said_and_repair_is_asked_first() -> void:
	_recording(1, Rules.good())
	var cut := _recording(2, _cut_text())
	var before := FileAccess.get_file_as_bytes(cut)
	var screen := _screen()
	assert_false(screen.open_newest(), "the newest is the cut one and does not open")
	var popup := UiChrome.open_popup(screen)
	assert_not_null(popup, "Repair is asked")
	if popup == null:
		return
	assert_string_contains(_said(popup), "Repair this recording?")
	assert_string_contains(_said(popup), "ends in the middle of a line")
	assert_string_contains(screen._notice.text, "This recording was cut off in the middle of its last line")
	await get_tree().process_frame
	assert_true(_button(popup, "Cancel").has_focus(), "Cancel holds the focus")
	_button(popup, "Cancel").pressed.emit()
	await get_tree().process_frame
	assert_eq(FileAccess.get_file_as_bytes(cut), before, "Cancel changes nothing")
	assert_false(FileAccess.file_exists(MpnArchive.cut_copy(cut)))
	# Chosen again, asked again; Repair repairs it and opens it.
	screen._choose_game(screen._row_of(cut))
	popup = UiChrome.open_popup(screen)
	assert_not_null(popup)
	if popup == null:
		return
	_button(popup, "Repair").pressed.emit()
	await get_tree().process_frame
	assert_eq(FileAccess.get_file_as_bytes(MpnArchive.cut_copy(cut)), before, "the cut file kept beside it")
	assert_eq(screen.current_path, cut, "the repaired recording is open, in its place")
	assert_false(screen.document.is_empty())
	assert_string_contains(screen._notice.text, "The recording was repaired")
	var records: Array = screen.document.records
	assert_eq(records[-1].kind, "close")
	assert_eq(records[-2].data.text, MpnValidator.CUT_WORDS, "its end is marked")
	assert_false(screen.document.finished, "and no result is made up")
	assert_eq(MpnArchive.files(FOLDER).size(), 2, "still two recordings")
	assert_eq(screen._games.get_selected_items(), PackedInt32Array([screen._row_of(cut)]), "its row lit")


func test_a_recording_damaged_inside_or_from_elsewhere_is_not_offered_repair() -> void:
	var damaged := _recording(1, (Rules.good() as String).replace("4 damage {\"amount\":3,", "4 damage {\"amount\":3,,"))
	var screen := _screen()
	assert_false(screen.open_record(damaged))
	assert_null(UiChrome.open_popup(screen), "no Repair for a line damaged inside")
	assert_eq(screen._notice.text, String(MpnArchive.read(damaged).error), "the reader's own words")
	var outside := "user://c1218o_ompn_past_outside.mpn"
	var file := FileAccess.open(outside, FileAccess.WRITE)
	file.store_string(_cut_text())
	file.close()
	assert_false(screen.open_record(outside))
	assert_null(UiChrome.open_popup(screen), "a file from elsewhere is not this screen's to repair")
	DirAccess.remove_absolute(outside)


func test_open_mpn_refuses_strictly_before_anything_shows() -> void:
	var good := _recording(1, Rules.good())
	assert_eq(MpnFiles.refusal(good), "")
	var twice := _recording(2, (Rules.good() as String).replace("{\"turn\":1,", "{\"turn\":1,\"turn\":1,"))
	assert_eq(String(MpnArchive.read(twice).error), "", "the game's reader would take it")
	var said := MpnFiles.refusal(twice)
	assert_string_contains(said, "This file does not follow the MPN specification.")
	assert_string_contains(said, "Line 10: The data of this state event has the key \"turn\" twice in one object.")
	# The browser's import: refused, nothing kept.
	var host := Control.new()
	add_child_autofree(host)
	var opened: Array = []
	var records := FOLDER.path_join("records")
	assert_eq(MpnFiles.import_bytes(host, FileAccess.get_file_as_bytes(twice), func(path: String) -> void: opened.append(path), records), "")
	assert_eq(opened, [])
	assert_eq(MpnArchive.files(records), [] as Array[String], "nothing stored")
	var popup := UiChrome.open_popup(host)
	assert_not_null(popup)
	if popup != null:
		assert_string_contains(_said(popup), "Cannot view MPN")
		assert_string_contains(_said(popup), "twice in one object")
	# A match file: each game checked as a file of its own, named.
	var first := _recording(3, Rules.good())
	var second := _recording(4, (Rules.good() as String).replace("[Game 1]", "[Game 2]").replace("{\"turn\":1,", "{\"turn\":1,\"turn\":1,"))
	var bundle := FOLDER.path_join("match.zip")
	var file := FileAccess.open(bundle, FileAccess.WRITE)
	file.store_buffer(MpnMatch.bundle_bytes([first, second] as Array[String]))
	file.close()
	assert_eq(String(MpnMatch.read_bundle(bundle).error), "", "the game's reader would take it")
	assert_string_contains(MpnFiles.refusal(bundle), "game-2.mpn: This file does not follow the MPN specification.")

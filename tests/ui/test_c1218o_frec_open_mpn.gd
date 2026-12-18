extends GutTest
## OPEN MPN… ON A LARGE FILE (the bug-fix campaign 2026-12-18, hrec-5): the
## file chosen is read and checked strictly on a worker thread behind a
## short "Checking the file…" note — the screen keeps drawing — and only
## then handed on, or refused in the popup as before. A small file is
## checked at once, as it always was. The browser's import of a large
## record does the same ([method MpnFiles.import_later]). Cancel on the
## note, or the screen going away, drops the answer.

const Limits := preload("res://tests/unit/test_c1218o_frec_limits.gd")
const Group := preload("res://tests/unit/test_c1217m_mmatch_group.gd")

var _folder := ""


func before_each() -> void:
	_folder = ProjectSettings.globalize_path("user://c1218o_frec_open_" + MpnArchive.new_id())
	DirAccess.make_dir_recursive_absolute(_folder)


func after_each() -> void:
	await _checks_done()
	Group._remove(_folder.path_join("records"))
	Group._remove(_folder)


## A record of about 2.4 MB (20,000 comments), well past the size checked
## at once; [param bad]: one header key the validator refuses (the reader
## takes it).
func _big(bad := false) -> PackedByteArray:
	var events: Array = []
	for n in 20000:
		events.append('comment {"text":"%s"}' % "a long line of commentary, ".repeat(4))
	var text := Limits.record(["[X/Bad 1]"] if bad else [], events)
	var bytes := text.to_utf8_buffer()
	assert_gt(bytes.size(), MpnFiles.QUICK_BYTES * 4, "a large file")
	return bytes


func _put(name: String, bytes: PackedByteArray) -> String:
	var path := _folder.path_join(name)
	Group._put(path, bytes)
	return path


func _host() -> Control:
	var host := Control.new()
	host.size = Vector2(1280, 720)
	add_child_autofree(host)
	return host


func _picker(host: Node) -> FileDialog:
	for child in host.get_children():
		if child is FileDialog:
			return child
	return null


func _said(host: Node) -> String:
	var out := ""
	var stack: Array[Node] = [host]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Label and not node.is_queued_for_deletion():
			out += (node as Label).text + "\n"
		stack.append_array(node.get_children())
	return out


func _checks_done(frames := 1200) -> void:
	for i in frames:
		if get_tree().get_nodes_in_group(MpnFiles.CHECK_GROUP).is_empty():
			return
		await get_tree().process_frame
	fail_test("the check did not end")


func _note(host: Node) -> Control:
	var popup := UiChrome.open_popup(host)
	return popup if popup != null and _said(popup).contains(MpnFiles.CHECKING) else null


func test_a_large_file_is_checked_off_the_screen_s_frame_behind_a_note() -> void:
	var path := _put("big.mpn", _big())
	var host := _host()
	var chosen: Array = []
	MpnFiles.choose(host, func(p: String) -> bool:
		chosen.append(p)
		return true)
	var picker := _picker(host)
	assert_not_null(picker)
	if picker == null:
		return
	var started := Time.get_ticks_usec()
	picker.file_selected.emit(path)
	var spent := Time.get_ticks_usec() - started
	assert_eq(chosen, [], "not checked while the screen waits for its frame")
	var note := _note(host)
	assert_not_null(note, "the note says the file is being checked")
	if note != null:
		assert_not_null(note.find_child("Cancel", true, false), "and it can be cancelled")
	await _checks_done()
	assert_eq(chosen, [path], "handed on once checked")
	await get_tree().process_frame
	assert_null(_note(host), "the note is gone")
	# What the frame was held for, against the check itself.
	started = Time.get_ticks_usec()
	assert_eq(MpnFiles.refusal(path), "")
	var check := Time.get_ticks_usec() - started
	gut.p("the choice took %.1f ms of the frame; the check takes %.1f ms" % [spent / 1000.0, check / 1000.0])
	assert_lt(spent, check / 4, "the frame is not held for the check")


func test_a_large_file_the_specification_refuses_is_refused_after_the_check() -> void:
	var path := _put("bad.mpn", _big(true))
	var host := _host()
	var chosen: Array = []
	MpnFiles.choose(host, func(p: String) -> bool:
		chosen.append(p)
		return true)
	_picker(host).file_selected.emit(path)
	await _checks_done()
	await get_tree().process_frame
	assert_eq(chosen, [], "not handed on")
	var said := _said(host)
	assert_string_contains(said, "Cannot view MPN")
	assert_string_contains(said, "This file does not follow the MPN specification.")
	assert_string_contains(said, "Line 9: The header key")
	assert_false(said.contains(MpnFiles.CHECKING), "the note is gone")


func test_cancel_or_a_screen_that_went_away_drops_the_answer() -> void:
	var path := _put("big.mpn", _big())
	var host := _host()
	var chosen: Array = []
	var take := func(p: String) -> bool:
		chosen.append(p)
		return true
	MpnFiles.choose(host, take)
	_picker(host).file_selected.emit(path)
	var note := _note(host)
	assert_not_null(note)
	if note == null:
		return
	(note.find_child("Cancel", true, false) as Button).pressed.emit()
	await _checks_done()
	await get_tree().process_frame
	assert_eq(chosen, [], "Cancel: nothing opened")
	assert_false(_said(host).contains("Cannot view MPN"), "and nothing said")
	var gone := Control.new()
	add_child(gone)
	MpnFiles.choose(gone, take)
	_picker(gone).file_selected.emit(path)
	gone.free()
	await _checks_done()
	assert_eq(chosen, [], "the screen went away: nothing opened")


func test_a_small_file_is_still_checked_at_once() -> void:
	var path := _put("small.mpn", Limits.record().to_utf8_buffer())
	var host := _host()
	var chosen: Array = []
	MpnFiles.choose(host, func(p: String) -> bool:
		chosen.append(p)
		return true)
	_picker(host).file_selected.emit(path)
	assert_eq(chosen, [path], "at once, no note")
	assert_null(_note(host))


func test_the_browser_s_import_of_a_large_record_is_checked_the_same_way() -> void:
	var bytes := _big()
	var records := _folder.path_join("records")
	var host := _host()
	var chosen: Array = []
	MpnFiles.import_later(host, bytes, func(p: String) -> bool:
		chosen.append(p)
		return true, records)
	assert_eq(chosen, [], "not on this frame")
	assert_not_null(_note(host))
	await _checks_done()
	assert_eq(chosen.size(), 1, "kept and handed on")
	if chosen.size() == 1:
		assert_eq(String(chosen[0]).get_base_dir(), records)
		assert_eq(FileAccess.get_file_as_bytes(chosen[0]), bytes, "kept as it came")
	var refused := _host()
	MpnFiles.import_later(refused, _big(true), func(p: String) -> bool:
		chosen.append(p)
		return true, records)
	await _checks_done()
	await get_tree().process_frame
	assert_eq(chosen.size(), 1, "a refused one is not kept")
	assert_string_contains(_said(refused), "This file does not follow the MPN specification.")
	assert_eq(MpnArchive.files(records).size(), 1)
	# A match file comes in the same way, checked as one.
	var match_bytes := MpnMatch.bundle_bytes(_match_paths())
	var zipped := _host()
	MpnFiles.import_later(zipped, match_bytes, func(p: String) -> bool:
		chosen.append(p)
		return true, records)
	await _checks_done()
	assert_eq(chosen.size(), 2)
	assert_eq(MpnArchive.bundles(records).size(), 1, "the match file kept once")


## Two recordings of one match that unpack to about 700 KB together: a
## large match file, however well it packs.
func _match_paths() -> Array[String]:
	var paths: Array[String] = []
	for game in [1, 2]:
		var text := Group.record_text("frec-big-match", game, "Alice", "Bob", "1-0",
			"2026-12-18T10:0%d:00Z" % game, "2026-12-18T10:00:00Z", 6000)
		paths.append(_put("2026121810%02d00-game%d.mpn" % [game, game], text.to_utf8_buffer()))
	return paths

extends GameTest
## OPEN MPN… READS A LARGE FILE ONCE (the bug-fix campaign 2026-12-18,
## after hrec-5): the worker that checks the chosen file also parses it,
## and Past Games opens what it parsed ([method PastGamesScreen.open_record]
## and its match path) instead of reading and parsing the file again on
## the screen's frame — 2.1 s for a 17.8 MB record. Proved by changing the
## file on disk the moment the check has ended, before the screen opens
## it: the screen shows what was checked, never what lies there after. The
## longest frame while it opens is measured beside the parse it no longer
## holds.

const Limits := preload("res://tests/unit/test_c1218o_frec_limits.gd")
const Group := preload("res://tests/unit/test_c1217m_mmatch_group.gd")

var _folder := ""


func before_each() -> void:
	super.before_each()
	_folder = ProjectSettings.globalize_path("user://c1218o_frec_once_" + MpnArchive.new_id())
	DirAccess.make_dir_recursive_absolute(_folder.path_join("records"))


func after_each() -> void:
	for i in 600:
		if get_tree().get_nodes_in_group(MpnFiles.CHECK_GROUP).is_empty():
			break
		await get_tree().process_frame
	Group._remove(_folder.path_join("records"))
	Group._remove(_folder)


func _screen() -> PastGamesScreen:
	var screen := PastGamesScreen.new()
	screen.archive_directory = _folder.path_join("records")
	add_child_autofree(screen)
	return screen


func _picker(host: Node) -> FileDialog:
	for child in host.get_children():
		if child is FileDialog:
			return child
	return null


## A record of [param events] events (comments after the opening state).
func _record(events: int) -> String:
	var lines: Array = []
	for n in events - 1:
		lines.append('comment {"text":"%s"}' % "a long line of commentary, ".repeat(4))
	return Limits.record([], lines)


## Open MPN… on [param path] from [param screen]; the moment the worker's
## check has ended (before the screen hears of it this frame), [param
## path] is overwritten with [param after] (when given). The longest frame
## from then on, in ms.
func _open_and_swap(screen: PastGamesScreen, path: String, after: PackedByteArray) -> float:
	screen._open_picker()
	var picker := _picker(screen)
	assert_not_null(picker)
	if picker == null:
		return 0.0
	picker.file_selected.emit(path)
	var swapped := false
	var longest := 0.0
	var last := Time.get_ticks_usec()
	for i in 1200:
		# process_frame comes before the nodes' _process: the check's node
		# has not handed its answer on yet this frame.
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if swapped:
			longest = maxf(longest, (now - last) / 1000.0)
		last = now
		var checks := get_tree().get_nodes_in_group(MpnFiles.CHECK_GROUP)
		if checks.is_empty():
			if swapped:
				break
			continue
		var check: Node = checks[0]
		if swapped or int(check.get("task")) < 0:
			continue
		# Held until the file is swapped: a worker that ended between this
		# look and the node's own _process handed its answer on unseen
		# (GitHub's gate, 2026-12-28).
		check.set_process(false)
		if WorkerThreadPool.is_task_completed(int(check.get("task"))):
			if not after.is_empty():
				Group._put(path, after)
			swapped = true
			check.set_process(true)
			last = Time.get_ticks_usec()
	await get_tree().process_frame
	longest = maxf(longest, (Time.get_ticks_usec() - last) / 1000.0)
	assert_true(swapped, "the check ended on a worker")
	return longest


func test_a_large_record_is_opened_from_what_the_check_parsed() -> void:
	var path := _folder.path_join("big.mpn")
	Group._put(path, _record(20000).to_utf8_buffer())
	var screen := _screen()
	await _open_and_swap(screen, path, _record(3).to_utf8_buffer())
	assert_eq(screen.current_path, path)
	assert_eq(screen._record_count(), 20000, "the record checked, not the file read again")


func test_the_frame_that_opens_it_does_not_hold_a_parse() -> void:
	var path := _folder.path_join("big.mpn")
	Group._put(path, _record(20000).to_utf8_buffer())
	# The file's own parse, and the whole opening as it was: read, parse,
	# open — on one frame (best of two each).
	var parse_ms := 1e9
	var direct_ms := 1e9
	for attempt in 2:
		var started := Time.get_ticks_usec()
		assert_eq(String(MpnArchive.read(path).error), "")
		parse_ms = minf(parse_ms, (Time.get_ticks_usec() - started) / 1000.0)
		var plain := _screen()
		started = Time.get_ticks_usec()
		assert_true(plain.open_record(path))
		direct_ms = minf(direct_ms, (Time.get_ticks_usec() - started) / 1000.0)
		plain.queue_free()
		await get_tree().process_frame
	var screen := _screen()
	var longest := await _open_and_swap(screen, path, PackedByteArray())
	gut.p("a 2.4 MB record: the file's parse %.1f ms; read and opened on one frame %.1f ms; the longest frame after Open MPN…'s check %.1f ms"
		% [parse_ms, direct_ms, longest])
	assert_eq(screen._record_count(), 20000)
	assert_lt(longest, direct_ms - parse_ms / 2.0, "the frame that opens it holds no parse of its own")


func test_a_large_match_file_is_opened_from_what_the_check_read() -> void:
	var paths: Array[String] = []
	for game in [1, 2]:
		var text := Group.record_text("frec-once", game, "Alice", "Bob", "1-0",
			"2026-12-18T10:0%d:00Z" % game, "2026-12-18T10:00:00Z", 6000)
		paths.append(_folder.path_join("game%d.mpn" % game))
		Group._put(paths[-1], text.to_utf8_buffer())
	var path := _folder.path_join("match.zip")
	Group._put(path, MpnMatch.bundle_bytes(paths))
	var small: Array[String] = []
	for game in [1, 2]:
		small.append(_folder.path_join("small%d.mpn" % game))
		Group._put(small[-1], Group.record_text("frec-other", game, "Carol", "Dan", "0-1").to_utf8_buffer())
	var screen := _screen()
	await _open_and_swap(screen, path, MpnMatch.bundle_bytes(small))
	assert_eq(screen._record_count(), 6002, "the match checked, not the file read again")
	assert_eq(String(screen.document.headers.get("Player.P1", "")), "Alice")

extends GutTest
## A WHOLE MATCH, EXPORTED AND OPENED (campaign 2026-12-17, mmatch): the
## file dialogs of [MpnFiles] for a match bundle ([MpnMatch]) — Export
## match saves one `.zip` (`export_match`), Open MPN… takes a `.zip` too
## and checks it before handing it on, and the browser's import keeps a
## bundle in the records folder as `import-<id>.zip` (`import_bytes`).

const Group := preload("res://tests/unit/test_c1217m_mmatch_group.gd")

var _folder := ""
var _minute := 0


func before_each() -> void:
	_folder = ProjectSettings.globalize_path("user://c1217m_mmatch_files_" + MpnArchive.new_id())
	DirAccess.make_dir_recursive_absolute(_folder)
	_minute = 0


func after_each() -> void:
	Group._remove(_folder)


func _recording(text: String) -> String:
	_minute += 1
	var path := _folder.path_join("20261217T10%02d00Z-%s.mpn" % [_minute, MpnArchive.new_id()])
	Group._put(path, text.to_utf8_buffer())
	return path


func _match() -> Array[String]:
	var paths: Array[String] = []
	for game in [1, 2]:
		paths.append(_recording(Group.record_text("files-match", game, "Alice", "Bob", "1-0",
			"2026-12-17T10:0%d:00Z" % game, "2026-12-17T10:00:00Z")))
	return paths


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
		if node is Label:
			out += (node as Label).text + "\n"
		elif node is RichTextLabel:
			out += (node as RichTextLabel).text + "\n"
		stack.append_array(node.get_children())
	return out


func test_export_match_saves_one_zip_named_for_the_match() -> void:
	var paths := _match()
	var host := _host()
	MpnFiles.export_match(host, paths)
	var picker := _picker(host)
	assert_not_null(picker, "the save dialog opened")
	if picker == null:
		return
	assert_eq(picker.file_mode, FileDialog.FILE_MODE_SAVE_FILE)
	assert_eq(picker.filters.size(), 1)
	assert_string_contains(picker.filters[0], "*.zip")
	assert_false(picker.filters[0].contains("*.mpn"), "a match is saved as a zip only")
	assert_eq(picker.current_file, "2026-12-17-Alice vs Bob.zip")
	var path := _folder.path_join("saved.zip")
	picker.file_selected.emit(path)
	assert_string_contains(_said(host), "Match saved.")
	var read := MpnMatch.read_bundle(path)
	assert_eq(read["error"], "")
	assert_eq((read["games"] as Array).size(), 2)
	for i in 2:
		assert_eq(read["games"][i]["bytes"], FileAccess.get_file_as_bytes(paths[i]))
	assert_false(FileAccess.file_exists(Settings.pending_path(path)), "nothing pending left behind")


func test_export_match_wants_a_zip_name_and_says_what_it_cannot_export() -> void:
	var paths := _match()
	var host := _host()
	MpnFiles.export_match(host, paths)
	var path := _folder.path_join("saved.mpn")
	_picker(host).file_selected.emit(path)
	assert_string_contains(_said(host), "Please use a filename ending in .zip.")
	assert_false(FileAccess.file_exists(path), "nothing written under another name")
	await get_tree().process_frame
	var other := _recording(Group.record_text("another", 1, "Alice", "Bob", "0-1"))
	var mixed := _host()
	MpnFiles.export_match(mixed, [paths[0], other] as Array[String])
	assert_null(_picker(mixed), "no dialog for what cannot be exported")
	assert_string_contains(_said(mixed), "Cannot export the match")
	assert_string_contains(_said(mixed), "These recordings belong to different matches.")


func test_open_mpn_takes_a_match_zip_and_checks_it_first() -> void:
	var bundle := _folder.path_join("bundle.zip")
	Group._put(bundle, MpnMatch.bundle_bytes(_match()))
	var host := _host()
	var chosen: Array = []
	MpnFiles.choose(host, func(path: String) -> bool:
		chosen.append(path)
		return true)
	var picker := _picker(host)
	assert_not_null(picker)
	if picker == null:
		return
	assert_eq(picker.filters.size(), 1)
	assert_string_contains(picker.filters[0], "*.mpn")
	assert_string_contains(picker.filters[0], "*.zip")
	picker.file_selected.emit(bundle)
	assert_eq(chosen, [bundle], "a good match file is handed on")
	await get_tree().process_frame
	var bad := _folder.path_join("bad.zip")
	Group._put(bad, "not a zip".to_utf8_buffer())
	var again := _host()
	MpnFiles.choose(again, func(path: String) -> bool:
		chosen.append(path)
		return true)
	_picker(again).file_selected.emit(bad)
	assert_eq(chosen, [bundle], "a bad one is not")
	assert_string_contains(_said(again), "Cannot view MPN")
	assert_string_contains(_said(again), "not a match file")


func test_the_browser_keeps_an_imported_match_zip_once() -> void:
	var bytes := MpnMatch.bundle_bytes(_match())
	var records := _folder.path_join("records")
	var host := _host()
	var chosen: Array = []
	var selected := func(path: String) -> bool:
		chosen.append(path)
		return true
	var kept := MpnFiles.import_bytes(host, bytes, selected, records)
	assert_true(kept.get_file().begins_with("import-") and kept.ends_with(".zip"), kept)
	assert_eq(kept.get_base_dir(), records)
	assert_eq(FileAccess.get_file_as_bytes(kept), bytes)
	assert_eq(chosen, [kept])
	assert_eq(MpnArchive.files(records), [] as Array[String], "not listed as a recording")
	assert_eq(MpnArchive.bundles(records), [kept] as Array[String])
	assert_eq(MpnFiles.import_bytes(host, bytes, selected, records), kept, "the same file brought in again")
	assert_eq(MpnArchive.bundles(records).size(), 1, "kept once")
	# A damaged zip is refused and nothing of it stays.
	var broken := bytes.slice(0, bytes.size() / 2)
	var refused := _host()
	assert_eq(MpnFiles.import_bytes(refused, broken, selected, records), "")
	assert_string_contains(_said(refused), "Cannot view MPN")
	assert_string_contains(_said(refused), "This file is not a whole zip", "said of the file, not a scratch name")
	assert_false(_said(refused).contains(".tmp."))
	assert_eq(Array(DirAccess.get_files_at(records)), [kept.get_file()], "nothing else kept, nothing pending")
	# A record still comes in as before.
	var record := Group.record_text("lone", 1, "Alice", "Bob", "1-0").to_utf8_buffer()
	var as_record := MpnFiles.import_bytes(host, record, selected, records)
	assert_true(as_record.ends_with(".mpn"), as_record)
	assert_eq(MpnArchive.files(records), [as_record] as Array[String])

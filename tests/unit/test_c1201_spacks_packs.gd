extends GutTest
## THE PACK SWITCHES, THE RESCAN AND THE START'S PACK CHECKS LEAVE THE
## DRAWING THREAD (smoothness campaign 2026-12-01, fixer spacks: F2, F3).
##
## F2: Enable/Disable on the Card Packs page was a 95-121 ms press before
## its hourglass showed — freeing the old pool, building every pack's script
## list again, deep copies of 3,519 rows — and Rescan one frame of 0.3 s
## (0.6 s with real packs: the checks one after another, and every pack
## mounted again). The old pool is now freed by the build on its thread
## ([method CardRegistry._drop_pool]), the script lists are built once
## ([method CardPacks._scripts_of]), the registry keeps the rows it is given
## ([method CardRegistry.configure_expansion_packs]), a Rescan's checks run
## on worker threads ([method CardPacks.rescan_in_background]) and a file
## already mounted is not mounted again ([method CardPacks._mount]).
## F3: the start's checks run side by side on worker threads ([method
## CardPacks._hash_plan]) — and find exactly what the checks one by one
## find, refusals, an earlier pack's rules note and the trusted manifest's
## word included, which is what most of this file pins.

const SCRATCH := "user://c1201_spacks_packs"

var _available: Dictionary = {}
var _rejections: Array[Dictionary] = []
var _lines: Array[String] = []
var _had_seals := false
var _saved_seals := PackedByteArray()
var _rescans := 0


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))
	_had_seals = FileAccess.file_exists(PackSeal.FILE)
	_saved_seals = FileAccess.get_file_as_bytes(PackSeal.FILE) if _had_seals else PackedByteArray()
	CardPacks.rescanned.connect(_count_rescan)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	CardPacks.rescanned.disconnect(_count_rescan)
	CardPacks.check_side_by_side = true
	_put_seals(_had_seals, _saved_seals)
	_remove_tree(SCRATCH)
	CardRegistry.ensure_loaded()


func before_each() -> void:
	CardPacks.check_side_by_side = true
	_available = CardPacks._available.duplicate()
	_rejections = CardPacks._rejections.duplicate()
	_lines = CardPacks.report_lines.duplicate()


func after_each() -> void:
	CardPacks.check_side_by_side = true
	CardPacks._stop_scan()
	CardPacks._available = _available
	CardPacks._rejections = _rejections
	CardPacks.report_lines = _lines
	while CardRegistry.is_loading() and not CardRegistry.poll():
		await get_tree().process_frame


func _count_rescan() -> void:
	_rescans += 1


# --- F2: the press ---

func test_a_switch_is_a_short_press_and_the_build_frees_the_old_pool() -> void:
	assert_true(CardPacks.has_pack(FallenEmpiresPack.ID), "the runner's Pack 2")
	var ids: Array[String] = [FallenEmpiresPack.ID]
	var was_on := CardPacks.is_enabled(FallenEmpiresPack.ID)
	if was_on:
		CardPacks.set_enabled_many(ids, false)
	CardRegistry.ensure_loaded()
	var before := CardRegistry.size()
	var started := Time.get_ticks_usec()
	assert_true(CardPacks.set_enabled_many(ids, true, true))
	var press := float(Time.get_ticks_usec() - started) / 1000.0
	assert_true(CardRegistry.is_loading(), "built on its thread")
	# Was 95-121 ms on the desk with ten packs (the old pool freed, the
	# script lists built, every row copied, all in the press); 6-8 ms now.
	assert_lt(press, 60.0, "the press: %.1f ms" % press)
	while not CardRegistry.poll():
		await get_tree().process_frame
	assert_true(CardRegistry._retired.is_empty(), "the old pool freed by the build")
	assert_eq(CardRegistry.size(), before + FallenEmpiresPack.names().size())
	assert_true(CardPacks.set_enabled_many(ids, false, true))
	while not CardRegistry.poll():
		await get_tree().process_frame
	assert_eq(CardRegistry.size(), before, "and back")
	assert_true(CardRegistry._retired.is_empty())
	if was_on:
		CardPacks.set_enabled_many(ids, true)


func test_a_reconfiguration_sets_the_pool_aside_and_unload_frees_it_at_once() -> void:
	CardRegistry.ensure_loaded()
	var cards := CardRegistry._cards
	var count := cards.size()
	CardRegistry.configure_expansion_packs(CardRegistry._expansion_sets,
		CardRegistry._expansion_scripts, CardRegistry._expansion_records)
	assert_false(CardRegistry._retired.is_empty(), "set aside, not freed here")
	assert_true(CardRegistry._cards.is_empty(), "the registry's pool is a fresh one")
	assert_eq(cards.size(), count, "the old cards are still whole: freed by the next build")
	cards = {}
	CardRegistry.unload()
	assert_true(CardRegistry._retired.is_empty(), "the process end leaves nothing behind")
	assert_true(CardRegistry._cards.is_empty())
	CardRegistry.ensure_loaded()
	assert_true(CardRegistry._retired.is_empty())


func test_the_registry_keeps_the_rows_it_is_given_in_lists_of_its_own() -> void:
	var sets := {"zz1": {"names": ["Nothing Here"], "published_printings": 1}}
	var scripts: Array = [{"name": "Nothing Here", "set": "zz1", "path": "res://nowhere.gd"}]
	var records: Array = [{"name": "Nothing Here", "set": "zz1", "rarity": "common"}]
	var had_sets := CardRegistry._expansion_sets
	var had_scripts := CardRegistry._expansion_scripts
	var had_records := CardRegistry._expansion_records
	CardRegistry.unload()
	CardRegistry.configure_expansion_packs(sets, scripts, records)
	assert_true(is_same(CardRegistry._expansion_records[0], records[0]), "the row itself, not a deep copy")
	assert_true(is_same(CardRegistry._expansion_scripts[0], scripts[0]))
	assert_false(is_same(CardRegistry._expansion_records, records), "a list of its own")
	records.append({"name": "Later", "set": "zz1"})
	sets.erase("zz1")
	assert_eq(CardRegistry._expansion_records.size(), 1, "the caller's list changing later changes nothing here")
	assert_true(CardRegistry._expansion_sets.has("zz1"))
	CardRegistry.configure_expansion_packs(had_sets, had_scripts, had_records)
	CardRegistry.unload()
	CardRegistry.ensure_loaded()


func test_each_packs_script_list_is_built_once() -> void:
	for contract in CardPacks.expansions():
		var first: Array = CardPacks._scripts_of(contract)
		assert_true(is_same(CardPacks._scripts_of(contract), first), "%s: kept" % contract.ID)
		assert_eq(first, contract.scripts(), "%s: the contract's own list" % contract.ID)


func test_a_file_already_mounted_is_not_mounted_again() -> void:
	var path := ProjectSettings.globalize_path(SCRATCH.path_join("never_there.zip"))
	CardPacks._mounted[path] = "seal-of-that-file"
	# The engine would refuse this path: true means it was not asked.
	assert_true(CardPacks._mount(path, "seal-of-that-file"))
	CardPacks._mounted.erase(path)


# --- F3: the checks side by side find what the checks one by one find ---

func test_the_checks_side_by_side_find_exactly_what_the_checks_one_by_one_find() -> void:
	var paths := _mixed_paths()
	if paths.is_empty():
		return
	for sealed in [false, true]:
		PackSeal.clear()
		if sealed:
			CardPacks.check_side_by_side = false
			_take(paths)
		var seals_before := _seal_bytes()
		CardPacks.check_side_by_side = false
		var scans := CardPacks.scans_started
		var one_by_one := _take(paths)
		assert_eq(CardPacks.scans_started, scans, "one by one: no worker thread")
		var seals_one := _seal_bytes()
		_put_seals(not seals_before.is_empty(), seals_before)
		CardPacks.check_side_by_side = true
		var side := _take(paths)
		if CardPacks._threads_here():
			assert_eq(CardPacks.scans_started, scans + 1, "side by side: one round on worker threads")
		var seals_side := _seal_bytes()
		var state := "sealed" if sealed else "first start"
		assert_eq(side["ids"], one_by_one["ids"], state + ": the same packs taken")
		for id in one_by_one["available"]:
			assert_true(side["available"][id] == one_by_one["available"][id], "%s: %s's report" % [state, id])
		assert_eq(side["rejections"], one_by_one["rejections"], state + ": the same refusals")
		assert_eq(side["lines"], one_by_one["lines"], state + ": the same report lines")
		assert_eq(seals_side, seals_one, state + ": the same seals written")
		# The rules the trusted manifests set, as before.
		assert_true(one_by_one["available"].has(AlliancesPack.ID), state + ": a Pack 5 with its first note is taken")
		assert_eq(String(side["available"][AlliancesPack.ID]["manifest"]["rules_note"]),
			String(_trusted(AlliancesPack.PREFIX)["rules_note"]), state + ": and shows the current note")
		assert_eq(_why(side["rejections"], "foreign_note"), "Pack 8 manifest mismatch: rules_note",
			state + ": another pack's old note is still a mismatch")
		assert_string_contains(_why(side["rejections"], "old_version"), "this is Pack 3 version 0.9.9",
			state + ": an older Pack 3 is refused by its version")
		assert_string_contains(_why(side["rejections"], "garbage"), "invalid ZIP directory",
			state + ": a file that is no zip")
		assert_true(String(side["available"][IceAgePack.ID]["path"]).ends_with(IceAgePack.FILE_NAME)
			and not String(side["available"][IceAgePack.ID]["path"]).contains("old_version"),
			state + ": the next Pack 3 in line is taken")


# --- F2: a Rescan's checks beside the window ---

func test_a_rescan_in_the_background_reads_the_folder_beside_the_window() -> void:
	if not CardPacks._threads_here():
		pass_test("no worker threads here")
		return
	var ids_before := CardPacks.available_ids()
	var lines_before := CardPacks.report_lines.size()
	_rescans = 0
	assert_true(CardPacks.rescan_in_background())
	assert_true(CardPacks.is_rescanning())
	assert_true(CardPacks.rescan_in_background(), "asked again: the same round")
	assert_eq(_rescans, 0, "nothing said before the checks are in")
	assert_eq(CardPacks.available_ids(), ids_before, "the packs stay as they were meanwhile")
	var frames := 0
	while CardPacks.is_rescanning() and frames < 600:
		await get_tree().process_frame
		frames += 1
	assert_false(CardPacks.is_rescanning(), "done in %d frames" % frames)
	assert_eq(_rescans, 1, "rescanned once")
	assert_eq(CardPacks.available_ids(), ids_before)
	assert_eq(CardPacks.report_lines.size(), lines_before)
	assert_true(CardRegistry.is_loading() or CardRegistry.poll(), "the pool rebuilt behind it")


func test_a_rescan_asked_for_meanwhile_lets_the_round_go() -> void:
	if not CardPacks._threads_here():
		pass_test("no worker threads here")
		return
	_rescans = 0
	assert_true(CardPacks.rescan_in_background())
	CardPacks.rescan()
	assert_false(CardPacks.is_rescanning(), "the round is let go: the folder was read now")
	assert_eq(_rescans, 1)
	for i in 5:
		await get_tree().process_frame
	assert_eq(_rescans, 1, "and nothing it found is used later")


func test_where_no_thread_may_run_the_rescan_is_the_old_one() -> void:
	CardPacks.check_side_by_side = false
	assert_false(CardPacks.rescan_in_background(), "the caller rescans in one go")
	assert_false(CardPacks.is_rescanning())


# --- helpers ---

## The runner's ten packs, with refused and earlier copies among them, in
## the order of a folder search: an older Pack 3 before the good one, a
## Pack 4 that is no zip, a Pack 5 carrying its first rules note (taken),
## a Pack 8 carrying Pack 9's old note (refused) before the good one.
func _mixed_paths() -> Array:
	var out: Array = []
	for number in range(1, 11):
		var source := OS.get_environment("SHANDALAR_PACK_%d" % number)
		if source == "" or not FileAccess.file_exists(source):
			fail_test("the runner built no Pack %d" % number)
			return []
	out.append(OS.get_environment("SHANDALAR_PACK_1"))
	out.append(OS.get_environment("SHANDALAR_PACK_2"))
	out.append(_rebuilt(3, "old_version", {"version": "0.9.9"}))
	out.append(OS.get_environment("SHANDALAR_PACK_3"))
	var garbage := ProjectSettings.globalize_path(SCRATCH.path_join("garbage"))
	DirAccess.make_dir_recursive_absolute(garbage)
	var file := FileAccess.open(garbage.path_join(HomelandsPack.FILE_NAME), FileAccess.WRITE)
	file.store_string("not a zip at all")
	file.close()
	out.append(garbage.path_join(HomelandsPack.FILE_NAME))
	out.append(OS.get_environment("SHANDALAR_PACK_4"))
	out.append(_rebuilt(5, "first_note", {"rules_note": PortalPack.EARLIER_RULES_NOTES[3]}))
	out.append(OS.get_environment("SHANDALAR_PACK_6"))
	out.append(OS.get_environment("SHANDALAR_PACK_7"))
	out.append(_rebuilt(8, "foreign_note", {"rules_note": PortalPack.EARLIER_RULES_NOTES[5]}))
	out.append(OS.get_environment("SHANDALAR_PACK_8"))
	out.append(OS.get_environment("SHANDALAR_PACK_9"))
	out.append(OS.get_environment("SHANDALAR_PACK_10"))
	for path in out:
		assert_ne(String(path), "")
	return out


## [method CardPacks._take_packs] over [param paths] from nothing, without
## mounting; what it found, the milliseconds taken out of its lines.
func _take(paths: Array) -> Dictionary:
	CardPacks._available.clear()
	CardPacks._rejections.clear()
	CardPacks.report_lines.clear()
	CardPacks._take_packs(paths, false)
	var lines: Array[String] = []
	var timing := RegEx.create_from_string(", \\d+ ms\\)")
	for line in CardPacks.report_lines:
		lines.append(timing.sub(line, ")"))
	var rejections: Array = []
	for one in CardPacks._rejections:
		rejections.append(one.duplicate(true))
	return {"ids": CardPacks.available_ids(), "available": CardPacks._available.duplicate(true),
		"rejections": rejections, "lines": lines}


func _why(rejections: Array, folder: String) -> String:
	for one in rejections:
		if String(one.get("path", "")).contains("/" + folder + "/"):
			return String(one.get("why", ""))
	return "(not refused)"


func _trusted(prefix: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		"res://packaging/" + prefix + "manifest.json"))
	return parsed if parsed is Dictionary else {}


## Pack [param number] rebuilt under `<SCRATCH>/<tag>/` from the runner's
## metadata-only zip with [param changes] made to its manifest — written by
## Python's zipfile, as the runner's packs are (see
## tests/unit/test_c1201_shell_pack_notes.gd).
func _rebuilt(number: int, tag: String, changes: Dictionary) -> String:
	var source := OS.get_environment("SHANDALAR_PACK_%d" % number)
	var reader := ZIPReader.new()
	assert_eq(reader.open(source), OK)
	var entries := {}
	var manifest_name := ""
	for name in reader.get_files():
		entries[name] = reader.read_file(name).get_string_from_utf8()
		if name.ends_with("/manifest.json"):
			manifest_name = name
	reader.close()
	var manifest: Dictionary = JSON.parse_string(entries[manifest_name])
	manifest.merge(changes, true)
	entries[manifest_name] = JSON.stringify(manifest, "  ")
	var folder := ProjectSettings.globalize_path(SCRATCH.path_join(tag))
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(source.get_file())
	var spec := path + ".json"
	var file := FileAccess.open(spec, FileAccess.WRITE)
	file.store_string(JSON.stringify(entries))
	file.close()
	var output := []
	var status := OS.execute("python3", ["-I", "-c",
		"import json, sys, zipfile\nentries = json.load(open(sys.argv[1], encoding='utf-8'))\nwith zipfile.ZipFile(sys.argv[2], 'w', zipfile.ZIP_DEFLATED) as z:\n    for name, text in entries.items():\n        z.writestr(name, text.encode('utf-8'))\n",
		spec, path], output, true)
	assert_eq(status, 0, "\n".join(PackedStringArray(output)))
	return path


func _seal_bytes() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(PackSeal.FILE) if FileAccess.file_exists(PackSeal.FILE) \
		else PackedByteArray()


func _put_seals(present: bool, bytes: PackedByteArray) -> void:
	PackSeal.clear()
	if present:
		var file := FileAccess.open(PackSeal.FILE, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()


static func _remove_tree(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var child := folder.path_join(name)
		if dir.current_is_dir():
			_remove_tree(child)
		else:
			DirAccess.remove_absolute(child)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(folder)

extends GutTest
## THE REPORT BUNDLE, second half (campaign 2026-12-18, builder-073): a
## stalled game's bundle says why it did not end and where it stood, and
## replays to the same stall; a game that was in play when its run stopped
## gets a bundle from `--resume` before it is played again; and a bundle is
## untrusted input — every way one can be wrong is a refusal (exit 2) that
## says what is wrong, and nothing is unpacked or run. The first half is
## tests/tools/test_c1218o_olab_bundle.gd.

const LabBundle := preload("res://DeckLab/lab_bundle.gd")

const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]

## One stalled game, bundled: the stall guard cut to 30 steps (the Lab's
## test knob, `stall_steps`), so the game stops on its first turns.
var _stall_out := ""
var _stall_code := -1
var _stall_error := {}
var _made: Array[String] = []


func before_all() -> void:
	_stall_out = "user://c1218o_olab_stall_%d" % Time.get_ticks_usec()
	var lab = load("res://DeckLab/simulate.gd").new()
	lab.stall_steps = 30
	_stall_code = lab._main(PackedStringArray(DUEL + QUIET + ["--games", "1", "--seed", "5",
		"--bundle", "--out", _stall_out]))
	_stall_error = lab.last_error
	lab.free()


func after_all() -> void:
	_remove_tree(ProjectSettings.globalize_path(_stall_out))


func after_each() -> void:
	for path in _made:
		_remove_tree(ProjectSettings.globalize_path(path))
	_made.clear()


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
		if FileAccess.file_exists(absolute):
			DirAccess.remove_absolute(absolute)
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		_remove_tree(absolute.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(absolute)


func _lab():
	return autofree(load("res://DeckLab/simulate.gd").new())


func _scratch(kind: String) -> String:
	var path := "user://c1218o_olab_trust_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


func _scratch_zip(kind: String) -> String:
	var path := "user://c1218o_olab_trust_%s_%d_%d.zip" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


func _stall_zip() -> String:
	var dir := DirAccess.open(_stall_out.path_join("records"))
	if dir == null:
		return ""
	for file_name in dir.get_files():
		if file_name.ends_with(".zip"):
			return _stall_out.path_join("records").path_join(file_name)
	return ""


func _stall_files() -> Dictionary:
	var zip := _stall_zip()
	assert_ne(zip, "", "the stalled game's bundle")
	if zip == "":
		return {}
	var read := LabBundle.read(ProjectSettings.globalize_path(zip))
	assert_false(read.has("error"), str(read.get("error", "")))
	return read.get("files", {})


func _manifest(files: Dictionary) -> Dictionary:
	if not files.has(LabBundle.MANIFEST):
		return {}
	var parsed = JSON.parse_string(PackedByteArray(files[LabBundle.MANIFEST]).get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


## A bundle folder holding [param files], with bundle.json replaced by
## [param manifest] when one is given.
func _folder(files: Dictionary, manifest: Variant = null) -> String:
	var folder := _scratch("folder")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for member in files:
		var file := FileAccess.open(folder.path_join(String(member)), FileAccess.WRITE)
		file.store_buffer(files[member])
		file.close()
	if manifest != null:
		var file := FileAccess.open(folder.path_join(LabBundle.MANIFEST), FileAccess.WRITE)
		file.store_string(manifest if manifest is String else JSON.stringify(manifest))
		file.close()
	return folder


## The refusal a replay of [param path] ends in: exit 2, the flag, and its
## message (asserted to hold [param words]).
func _refused(path: String, words: String) -> void:
	var lab = _lab()
	var code: int = lab._main(PackedStringArray(["--replay-bundle", path, "--quiet"]))
	assert_eq(code, 2, "%s: %s" % [words, str(lab.last_error)])
	assert_eq(String(lab.last_error.get("kind", "")), "bundle", str(lab.last_error))
	assert_true(String(lab.last_error.get("message", "")).contains(words),
		"'%s' in: %s" % [words, String(lab.last_error.get("message", ""))])


# ------------------------------------------------------------ the stall --

func test_a_stalled_game_s_bundle_says_why_and_where_it_stood() -> void:
	assert_eq(_stall_code, 0, str(_stall_error))
	var files := _stall_files()
	var m := _manifest(files)
	if m.is_empty():
		return
	assert_eq(String(m.outcome), "stalled", "--bundle alone records the stalls")
	assert_eq(String(m.stall), LabBundle.STALL_STEPS, "the stall guard ran out")
	assert_true(String(m.what).begins_with("The game did not end: the stall guard stopped it at "), String(m.what))
	assert_eq(int(m.settings.max_steps), 30, "the guard it was played with, so a replay uses it")
	var stood: Dictionary = m.stood
	assert_false(bool(stood.game_over))
	assert_true(int(stood.turn) >= 1)
	assert_ne(String(stood.step), "")
	assert_eq((stood.seats as Array).size(), 2)
	assert_true(stood.seats[0].has("hand") and stood.seats[0].has("battlefield") and stood.seats[0].has("life"))
	assert_true(bool(m.checked.same_log), str(m.checked))
	var mpn := MpnCodec.parse(PackedByteArray(files[LabBundle.MPN]).get_string_from_utf8())
	assert_eq(String(mpn.get("error", "?")), "", "the record reads")
	assert_false(bool(mpn.get("finished", true)), "no invented result")
	var records: Array = mpn.get("records", [])
	assert_eq(String(records[records.size() - 1].kind), "close", "it ends with close")
	assert_eq(String(records[records.size() - 2].kind), "comment")
	assert_true(String(records[records.size() - 2].data.text).begins_with("The game did not end"))
	var readme := PackedByteArray(files[LabBundle.README]).get_string_from_utf8()
	assert_true(readme.contains(String(m.what)), "the README opens with why")
	assert_true(String(m.replay.note).contains("stall guard of 30 steps"), String(m.replay.note))
	var results = JSON.parse_string(FileAccess.get_file_as_string(_stall_out.path_join("results.json")))
	assert_eq(String(results.records.filter), "stalls")
	assert_eq(int(results.records.bundles), 1)


func test_a_stalled_game_replays_to_the_same_stall() -> void:
	var zip := _stall_zip()
	if zip == "":
		fail_test("no bundle")
		return
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(["--replay-bundle", zip, "--quiet"])), 0, str(lab.last_error))
	var verdict: Dictionary = lab.last_replay
	assert_true(bool(verdict.reproduced), str(verdict))
	assert_eq(String(verdict.now.outcome), "stalled")
	assert_eq(String(verdict.now.stall), LabBundle.STALL_STEPS)


# ------------------------------------------------------------- a match --

func test_a_match_s_duel_is_bundled_and_replayed_as_that_duel_of_its_match() -> void:
	var out := _scratch("match")
	var lab = _lab()
	var code: int = lab._main(PackedStringArray(DUEL + QUIET + ["--games", "1", "--seed", "8",
		"--best-of", "3", "--record", "all", "--bundle", "--out", out]))
	assert_eq(code, 0, str(lab.last_error))
	var second := ""
	var dir := DirAccess.open(out.path_join("records"))
	if dir != null:
		for file_name in dir.get_files():
			if file_name.begins_with("pair0_seed8_duel2_") and file_name.ends_with(".zip"):
				second = out.path_join("records").path_join(file_name)
	assert_ne(second, "", "the match's second duel has its bundle")
	if second == "":
		return
	var m := _manifest(LabBundle.read(ProjectSettings.globalize_path(second)).get("files", {}))
	assert_eq(int(m.game.duel), 2)
	assert_eq(int(m.settings.best_of), 3)
	assert_true(bool(m.checked.same_log), "duel 2 of the match played again is duel 2: " + str(m.checked))
	assert_true(String(m.replay.note).contains("duel 2 of its match"), String(m.replay.note))
	assert_true(String(m.replay.plain_text).contains("--best-of 3"), String(m.replay.plain_text))
	# Through a wrapper that always adds its own switches, as lab.sh does.
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--replay-bundle", second, "--quiet", "--procs", "1",
		"--jobs", "4", "--no-elo"])), 0, str(again.last_error) + str(again.last_replay))
	assert_true(bool(again.last_replay.get("reproduced", false)))


# ---------------------------------------------------- a game in play --

func test_a_resume_bundles_the_game_that_was_in_play_before_playing_it() -> void:
	var out := _scratch("in_play")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var id := "c1218o-olab-run"
	var run := {"tool": "deck_lab", "version": LabConsole.version(), "run_id": id,
		"argv": DUEL + QUIET + ["--games", "2", "--seed", "5", "--bundle", "--out", out],
		"rules": RulesOptions.DEFAULT_PRESET, "mulligan": true, "exit": null, "out": out}
	var record := {"a_won": true, "a_on_play": true, "turns": 9, "stalled": false, "drawn": false}
	var file := FileAccess.open(out.path_join("run.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(run, "  ") + "\n")
	file.close()
	file = FileAccess.open(out.path_join("checkpoint.jsonl"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"arm": -1, "pair": 0, "seed": 5, "run": id, "record": record}) + "\n"
		+ JSON.stringify({"arm": -1, "pair": 0, "seed": 6, "run": id, "start": true}) + "\n")
	file.close()
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(["--resume", out])), 0, str(lab.last_error))
	var zip := out.path_join("records").path_join("pair0_seed6_in_play.zip")
	assert_true(FileAccess.file_exists(zip), "the game in play has its bundle")
	var read := LabBundle.read(ProjectSettings.globalize_path(zip))
	var m := _manifest(read.get("files", {}))
	assert_eq(String(m.get("outcome", "")), "in_play")
	assert_true(String(m.get("what", "")).contains("in play when its run stopped"), String(m.get("what", "")))
	assert_false(bool(m.get("has_log", true)), "no log: the game never ended")
	assert_false(bool(m.checked.replayed), "not played again by the run that names it")
	assert_eq(int(m.game.seed), 6)
	assert_false(bool(m.game.a_on_play))
	# Played again by --replay-bundle, it ends: not the bundle's "in play".
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--replay-bundle", zip, "--quiet"])), again.EXIT_NOT_REPRODUCED)
	var report := "\n".join(again.replay_report(again.last_replay))
	assert_true(report.contains("in play when its run stopped, and it holds no log"), report)


func test_a_slice_no_worker_could_finish_bundles_its_last_game() -> void:
	var lab = _lab()
	var out := _scratch("abandoned")
	lab._bundling = true
	lab._duel_opts = {"record_dir": ProjectSettings.globalize_path(out.path_join("records")),
		"rules": RulesOptions.DEFAULT_PRESET, "rule_overrides": {}, "lives": [20, 20], "ante": 0,
		"names": ["SeatZero", "SeatOne"], "mulligan": true, "best_of": 0, "sideboard": false,
		"format": ""}
	var deck := DeckList.load_file("res://decks/big_green.deck")
	for seed in [40, 41, 42]:
		lab._tasks.append({"pair": 0, "seed": seed, "a_on_play": seed % 2 == 0,
			"deck_a": deck.cards, "deck_b": deck.cards, "sb_a": [], "sb_b": [],
			"profile_a": "wizard", "profile_b": "wizard", "name_a": "Big Green", "name_b": "Big Green"})
	lab._bundle_abandoned({"lo": 0, "hi": 3, "attempts": 3}, 1)
	var zip := out.path_join("records").path_join("pair0_seed41_in_play.zip")
	assert_true(FileAccess.file_exists(zip), "the last heartbeat's game")
	var m := _manifest(LabBundle.read(ProjectSettings.globalize_path(zip)).get("files", {}))
	assert_true(String(m.get("what", "")).contains("died 3 times"), String(m.get("what", "")))


# --------------------------------------------------- untrusted bundles --

func test_a_bundle_that_is_not_there_or_not_a_bundle_is_refused() -> void:
	_refused("user://no_such_bundle_c1218o.zip", "there is no bundle at")
	var not_zip := _scratch_zip("not_zip")
	var file := FileAccess.open(not_zip, FileAccess.WRITE)
	file.store_string("PK this is no zip at all, only words")
	file.close()
	_refused(not_zip, "is not a whole zip")
	var no_manifest := _scratch_zip("no_manifest")
	var zip := ZIPPacker.new()
	zip.open(ProjectSettings.globalize_path(no_manifest))
	zip.start_file("notes.txt")
	zip.write_file("hello".to_utf8_buffer())
	zip.close_file()
	zip.close()
	_refused(no_manifest, "holds no bundle.json")
	var empty_folder := _scratch("empty_folder")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(empty_folder))
	_refused(empty_folder, "holds no bundle.json")


func test_a_zip_that_lies_about_a_member_s_size_or_holds_one_twice_is_refused() -> void:
	var path := _scratch_zip("big")
	var zip := ZIPPacker.new()
	zip.open(ProjectSettings.globalize_path(path))
	for member in [LabBundle.MANIFEST, LabBundle.LOG]:
		zip.start_file(member)
		zip.write_file("{}".to_utf8_buffer())
		zip.close_file()
	zip.close()
	# The central directory's "unpacks to" of game.log, made 2 GiB: a reader
	# would allocate it. The walk refuses before any reader opens the file.
	var bytes := FileAccess.get_file_as_bytes(path)
	var at := bytes.size() - 22
	while at > 0 and bytes.decode_u32(at) != 0x06054b50:
		at -= 1
	var entry := bytes.decode_u32(at + 16)
	var patched := false
	while entry < at and bytes.decode_u32(entry) == 0x02014b50:
		var name_length := bytes.decode_u16(entry + 28)
		var name := bytes.slice(entry + 46, entry + 46 + name_length).get_string_from_utf8()
		if name == LabBundle.LOG:
			bytes.encode_u32(entry + 24, 0x7FFFFFFF)
			patched = true
		entry += 46 + name_length + bytes.decode_u16(entry + 30) + bytes.decode_u16(entry + 32)
	assert_true(patched, "the entry was found")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	assert_true(String(LabBundle.zip_sizes(ProjectSettings.globalize_path(path)).get("error", "")).contains("game.log is larger"),
		str(LabBundle.zip_sizes(ProjectSettings.globalize_path(path))))
	_refused(path, "game.log is larger than a bundle may hold")
	var twice := _scratch_zip("twice")
	zip = ZIPPacker.new()
	zip.open(ProjectSettings.globalize_path(twice))
	for n in 2:
		zip.start_file(LabBundle.MANIFEST)
		zip.write_file("{}".to_utf8_buffer())
		zip.close_file()
	zip.close()
	_refused(twice, "holds bundle.json twice")


func test_a_bundle_json_that_is_wrong_is_refused_by_what_is_wrong() -> void:
	var files := _stall_files()
	var good := _manifest(files)
	if good.is_empty():
		return
	_refused(_folder(files, "{not json"), "is not JSON")
	var cases := [
		["format", "something else", "is not a Deck Lab bundle's"],
		["format_version", 99, "made by a newer Deck Lab"],
	]
	for case in cases:
		var m: Dictionary = good.duplicate(true)
		m[case[0]] = case[1]
		_refused(_folder(files, m), case[2])
	var seed: Dictionary = good.duplicate(true)
	seed.game.seed = -4
	_refused(_folder(files, seed), "game.seed is not a seed")
	var lives: Dictionary = good.duplicate(true)
	lives.settings.lives = [20, "x"]
	_refused(_folder(files, lives), "settings.lives")
	var pilot: Dictionary = good.duplicate(true)
	pilot.pilots.a.spec = "wizard:no_such_knob=on"
	_refused(_folder(files, pilot), "its settings are not ones this Lab plays")
	var rule: Dictionary = good.duplicate(true)
	rule.settings.rule_overrides = {"no_such_fork": true}
	_refused(_folder(files, rule), "unknown rules fork")
	var pack: Dictionary = good.duplicate(true)
	pack.made_by.packs = [{"id": "pack-99", "name": "", "content": ""}]
	_refused(_folder(files, pack), "it was played with pack-99")
	var path_pack: Dictionary = good.duplicate(true)
	path_pack.made_by.packs = [{"id": "../../etc", "name": ""}]
	_refused(_folder(files, path_pack), "not a pack id")


func test_a_deck_this_game_cannot_play_refuses_the_replay() -> void:
	var files := _stall_files()
	if files.is_empty():
		return
	var bad := files.duplicate()
	bad[LabBundle.DECK_B] = "name: Strange\n4 No Such Card Anywhere\n56 Forest\n".to_utf8_buffer()
	_refused(_folder(bad), "deck_b.deck does not load here")
	var missing := files.duplicate()
	missing.erase(LabBundle.DECK_A)
	_refused(_folder(missing), "holds no deck_a.deck")


func test_a_bundle_s_sources_are_compared_only_inside_the_project() -> void:
	var lab = _lab()
	var changed: PackedStringArray = lab.bundle_sources_changed({
		"res://engine/mtg_game.gd": "not its md5",
		"/etc/passwd": "x", "res://../../outside.gd": "x", "user://anything.gd": "x"})
	assert_eq(Array(changed), ["res://engine/mtg_game.gd"], "a project script only")

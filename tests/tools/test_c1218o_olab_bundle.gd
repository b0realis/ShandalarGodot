extends GutTest
## THE REPORT BUNDLE (campaign 2026-12-18, builder-073): `--bundle` writes a
## .zip beside each game log `--record` keeps — the log, both decks' exact
## lists, every setting, both pilots, the versions and packs, the outcome
## and where the game stood, its MPN record and a README — and
## `--replay-bundle PATH` plays it again and says whether it went the same
## way. Pinned here: the switches and their help; the deck text's round
## trip; one real two-game run's bundles, member by member; the replay of a
## bundle, from the zip and from an unzipped folder, on the same setup and
## on a bundle that says it was made by another version or whose log was
## changed; the MPN headers against the game's own; the copy of
## AiPlayer.play_out. tests/tools/test_c1218o_olab_bundle_trust.gd has the
## stalls, the crash bundles and the untrusted bundles.

const LabBundle := preload("res://DeckLab/lab_bundle.gd")

const DUEL := ["--deck-a", "big_green.deck", "--deck-b", "white_knights.deck"]
const QUIET := ["--procs", "1", "--jobs", "1", "--quiet", "--no-elo", "--no-svg"]

## The one run every test below reads: two games, every game recorded and
## bundled. Made once (before_all), removed once (after_all).
var _run_out := ""
var _run_code := -1
var _run_error := {}
var _made: Array[String] = []


func before_all() -> void:
	_run_out = "user://c1218o_olab_bundle_%d" % Time.get_ticks_usec()
	var lab = load("res://DeckLab/simulate.gd").new()
	_run_code = lab._main(PackedStringArray(DUEL + QUIET + ["--games", "2", "--seed", "5",
		"--record", "all", "--bundle", "--out", _run_out]))
	_run_error = lab.last_error
	lab.free()


func after_all() -> void:
	_remove_tree(ProjectSettings.globalize_path(_run_out))


func after_each() -> void:
	for path in _made:
		_remove_tree(ProjectSettings.globalize_path(path))
	_made.clear()


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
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
	var path := "user://c1218o_olab_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()]
	_made.append(path)
	return path


func _records() -> String:
	return _run_out.path_join("records")


func _names(ending: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(_records())
	if dir == null:
		return out
	for file_name in dir.get_files():
		if file_name.ends_with(ending):
			out.append(file_name)
	out.sort()
	return out


func _bundle(index: int) -> Dictionary:
	var zips := _names(".zip")
	assert_gt(zips.size(), index, "a bundle to read: " + str(zips))
	if zips.size() <= index:
		return {}
	var read := LabBundle.read(ProjectSettings.globalize_path(_records().path_join(zips[index])))
	assert_false(read.has("error"), str(read.get("error", "")))
	return read.get("files", {})


func _manifest(files: Dictionary) -> Dictionary:
	if not files.has(LabBundle.MANIFEST):
		return {}
	var parsed = JSON.parse_string(PackedByteArray(files[LabBundle.MANIFEST]).get_string_from_utf8())
	assert_true(parsed is Dictionary, "bundle.json is an object")
	return parsed if parsed is Dictionary else {}


func _text(files: Dictionary, member: String) -> String:
	assert_true(files.has(member), "the bundle holds " + member)
	return PackedByteArray(files.get(member, PackedByteArray())).get_string_from_utf8()


## The bundle's members into a folder, as somebody who unzipped it has them.
func _unzipped(files: Dictionary) -> String:
	var folder := _scratch("unzipped")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for member in files:
		var file := FileAccess.open(folder.path_join(String(member)), FileAccess.WRITE)
		file.store_buffer(files[member])
		file.close()
	return folder


func _put(folder: String, member: String, text: String) -> void:
	var file := FileAccess.open(folder.path_join(member), FileAccess.WRITE)
	file.store_string(text)
	file.close()


# ---------------------------------------------------------- the switches --

func test_the_switches_are_the_parsers_own_and_documented() -> void:
	var lab = _lab()
	assert_true(lab.TOGGLE_HINTS.has("--bundle"))
	assert_true(lab.FLAG_HINTS.has("--replay-bundle"))
	var help := String(lab.HELP)
	assert_true(help.contains("--bundle            With --record"), "the switch has its paragraph")
	assert_true(help.contains("--replay-bundle PATH"))
	assert_true(help.contains("\n  5  --replay-bundle"), "--help lists exit 5")
	var alone: Dictionary = lab._parse_args(PackedStringArray(DUEL + ["--bundle"]))
	assert_true(bool(alone.bundle))
	assert_eq(alone.record, "stalls", "--bundle alone records the stalls")
	var with_filter: Dictionary = lab._parse_args(PackedStringArray(DUEL + ["--record", "losses", "--bundle"]))
	assert_eq(with_filter.record, "losses", "a filter stays the filter")
	var plain: Dictionary = lab._parse_args(PackedStringArray(DUEL + ["--record", "all"]))
	assert_false(bool(plain.bundle), "--record is what it was: logs, no bundles")
	var refused = _lab()
	assert_eq(refused._main(PackedStringArray(["--replay-bundle", "x.zip", "--games", "3"])), 2)
	assert_eq(String(refused.last_error.get("flag", "")), "--replay-bundle", str(refused.last_error))
	assert_true(String(refused.last_error.message).contains("only --out DIR"), str(refused.last_error))


func test_a_deck_is_written_so_it_reads_back_in_the_same_order() -> void:
	var cards := ["Forest", "Forest", "Grizzly Bears", "Forest", "Llanowar Elves", "Llanowar Elves"]
	var side := ["Giant Growth", "Giant Growth", "Forest"]
	var text := LabBundle.deck_text("Odd, \"Green\"\nDeck", cards, side, ["pack-3"])
	assert_true(text.contains("# requires-pack: pack-3"), text)
	var deck := DeckList.from_text(text, LabBundle.DECK_A)
	assert_eq(deck.errors.size(), 0, str(deck.errors))
	assert_eq(Array(deck.cards), cards, "the exact order: the same library from the same shuffle")
	assert_eq(Array(deck.sideboard), side)
	assert_eq(deck.deck_name, "Odd, \"Green\" Deck", "one line")


# ------------------------------------------------------------- the run --

func test_a_bundled_run_writes_a_zip_beside_each_log() -> void:
	assert_eq(_run_code, 0, str(_run_error))
	var logs := _names(".log")
	var zips := _names(".zip")
	assert_eq(logs.size(), 2, "two games, two logs: " + str(logs))
	assert_eq(zips.size(), 2, "and a bundle beside each: " + str(zips))
	for i in mini(logs.size(), zips.size()):
		assert_eq(zips[i].get_basename(), logs[i].get_basename(), "named as its log")
	var results = JSON.parse_string(FileAccess.get_file_as_string(_run_out.path_join("results.json")))
	assert_eq(int(results.get("records", {}).get("written", -1)), 2)
	assert_eq(int(results.get("records", {}).get("bundles", -1)), 2, "results.json counts the bundles")
	assert_eq(_names(".part").size(), 0, "no half-written bundle left")


func test_a_bundle_holds_the_game_and_says_how_to_replay_it() -> void:
	var files := _bundle(0)
	var m := _manifest(files)
	for member in [LabBundle.MANIFEST, LabBundle.README, LabBundle.DECK_A, LabBundle.DECK_B,
			LabBundle.LOG, LabBundle.MPN]:
		assert_true(files.has(member), "the bundle holds " + member)
	assert_eq(String(m.get("format", "")), LabBundle.FORMAT)
	assert_eq(int(m.get("format_version", 0)), LabBundle.FORMAT_VERSION)
	assert_eq(int(m.game.seed), 5, "the first game's seed")
	assert_true(bool(m.game.a_on_play), "game 0: deck A on the play")
	assert_eq(String(m.decks.a.name), "Big Green")
	assert_eq(String(m.decks.b.name), "White Knights")
	assert_eq(String(m.decks.a.from), "big_green.deck", "the file's name, never its folder")
	assert_eq(String(m.pilots.a.spec), "wizard")
	assert_true((m.pilots.a.knobs as Dictionary).size() > 10, "every knob of the pilot")
	assert_true(m.pilots.a.knobs.has("mistake_chance"))
	assert_eq(String(m.settings.rules), RulesOptions.DEFAULT_PRESET)
	for fork in RulesOptions.FORKS:
		assert_true(m.settings.forks.has(String(fork.key)), "every fork's value: " + String(fork.key))
	assert_eq(Array(m.settings.lives).map(func(life: Variant) -> int: return int(life)), [20, 20])
	assert_eq(String(m.made_by.version), LabConsole.version())
	assert_eq(String(m.made_by.git), LabConsole.git_sha())
	assert_ne(String(m.made_by.godot), "", "the Godot version")
	assert_eq(Array(m.made_by.packs), [], "the base cards alone")
	assert_true((m.made_by.sources as Dictionary).size() > 50, "the scripts the run compiled")
	assert_true(String(m.outcome) in ["a_won", "a_lost", "drawn"], String(m.outcome))
	assert_true(String(m.what).contains("Big Green (deck A)") or String(m.outcome) == "drawn", String(m.what))
	assert_true(bool(m.checked.replayed) and bool(m.checked.same_log),
		"played once more when it was made, the same log: " + str(m.checked))
	var stood: Dictionary = m.get("stood", {})
	for key in ["turn", "step", "active", "priority", "seats", "stack", "last_lines"]:
		assert_true(stood.has(key), "where it stood: " + key)
	assert_eq((stood.get("seats", []) as Array).size(), 2)
	assert_true((stood.get("last_lines", []) as Array).size() > 0)
	for word in m.run_argv:
		assert_false(String(word).contains("/"), "the run's line carries no folder: " + String(word))
	# The log is the run's own file, byte for byte; every member's hash.
	var log_name := _names(".log")[0]
	assert_eq(_text(files, LabBundle.LOG),
		FileAccess.get_file_as_string(_records().path_join(log_name)), "the --record file itself")
	assert_eq(int(m.game.log_lines), LabBundle.log_parts(_text(files, LabBundle.LOG)).lines.size())
	for member in m.files:
		assert_eq(String(m.files[member]), LabBundle.sha256(files[member]), "hash of " + String(member))
	# The decks are the shipped lists, card for card.
	var shipped := DeckList.load_file("res://decks/big_green.deck")
	var written := DeckList.from_text(_text(files, LabBundle.DECK_A), LabBundle.DECK_A)
	assert_eq(Array(written.cards), Array(shipped.cards))
	assert_eq(Array(written.sideboard), Array(shipped.sideboard))
	# How to play it again.
	assert_eq(Array(m.replay.command), ["DeckLab/deck_lab.sh", "--replay-bundle", _names(".zip")[0]])
	var plain := String(m.replay.plain_text)
	assert_true(plain.begins_with("DeckLab/deck_lab.sh --deck-a BUNDLE_DIR/deck_a.deck --deck-b BUNDLE_DIR/deck_b.deck"), plain)
	assert_true(plain.contains("--seed 5 --games 1") and plain.contains("--rules modern_mana_burn"), plain)
	assert_true(plain.contains("--packs none"), plain)
	var readme := _text(files, LabBundle.README)
	assert_true(readme.contains("DeckLab/deck_lab.sh --replay-bundle PATH/" + _names(".zip")[0]), readme)
	assert_true(readme.contains(plain), "the plain line in the README")
	assert_true(readme.contains("Shandalar " + LabConsole.version()), readme)


func test_a_second_game_on_the_draw_seats_its_plain_line_by_who_played_first() -> void:
	var m := _manifest(_bundle(1))
	assert_false(bool(m.game.a_on_play), "game 1: deck A on the draw")
	assert_eq(int(m.game.seed), 6)
	var plain := String(m.replay.plain_text)
	assert_true(plain.begins_with("DeckLab/deck_lab.sh --deck-a BUNDLE_DIR/deck_b.deck --deck-b BUNDLE_DIR/deck_a.deck"),
		"the deck on the play is deck A of the line: " + plain)
	assert_true(plain.contains("--seed 6 --games 1"), plain)


func test_the_mpn_record_is_the_game_s_public_record() -> void:
	var files := _bundle(0)
	var parsed := MpnCodec.parse(_text(files, LabBundle.MPN))
	assert_eq(String(parsed.get("error", "?")), "", "a record the game's own reader opens")
	assert_true(bool(parsed.get("finished", false)), "a finished game ends with its result")
	var headers: Dictionary = parsed.get("headers", {})
	assert_eq(String(headers.get("Mode", "")), "deck-lab")
	assert_eq(String(headers.get("Player.P1", "")), "SeatZero")


func test_the_mpn_headers_are_the_ones_a_duel_records() -> void:
	var deck := DeckList.load_file("res://decks/big_green.deck")
	var game := MtgGame.new()
	game.setup(deck.cards, deck.cards, "SeatZero", "SeatOne", 20, 20, 3)
	var ours := LabBundle.mpn_headers(game, "a key", 1, "")
	var theirs := MpnArchive.metadata(game, "local")
	var ours_keys := ours.keys()
	var theirs_keys := theirs.keys()
	ours_keys.sort()
	theirs_keys.sort()
	assert_eq(ours_keys, theirs_keys, "the same headers as game/records/mpn_archive.gd writes")
	assert_eq(ours.RulesOptions, theirs.RulesOptions)
	assert_eq(ours.CardPool, theirs.CardPool)


func test_the_copy_of_play_out_is_the_engine_s_loop() -> void:
	# LabBundle.play_out asks the seats in AiPlayer.play_out's order, under
	# its guard; a change there must come here too.
	var source := FileAccess.get_file_as_string("res://engine/ai/ai_player.gd")
	assert_true(source.contains("max_steps := %d) -> bool:" % LabBundle.MAX_STEPS), "the same guard")
	assert_true(source.contains("if ai0.act(game) == \"\" and ai1.act(game) == \"\" and not game.game_over:"),
		"the same order")


# ----------------------------------------------------------- the replay --

func test_a_bundle_replays_the_same_game() -> void:
	var zips := _names(".zip")
	assert_eq(zips.size(), 2)
	if zips.is_empty():
		return
	var lab = _lab()
	var out := _scratch("replay_out")
	var code: int = lab._main(PackedStringArray(["--replay-bundle", _records().path_join(zips[1]),
		"--out", out, "--quiet"]))
	assert_eq(code, 0, str(lab.last_error) + str(lab.last_replay))
	var verdict: Dictionary = lab.last_replay
	assert_true(bool(verdict.get("reproduced", false)), str(verdict))
	assert_true(bool(verdict.get("comparable", false)), str(verdict.get("differences")))
	assert_eq(verdict.was.outcome, verdict.now.outcome)
	assert_eq(int(verdict.was.log_lines), int(verdict.now.log_lines))
	var report := "\n".join(lab.replay_report(verdict))
	assert_true(report.contains("REPRODUCED: the same result, and the same log line for line."), report)
	assert_true(report.contains("the same version, scripts, card packs and rules"), report)
	var written = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("replay.json")))
	assert_true(written is Dictionary and bool(written.get("reproduced", false)), "replay.json")
	var files := _bundle(1)
	assert_eq(FileAccess.get_file_as_string(out.path_join(LabBundle.LOG)).strip_edges(),
		"\n".join(LabBundle.log_parts(_text(files, LabBundle.LOG)).lines).strip_edges(),
		"the replay's own log is the bundle's, line for line")
	assert_eq(String(MpnCodec.parse(FileAccess.get_file_as_string(out.path_join(LabBundle.MPN))).get("error", "?")), "")


func test_a_bundle_from_another_version_says_so_and_a_changed_log_does_not_reproduce() -> void:
	var files := _bundle(0)
	var m := _manifest(files)
	if m.is_empty():
		return
	var folder := _unzipped(files)
	m.made_by.version = "0.0.1"
	_put(folder, LabBundle.MANIFEST, JSON.stringify(m, "  "))
	var lab = _lab()
	assert_eq(lab._main(PackedStringArray(["--replay-bundle", folder, "--quiet"])), 0,
		"an unzipped bundle plays too; the same game is still the same game: " + str(lab.last_error))
	assert_false(bool(lab.last_replay.get("comparable", true)))
	assert_true(" ".join(PackedStringArray(lab.last_replay.differences)).contains("made by Shandalar 0.0.1"),
		str(lab.last_replay.differences))
	# A log line changed after the bundle was made: another way, said where.
	var parts := LabBundle.log_parts(_text(files, LabBundle.LOG))
	var lines: PackedStringArray = parts.lines
	var header := PackedStringArray()
	for key in parts.header:
		header.append("# %s: %s" % [key, parts.header[key]])
	lines[2] = "something else happened"
	_put(folder, LabBundle.LOG, "\n".join(header) + "\n" + "\n".join(lines) + "\n")
	var again = _lab()
	assert_eq(again._main(PackedStringArray(["--replay-bundle", folder, "--quiet"])), again.EXIT_NOT_REPRODUCED)
	var verdict: Dictionary = again.last_replay
	assert_false(bool(verdict.get("reproduced", true)))
	assert_eq(int(verdict.first_difference.line), 3, str(verdict.first_difference))
	assert_eq(String(verdict.first_difference.bundle), "something else happened")
	assert_true(" ".join(PackedStringArray(verdict.differences)).contains("its files changed after it was made: game.log"),
		str(verdict.differences))
	var report := "\n".join(again.replay_report(verdict))
	assert_true(report.contains("NOT REPRODUCED") and report.contains("the logs part at line 3"), report)

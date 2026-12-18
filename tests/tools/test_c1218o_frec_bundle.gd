extends GutTest
## THE REPORT BUNDLE'S EDGES (the bug-fix campaign 2026-12-18):
##  - hrec-2: the MPN record of a game long enough to reach MPN's 100,000
##    events stops early enough that the comment saying it was cut short
##    and its `close` still fit — a record Past Games opens — and a game
##    that ends right at that edge keeps its result.
##  - hrec-3: an unzipped bundle (a folder) is read without following a
##    symbolic link: a member that is a link is refused by name, whatever
##    it points at, and nothing of what it points at is read or quoted; a
##    member that is not a file (a FIFO) is refused without waiting on it;
##    and a deck that does not load is refused by its line numbers, never
##    by quoting its lines.

const LabBundle := preload("res://DeckLab/lab_bundle.gd")
const SECRET := "SECRET-LINE outside the bundle"

var _made: Array[String] = []


func after_each() -> void:
	for path in _made:
		_remove_tree(path)
	_made.clear()


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		_remove_tree(absolute.path_join(sub))
	# A link, a FIFO and a file alike: the name goes, never what it names.
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(absolute)


func _scratch(kind: String) -> String:
	var path := ProjectSettings.globalize_path("user://c1218o_frec_bundle_%s_%d_%d" % [kind, Time.get_ticks_usec(), _made.size()])
	_made.append(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# ------------------------------------------------- hrec-2: the record --

func _watch() -> LabBundle.Watch:
	var deck := DeckList.load_file("res://decks/big_green.deck")
	var game := MtgGame.new()
	game.setup(deck.cards, deck.cards, "SeatZero", "SeatOne", 20, 20, 3)
	var watch := LabBundle.Watch.new(game, LabBundle.mpn_headers(game, "frec", 1, ""))
	assert_eq(watch.serial, 1, "the opening state is event 1")
	return watch


## Fed one comment at a time until the watch stops or [param serial] is
## reached.
func _feed(watch: LabBundle.Watch, serial: int) -> void:
	while watch.stopped == "" and watch.serial < serial:
		watch.recorder.recorded.emit("comment", {"text": "a move"})


func test_a_record_at_the_event_limit_still_closes_within_it() -> void:
	var watch := _watch()
	_feed(watch, MpnCodec.MAX_RECORDS + 10)
	assert_ne(watch.stopped, "", "the record stopped")
	assert_eq(watch.serial, MpnCodec.MAX_RECORDS - 2, "two events kept for the comment and the close")
	watch.finish(false, "The game did not end.")
	assert_eq(watch.serial, MpnCodec.MAX_RECORDS)
	var bytes := watch.text().to_utf8_buffer()
	var read := MpnCodec.parse_bytes(bytes)
	assert_eq(String(read.error), "", "Past Games opens it")
	var records: Array = read.records
	assert_eq(records.size(), MpnCodec.MAX_RECORDS)
	if records.size() >= 2:
		assert_eq(String(records[-2].kind), "comment")
		assert_string_contains(String(records[-2].data.text), "The record is cut short")
		assert_eq(String(records[-1].kind), "close")
	var strict := MpnValidator.validate_bytes(bytes)
	assert_true(bool(strict.ok), MpnValidator.describe(strict))


func test_a_game_that_ends_at_the_edge_keeps_its_result_or_says_it_was_cut() -> void:
	# Its result is the last event the record has room for: kept whole.
	var whole := _watch()
	_feed(whole, MpnCodec.MAX_RECORDS - 3)
	whole.recorder.recorded.emit("result", {"result": "1-0"})
	whole.finish(true, "")
	var read := MpnCodec.parse_bytes(whole.text().to_utf8_buffer())
	assert_eq(String(read.error), "")
	assert_true(bool(read.finished), "the result is kept")
	assert_eq((read.records as Array).size(), MpnCodec.MAX_RECORDS - 2)
	# One event later there is no room: no result is invented; the end says so.
	var late := _watch()
	_feed(late, MpnCodec.MAX_RECORDS - 2)
	late.recorder.recorded.emit("result", {"result": "1-0"})
	late.finish(true, "")
	read = MpnCodec.parse_bytes(late.text().to_utf8_buffer())
	assert_eq(String(read.error), "", "Past Games opens it")
	assert_false(bool(read.finished), "no result past the room")
	var records: Array = read.records
	assert_eq(records.size(), MpnCodec.MAX_RECORDS)
	if not records.is_empty():
		assert_eq(String(records[-1].kind), "close")


# ------------------------------------------------- hrec-3: the folder --

## A bundle folder that bundle.json says is a stalled game of two Big Green
## decks, played with a 30-step guard (so a replay that does play ends at
## once); its members regular files.
func _folder() -> String:
	var folder := _scratch("folder")
	var deck := DeckList.load_file("res://decks/big_green.deck")
	var manifest := {"format": LabBundle.FORMAT, "format_version": LabBundle.FORMAT_VERSION,
		"outcome": "stalled", "stall": LabBundle.STALL_STEPS,
		"game": {"seed": 5, "pair": 0, "arm": -1, "duel": 0, "a_on_play": true},
		"decks": {"a": {"name": "Big Green"}, "b": {"name": "Big Green"}},
		"pilots": {"a": {"spec": "wizard"}, "b": {"spec": "wizard"}},
		"settings": {"rules": RulesOptions.DEFAULT_PRESET, "rule_overrides": {}, "lives": [20, 20],
			"ante": 0, "names": ["SeatZero", "SeatOne"], "mulligan": true, "best_of": 0,
			"sideboard": false, "format": "", "max_steps": 30},
		"made_by": {"version": LabConsole.version(), "git": "", "godot": "", "packs": []}}
	_put(folder.path_join(LabBundle.MANIFEST), JSON.stringify(manifest, "  "))
	for member in [LabBundle.DECK_A, LabBundle.DECK_B]:
		_put(folder.path_join(member), LabBundle.deck_text("Big Green", deck.cards, deck.sideboard, []))
	return folder


## A file outside every bundle, holding [param text].
func _outside(text: String) -> String:
	var path := _scratch("outside").path_join("secret.txt")
	_put(path, text)
	return path


## [param member] of [param folder] made a symbolic link to [param target].
## False (and the test let be) where the platform makes none.
func _link(folder: String, member: String, target: String) -> bool:
	DirAccess.remove_absolute(folder.path_join(member))
	var dir := DirAccess.open(folder)
	if dir.create_link(target, folder.path_join(member)) != OK or not dir.is_link(member):
		pass_test("this platform makes no symbolic links")
		return false
	return true


## The replay of [param folder]: `[exit, the refusal's message]`.
func _replay(folder: String) -> Array:
	var lab = autofree(load("res://DeckLab/simulate.gd").new())
	var code: int = lab._main(PackedStringArray(["--replay-bundle", folder, "--quiet"]))
	return [code, String(lab.last_error.get("message", "")), String(lab.last_error.get("kind", ""))]


func test_a_bundle_folder_without_links_still_plays() -> void:
	var said := _replay(_folder())
	assert_ne(int(said[0]), 2, "a control: the folder itself is a bundle this Lab plays (%s)" % said[1])


func test_a_member_that_is_a_link_is_refused_and_nothing_of_its_target_is_read() -> void:
	var secret := _outside("%s ONE\n%s TWO\n" % [SECRET, SECRET])
	for member in [LabBundle.DECK_A, LabBundle.LOG]:
		var folder := _folder()
		if not _link(folder, member, secret):
			return
		var said := _replay(folder)
		assert_eq(int(said[0]), 2, "%s as a link: %s" % [member, said[1]])
		assert_eq(said[2], "bundle")
		assert_string_contains(said[1], member)
		assert_string_contains(said[1], "link")
		assert_false(said[1].contains("SECRET"), "nothing of the file it points at: " + said[1])


func test_a_manifest_that_is_a_link_is_refused_even_to_a_good_manifest() -> void:
	var good := _folder()
	var folder := _folder()
	if not _link(folder, LabBundle.MANIFEST, good.path_join(LabBundle.MANIFEST)):
		return
	var said := _replay(folder)
	assert_eq(int(said[0]), 2, said[1])
	assert_string_contains(said[1], "bundle.json")
	assert_string_contains(said[1], "link")
	# A link inside the folder is a link too.
	var inside := _folder()
	if not _link(inside, LabBundle.DECK_B, inside.path_join(LabBundle.DECK_A)):
		return
	said = _replay(inside)
	assert_eq(int(said[0]), 2, said[1])
	assert_string_contains(said[1], "deck_b.deck")


func test_a_member_that_is_not_a_file_is_refused_without_waiting() -> void:
	var folder := _folder()
	DirAccess.remove_absolute(folder.path_join(LabBundle.DECK_A))
	if OS.get_name() == "Windows" or OS.execute("mkfifo", [folder.path_join(LabBundle.DECK_A)]) != 0:
		pass_test("no FIFO here")
		return
	var started := Time.get_ticks_msec()
	var said := _replay(folder)
	assert_eq(int(said[0]), 2, said[1])
	assert_string_contains(said[1], "deck_a.deck")
	assert_lt(Time.get_ticks_msec() - started, 5000, "nothing waited on it")


func test_a_deck_that_does_not_load_is_refused_by_line_never_quoted() -> void:
	var folder := _folder()
	_put(folder.path_join(LabBundle.DECK_A), "name: Strange\n%s ONE\n%s TWO\n4 Forest\n" % [SECRET, SECRET])
	var said := _replay(folder)
	assert_eq(int(said[0]), 2, said[1])
	assert_string_contains(said[1], "deck_a.deck does not load here")
	assert_string_contains(said[1], "line 2")
	assert_false(said[1].contains("SECRET"), "its lines are not quoted: " + said[1])
	# A card this game does not have is still named: the README promises it.
	_put(folder.path_join(LabBundle.DECK_A), "name: Strange\n4 No Such Card Anywhere\n56 Forest\n")
	said = _replay(folder)
	assert_eq(int(said[0]), 2, said[1])
	assert_string_contains(said[1], "No Such Card Anywhere")

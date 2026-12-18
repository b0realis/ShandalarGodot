extends GutTest
## THE RECORD FILE (the bug-fix campaign of 2026-12-18, fprof): read once
## per window and kept (hprof-9 / hwhole-3), written compact and never past
## what is read back, so a full file never reads as damaged (hwhole-4); a
## file that did not read is said, and its set-aside copy too after the
## next duel, with one copy set aside, not one a duel (hprof-12); and the
## screens the book knows by path are where it looks (hwhole-1).

var _folder := ""
var _alice := ""
var _bob := ""


func before_each() -> void:
	_folder = "user://c1218o_fprof_file_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	_alice = String(PlayerProfiles.add("Alice", "U")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	DuelRecordBook.write_most = DuelRecordBook.WRITE_MOST
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	for name in DirAccess.get_files_at(_folder): DirAccess.remove_absolute(_folder.path_join(name))
	DirAccess.remove_absolute(_folder)


func _duel(id: String, result: String, deck := "White Knights") -> Dictionary:
	return {"id": id, "duel": {"kind": "battle", "them": "HAL 9000", "level": "Wizard", "deck": deck,
		"rules": "Modern", "result": result, "rec": "20261218T100000Z-%s.mpn" % MpnArchive.new_id(),
		"at": "2026-12-18T10:00:00Z"}}


func _set_aside_files() -> Array:
	return Array(DirAccess.get_files_at(_folder)).filter(func(name: String) -> bool: return ".bad" in name)


# --------------------------------------------------- hprof-9 / hwhole-3 --

func test_a_window_reads_the_record_file_once() -> void:
	for i in 6: PlayerProfiles.add("Tester %d" % i)
	for player in PlayerProfiles.all(): DuelRecordBook.count_all([_duel(String(player["id"]), "won")])
	DuelRecordBook.read_again()
	var before := DuelRecordBook.file_reads
	var host := Control.new()
	add_child_autofree(host)
	var window := PlayersWindow.open(host)
	assert_eq(DuelRecordBook.file_reads - before, 1, "one read for every row")
	window._fill()
	assert_eq(DuelRecordBook.file_reads - before, 1, "and none again while the file is as it was")
	var page := ProfileRecordScreen.open(host, _alice, _folder)
	assert_eq(DuelRecordBook.file_reads - before, 1, "the record page too")
	DuelRecordBook.count_all([_duel(_alice, "lost")])
	assert_eq(DuelRecordBook.file_reads - before, 1, "a duel's count writes what it holds, unread")
	assert_eq(DuelRecordBook.book_of(_alice)["total"], [1, 1, 0, 0])
	page.queue_free()
	window.queue_free()


func test_the_file_changed_outside_is_read_again() -> void:
	DuelRecordBook.count_all([_duel(_alice, "won")])
	DuelRecordBook.count_all([_duel(_alice, "won")])
	var file := FileAccess.open(DuelRecordBook.file, FileAccess.WRITE)
	file.store_string("garbage")
	file.close()
	assert_true(DuelRecordBook.damaged(), "seen at once")
	assert_eq(DuelRecordBook.total_of(_alice), [1, 0, 0, 0], "its .bak, one duel behind")


# ------------------------------------------------------------ hwhole-4 --

func test_the_file_is_written_compact() -> void:
	DuelRecordBook.count_all([_duel(_alice, "won")])
	var text := FileAccess.get_file_as_string(DuelRecordBook.file)
	assert_false(text.contains("\n\t"), "no indent")
	assert_eq((JSON.parse_string(text) as Dictionary).get("format"), DuelRecordBook.FORMAT)


func test_a_file_past_eight_megabytes_still_reads() -> void:
	var book := DuelRecordBook.blank()
	book["total"] = [3, 0, 0, 0]
	var data := {"format": DuelRecordBook.FORMAT, "version": DuelRecordBook.FORMAT_VERSION,
		"about": "x".repeat(9 * 1024 * 1024), "books": {_alice: book}}
	var file := FileAccess.open(DuelRecordBook.file, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	DuelRecordBook.read_again()
	assert_false(DuelRecordBook.damaged(), "read whole")
	assert_eq(DuelRecordBook.total_of(_alice), [3, 0, 0, 0])
	DuelRecordBook.count_all([_duel(_alice, "won")])
	assert_eq(DuelRecordBook.total_of(_alice), [4, 0, 0, 0])
	assert_eq(_set_aside_files(), [], "nothing set aside")


func test_a_full_file_drops_its_oldest_games_never_reads_damaged() -> void:
	DuelRecordBook.write_most = 40000
	var long_deck := "A deck with a very long name indeed, to fill the file quickly"
	for i in 120:
		DuelRecordBook.count_all([_duel(_alice, "won", long_deck), _duel(_bob, "lost", long_deck)])
	DuelRecordBook.read_again()
	var size := FileAccess.open(DuelRecordBook.file, FileAccess.READ).get_length()
	assert_lte(size, DuelRecordBook.write_most, "never written past the limit")
	assert_false(DuelRecordBook.damaged())
	assert_eq(_set_aside_files(), [], "no copy set aside")
	assert_eq(DuelRecordBook.total_of(_alice), [120, 0, 0, 0], "the counts are whole")
	assert_eq(DuelRecordBook.total_of(_bob), [0, 120, 0, 0])
	var games: Array = DuelRecordBook.book_of(_alice)["games"]
	assert_gt(games.size(), 0)
	assert_lt(games.size(), 120, "the oldest games went")


# ------------------------------------------------------------ hprof-12 --

func test_a_damaged_file_is_said_and_set_aside_once() -> void:
	assert_eq(DuelRecordBook.notice(), "", "nothing to say")
	var file := FileAccess.open(DuelRecordBook.file, FileAccess.WRITE)
	file.store_string("{ cut")
	file.close()
	assert_true(DuelRecordBook.damaged())
	assert_eq(DuelRecordBook.notice(), DuelRecordBook.DAMAGED_NOTE)
	DuelRecordBook.count_all([_duel(_alice, "won")])
	assert_false(DuelRecordBook.damaged(), "a fresh book")
	assert_eq(_set_aside_files(), ["duel_record.json.bad"])
	assert_eq(DuelRecordBook.notice(), DuelRecordBook.SET_ASIDE_NOTE % "duel_record.json.bad",
		"still said after the duel: the counts did not start over silently")
	for i in 3: DuelRecordBook.count_all([_duel(_alice, "lost")])
	assert_eq(_set_aside_files(), ["duel_record.json.bad"], "one set aside, not one a duel")
	assert_eq(DuelRecordBook.total_of(_alice), [1, 3, 0, 0])


# ------------------------------------------------------------ hwhole-1 --

func test_the_screens_the_book_knows_by_their_paths_are_where_it_looks() -> void:
	var expected := {"SgDuelView": DuelRecordBook.LAN_VIEW, "SgLobby": DuelRecordBook.LOBBY,
		"WorldDuels": DuelRecordBook.WORLD_DUELS, "GauntletScreen": DuelRecordBook.GAUNTLET,
		"MatchScreen": DuelRecordBook.MATCH}
	for global in expected:
		var script := load(String(expected[global])) as Script
		assert_not_null(script, String(expected[global]))
		if script != null: assert_eq(script.get_global_name(), StringName(global))
	assert_eq((load(ProfileRecordScreen.PAST_GAMES) as Script).get_global_name(), &"PastGamesScreen")

extends GutTest
## A WHOLE MATCH IN PAST GAMES' LIST (campaign 2026-12-17, mmatch): the
## owner asked "We can save a match as mpn?". Every duel is its own record;
## the games of one match share `Match` and carry `Game`. [method
## MpnMatch.group] gathers the archive's recordings into matches from each
## file's header lines and last lines only, fast enough for the 500
## recordings Past Games lists ([constant MpnArchive.KEEP_RECORDS]).

const PLAYER := {"life": 20, "hand": 7, "library": 33, "mana": {}, "counters": {}}   # MPN/0.3: a seat has its counters

var _folder := ""
var _minute := 0


func before_each() -> void:
	_folder = "user://c1217m_mmatch_group_" + MpnArchive.new_id()
	DirAccess.make_dir_recursive_absolute(_folder)
	_minute = 0


func after_each() -> void:
	_remove(_folder)


## A public record: its headers (`Game` left out when [param game] is
## null), an opening state, [param turns] more turns, then [param result]
## when given.
static func record_text(match_id: String, game: Variant, p1: String, p2: String, result := "",
		started := "2026-12-17T10:00:00Z", match_started := "", turns := 2) -> String:
	var headers := {"Notation": MpnCodec.VERSION, "Visibility": "public", "Coverage": MpnCodec.COVERAGE,
		"Started": started}
	if match_started != "":
		headers["MatchStarted"] = match_started
	headers["Match"] = match_id
	if game != null:
		headers["Game"] = game
	headers["Player.P1"] = p1
	headers["Player.P2"] = p2
	headers["RulesProfile"] = "Modern rules"
	headers["CardPool"] = ["2ed", "arn", "atq", "leg", "drk", "4ed"]
	var first := {"turn": 1, "step": "main1", "active": 0, "players": [PLAYER, PLAYER],
		"objects": [], "stack": [], "combat": {"attackers": [], "blocks": []}}
	var text := MpnCodec.header_text(headers) + MpnCodec.record_text(1, "state", first)
	var serial := 2
	for turn in range(2, turns + 2):
		text += MpnCodec.record_text(serial, "state", {"turn": turn, "active": turn % 2, "step": "main1"})
		serial += 1
	if result != "":
		text += MpnCodec.record_text(serial, "result", {"ended": "2026-12-17T11:00:00Z", "result": result})
	return text


## A recording named as the archive names its own, one minute after the
## last one this test wrote (so [method MpnArchive.files] lists it first).
func _recording(text: String) -> String:
	_minute += 1
	var path := _folder.path_join("20261217T%02d%02d00Z-%s.mpn" % [10 + _minute / 60, _minute % 60, MpnArchive.new_id()])
	_put(path, text.to_utf8_buffer())
	return path


static func _put(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


static func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _entry_of(entries: Array[Dictionary], path: String) -> Dictionary:
	for entry in entries:
		if (entry["paths"] as Array).has(path):
			return entry
	return {}


# ------------------------------------------------------------ grouping --

func test_a_folder_of_matches_lone_games_and_foreign_files_is_gathered_into_matches() -> void:
	var t0 := _recording(record_text("lone-1", 1, "Alice", "Carol", "1-0", "2026-12-17T10:01:00Z", "2026-12-17T10:01:00Z"))
	var m1 := _recording(record_text("m3", 1, "Alice", "Bob", "1-0", "2026-12-17T10:02:00Z", "2026-12-17T10:01:30Z"))
	var g1 := _recording(record_text("g-round", 1, "Alice", "Foe", "1/2-1/2", "2026-12-17T10:03:00Z", "2026-12-17T10:03:00Z"))
	var m2 := _recording(record_text("m3", 2, "Alice", "Bob", "0-1", "2026-12-17T10:04:00Z", "2026-12-17T10:01:30Z"))
	var g2 := _recording(record_text("g-round", 2, "Alice", "Foe", "1-0", "2026-12-17T10:05:00Z", "2026-12-17T10:03:00Z"))
	var m3 := _recording(record_text("m3", 3, "Alice", "Bob", "1-0", "2026-12-17T10:06:00Z", "2026-12-17T10:01:30Z"))
	var x1 := _recording(record_text("mx", 1, "Dan", "Eve", "0-1", "2026-12-17T10:07:00Z"))
	var x0 := _recording(record_text("mx", null, "Dan", "Eve", "1-0", "2026-12-17T10:08:00Z"))
	var lone := _recording(record_text("lone-2", 1, "Alice", "Bob", "", "2026-12-17T10:09:00Z", "2026-12-17T10:09:00Z"))
	var notes := _folder.path_join("notes.mpn")
	_put(notes, "hello\nworld\n".to_utf8_buffer())
	var broken := _folder.path_join("zz-broken.mpn")
	var junk := PackedByteArray([0x5B, 0x4D, 0x61, 0x74, 0x63, 0x68, 0x20, 0x22, 0xC3, 0x28, 0x22, 0x5D, 0x0A, 0xFF, 0xFE])
	_put(broken, junk)

	var paths := MpnArchive.files(_folder)
	assert_eq(paths.size(), 11)
	var entries := MpnMatch.group(paths)
	assert_eq(entries.size(), 7, "two lone games, three matches, two files of their own")
	var order: Array = []
	for entry in entries:
		order.append((entry["paths"] as Array)[0])
	assert_eq(order, [lone, x1, m1, g1, t0, broken, notes], "each where its newest recording stands")

	var best_of_3 := _entry_of(entries, m2)
	assert_eq(best_of_3["match"], "m3")
	assert_eq(best_of_3["paths"], [m1, m2, m3] as Array[String], "in the order they were played")
	assert_eq(best_of_3["games"], [1, 2, 3] as Array[int])
	assert_eq(best_of_3["players"], ["Alice", "Bob"])
	assert_eq(best_of_3["score"], [2, 1, 0])
	assert_eq(best_of_3["started"], "2026-12-17T10:01:30Z", "the match's own start")
	assert_eq(best_of_3["finished"], true)
	assert_eq(best_of_3["results"], ["1-0", "0-1", "1-0"] as Array[String])

	var gauntlet := _entry_of(entries, g1)
	assert_eq(gauntlet["match"], "g-round", "a Gauntlet round is a match")
	assert_eq(gauntlet["paths"], [g1, g2] as Array[String])
	assert_eq(gauntlet["score"], [1, 0, 1], "a draw counted apart")
	assert_eq(gauntlet["players"], ["Alice", "Foe"])

	var unnumbered := _entry_of(entries, x0)
	assert_eq(unnumbered["paths"], [x1, x0] as Array[String], "a game with no number after the numbered")
	assert_eq(unnumbered["games"], [1, 0] as Array[int], "its number unknown")
	assert_eq(unnumbered["score"], [1, 1, 0])
	assert_eq(unnumbered["started"], "2026-12-17T10:07:00Z", "no MatchStarted: the first game's Started")

	var first_lone := _entry_of(entries, t0)
	assert_eq(first_lone["match"], "", "a lone game")
	assert_eq(first_lone["games"], [1] as Array[int])
	assert_eq(first_lone["players"], ["Alice", "Carol"])
	assert_eq(first_lone["score"], [1, 0, 0])
	assert_eq(first_lone["finished"], true)

	var unfinished := _entry_of(entries, lone)
	assert_eq(unfinished["match"], "")
	assert_eq(unfinished["finished"], false, "no result yet")
	assert_eq(unfinished["score"], [0, 0, 0])
	assert_eq(unfinished["results"], [""] as Array[String])

	for foreign: String in [notes, broken]:
		var own := _entry_of(entries, foreign)
		assert_eq(own["paths"], [foreign] as Array[String], foreign.get_file() + " stands alone")
		assert_eq(own["match"], "")
		assert_eq(own["players"], ["", ""])
		assert_eq(own["games"], [0] as Array[int])
		assert_eq(own["finished"], false)
	assert_engine_error_count(0, "a damaged file is passed over without a word from the engine")


func test_a_match_of_one_recording_lists_like_a_lone_game() -> void:
	var only := _recording(record_text("m-left", 2, "Alice", "Bob", "0-1"))
	var entries := MpnMatch.group(MpnArchive.files(_folder))
	assert_eq(entries.size(), 1)
	assert_eq(entries[0]["match"], "")
	assert_eq(entries[0]["paths"], [only] as Array[String])
	assert_eq(entries[0]["games"], [2] as Array[int], "its number still told")
	assert_eq(entries[0]["score"], [0, 1, 0])


func test_a_winner_is_counted_by_name_when_the_seats_were_swapped() -> void:
	var first := _recording(record_text("sw", 1, "Alice", "Bob", "1-0"))
	var second := _recording(record_text("sw", 2, "Bob", "Alice", "1-0"))   # Bob in seat 1 won
	var third := _recording(record_text("sw", 3, "Alice", "Bob", "0-1"))
	var entries := MpnMatch.group(MpnArchive.files(_folder))
	assert_eq(entries.size(), 1)
	assert_eq(entries[0]["paths"], [first, second, third] as Array[String])
	assert_eq(entries[0]["score"], [1, 2, 0], "Alice 1, Bob 2")


func test_a_replayed_game_number_keeps_both_recordings_in_time_order() -> void:
	# A match saved and loaded again may record its game 2 twice: the
	# first stopped, the second played out.
	var one := _recording(record_text("again", 1, "Alice", "Bob", "1-0", "2026-12-17T10:00:00Z"))
	var stopped := _recording(record_text("again", 2, "Alice", "Bob", "", "2026-12-17T10:10:00Z"))
	var played := _recording(record_text("again", 2, "Alice", "Bob", "1-0", "2026-12-17T10:20:00Z"))
	var entries := MpnMatch.group(MpnArchive.files(_folder))
	assert_eq(entries[0]["paths"], [one, stopped, played] as Array[String])
	assert_eq(entries[0]["finished"], false, "one of them has no result")
	assert_eq(entries[0]["score"], [2, 0, 0])


func test_only_the_first_and_last_lines_are_read() -> void:
	# A body that does not parse still lists by its headers: the list never
	# parses a record whole (opening it does, and says what is wrong).
	var text := record_text("body", 1, "Alice", "Bob", "1-0")
	text = text.replace("\n2 state ", "\n2 state {not json\n")
	var path := _recording(text)
	assert_ne(MpnArchive.read(path).error, "", "the record itself is damaged")
	var row := MpnMatch.peek(path)
	assert_eq(row["match"], "body")
	assert_eq(row["players"], ["Alice", "Bob"])
	assert_eq(row["result"], "1-0")


func test_a_result_is_found_behind_comments_and_a_close_without_one_is_unfinished() -> void:
	var text := record_text("tail", 1, "Alice", "Bob", "0-1", "2026-12-17T10:00:00Z", "", 3)
	text += MpnCodec.record_text(6, "comment", {"text": "x".repeat(6000)})
	text += MpnCodec.record_text(7, "comment", {"text": "good game"})
	text += MpnCodec.record_text(8, "close", {"reason": "recording-stopped"})
	assert_eq(MpnCodec.parse(text).error, "", "a valid record")
	assert_eq(MpnMatch.peek(_recording(text))["result"], "0-1", "past a comment longer than the first window")
	var stopped := record_text("tail2", 1, "Alice", "Bob", "") + MpnCodec.record_text(4, "close", {"reason": "recording-stopped"})
	assert_eq(MpnMatch.peek(_recording(stopped))["result"], "")
	var crlf := record_text("tail3", 1, "Alice", "Bob", "1/2-1/2").replace("\n", "\r\n")
	assert_eq(MpnMatch.peek(_recording(crlf))["result"], "1/2-1/2", "CRLF lines")
	var no_newline := record_text("tail4", 1, "Alice", "Bob", "1-0").trim_suffix("\n")
	assert_eq(MpnMatch.peek(_recording(no_newline))["result"], "1-0", "no line break at the end")
	var odd := record_text("tail5", 1, "Alice", "Bob", "").trim_suffix("\n") + "\n5 result {\"result\":\"2-0\"}\n"
	assert_eq(MpnMatch.peek(_recording(odd))["result"], "", "only the three results MPN knows")


func test_long_headers_and_odd_values_are_read_safely() -> void:
	var headers := {"Notation": MpnCodec.VERSION, "Visibility": "public", "Coverage": MpnCodec.COVERAGE,
		"Comments": ["y".repeat(8000)], "Started": "2026-12-17T10:00:00Z", "Match": "long",
		"Game": 2.0, "Player.P1": "Al\nice\u202e", "Player.P2": 7}
	var first := {"turn": 1, "step": "main1", "active": 0, "players": [PLAYER, PLAYER],
		"objects": [], "stack": [], "combat": {"attackers": [], "blocks": []}}
	var row := MpnMatch.peek(_recording(MpnCodec.header_text(headers) + MpnCodec.record_text(1, "state", first)))
	assert_eq(row["match"], "long", "headers past the first window")
	assert_eq(row["game"], 2, "a whole number written as 2.0")
	assert_eq(row["players"], ["Al ice", "7"], "one line, no direction control")
	for game: Variant in [0, -1, 1.5, "2", true]:
		var text := record_text("g", 1, "A", "B").replace("[Game 1]", "[Game %s]" % JSON.stringify(game))
		assert_eq(MpnMatch.peek(_recording(text))["game"], 0, "not a game number: %s" % str(game))
	assert_eq(MpnMatch.peek(_folder.path_join("missing.mpn"))["match"], "", "a file that is not there")


# -------------------------------------------------------------- timing --

func test_five_hundred_recordings_are_grouped_at_once() -> void:
	# 100 best-of-3 matches and 200 lone duels, each recording some 12 KB.
	for i in 500:
		var game := (i % 3) + 1 if i < 300 else 1
		var match_id := "match-%d" % (i / 3) if i < 300 else "lone-%d" % i
		var name := _folder.path_join("2026%02d%02dT%02d%02d00Z-%s.mpn" % [1 + i / 300, 1 + (i / 24) % 28, i % 24, i % 60, MpnArchive.new_id()])
		_put(name, record_text(match_id, game, "Alice", "Bob %d" % (i / 3), "1-0" if i % 2 == 0 else "0-1",
			"2026-12-17T10:00:00Z", "", 120).to_utf8_buffer())
	var paths := MpnArchive.files(_folder)
	assert_eq(paths.size(), 500)
	var times: Array = []
	var entries: Array[Dictionary] = []
	for run in 5:
		var began := Time.get_ticks_usec()
		entries = MpnMatch.group(paths)
		times.append(Time.get_ticks_usec() - began)
	times.sort()
	var median_ms := float(times[2]) / 1000.0
	gut.p("MpnMatch.group of 500 recordings: median %.1f ms (runs %s us)" % [median_ms, str(times)])
	print("C1217M_GROUP_TIMING median_ms=%.1f runs_us=%s" % [median_ms, str(times)])
	assert_eq(entries.size(), 300, "100 matches of three and 200 lone duels")
	var matches := entries.filter(func(entry: Dictionary) -> bool: return entry["match"] != "")
	assert_eq(matches.size(), 100)
	for entry: Dictionary in matches:
		assert_eq(entry["games"], [1, 2, 3] as Array[int])
	# Generous for a slow CI machine: reading every record whole takes
	# seconds here.
	assert_lt(median_ms, 1000.0, "Past Games opens at once")

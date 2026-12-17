extends GutTest
## A WHOLE MATCH IN ONE FILE (campaign 2026-12-17, mmatch): a match bundle
## is one ordinary zip holding the match's records unchanged, byte for byte
## (`game-1.mpn` …), and `match.txt`, every game's move list
## ([MpnMatch]). Reading one treats every byte as untrusted: a zip read by
## its own list, bounded, nothing unpacked to disk, a bad game named. And
## the records folder keeps a bundle beside the recordings without listing
## it as one ([method MpnArchive.bundles]).

const Group := preload("res://tests/unit/test_c1217m_mmatch_group.gd")
const Zips := preload("res://tests/support/plugin_zips.gd")
const MIB := 1024 * 1024

var _folder := ""
var _minute := 0


func before_each() -> void:
	_folder = "user://c1217m_mmatch_bundle_" + MpnArchive.new_id()
	DirAccess.make_dir_recursive_absolute(_folder)
	_minute = 0


func after_each() -> void:
	Group._remove(_folder)


func _recording(text: String) -> String:
	_minute += 1
	var path := _folder.path_join("20261217T10%02d00Z-%s.mpn" % [_minute, MpnArchive.new_id()])
	Group._put(path, text.to_utf8_buffer())
	return path


## A best-of-3 that Alice won 2-1, written game 2, game 1, game 3.
func _best_of_three() -> Array[String]:
	var two := _recording(Group.record_text("m3", 2, "Alice", "Bob", "0-1", "2026-12-17T10:20:00Z", "2026-12-17T10:00:00Z"))
	var one := _recording(Group.record_text("m3", 1, "Alice", "Bob", "1-0", "2026-12-17T10:10:00Z", "2026-12-17T10:00:00Z"))
	var three := _recording(Group.record_text("m3", 3, "Alice", "Bob", "1-0", "2026-12-17T10:30:00Z", "2026-12-17T10:00:00Z"))
	return [one, two, three] as Array[String]


func _scratch_left() -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(func(name: String) -> bool:
		return name.begins_with("mpn-match-bundle"))


# ------------------------------------------------------------- the bundle --

func test_a_bundle_holds_the_records_byte_for_byte_and_every_move_list() -> void:
	var played := _best_of_three()
	_recording(Group.record_text("lone", 1, "Alice", "Carol", "1-0"))
	var entry: Dictionary = MpnMatch.group(MpnArchive.files(_folder)).filter(func(each: Dictionary) -> bool:
		return each["match"] == "m3")[0]
	assert_eq(entry["paths"], played)
	var bytes := MpnMatch.bundle_bytes(entry["paths"])
	assert_false(bytes.is_empty(), "packed")
	assert_eq(_scratch_left(), [], "the scratch zip is gone")
	var path := _folder.path_join("match.zip")
	Group._put(path, bytes)
	assert_true(MpnMatch.is_bundle(path))

	# Any zip tool reads it: the records inside are the files themselves.
	var reader := ZIPReader.new()
	assert_eq(reader.open(path), OK)
	assert_eq(Array(reader.get_files()), ["game-1.mpn", "game-2.mpn", "game-3.mpn", "match.txt"])
	for i in 3:
		assert_eq(reader.read_file("game-%d.mpn" % (i + 1)), FileAccess.get_file_as_bytes(played[i]),
			"game %d unchanged" % (i + 1))
	var text := reader.read_file("match.txt").get_string_from_utf8()
	reader.close()

	var read := MpnMatch.read_bundle(path)
	assert_eq(read["error"], "")
	assert_eq(read["match"], "m3")
	assert_eq(read["move_list"], text)
	var games: Array = read["games"]
	assert_eq(games.size(), 3)
	for i in games.size():
		var game: Dictionary = games[i]
		assert_eq(game["name"], "game-%d.mpn" % (i + 1))
		assert_eq(game["parsed"], MpnArchive.read(played[i]), "exactly what the archive reads")
		assert_eq(game["bytes"], FileAccess.get_file_as_bytes(played[i]))
	assert_true(text.begins_with("Alice vs Bob\nScore: Alice 2, Bob 1\nStarted: 2026-12-17T10:00:00Z\nGames: 3\n"),
		text.left(200))
	for i in 3:
		assert_string_contains(text, "\nGame %d\n%s" % [i + 1, MpnMoveList.text(MpnArchive.read(played[i]))])
	assert_eq(Array(DirAccess.get_files_at(_folder)).filter(func(name: String) -> bool:
		return not name.ends_with(".mpn")), ["match.zip"], "nothing unpacked beside it")
	assert_engine_error_count(0)


func test_games_are_bundled_by_number_and_an_unknown_number_keeps_its_place() -> void:
	var three := _recording(Group.record_text("order", 3, "A", "B", "1-0"))
	var first_unknown := _recording(Group.record_text("order", null, "A", "B", "1-0"))
	var one := _recording(Group.record_text("order", 1, "A", "B", "0-1"))
	var second_unknown := _recording(Group.record_text("order", null, "A", "B", "1/2-1/2"))
	var path := _folder.path_join("order.zip")
	Group._put(path, MpnMatch.bundle_bytes([three, first_unknown, one, second_unknown] as Array[String]))
	var read := MpnMatch.read_bundle(path)
	assert_eq(read["error"], "")
	var held: Array = []
	for game: Dictionary in read["games"]:
		held.append(game["bytes"])
	assert_eq(held, [FileAccess.get_file_as_bytes(one), FileAccess.get_file_as_bytes(three),
		FileAccess.get_file_as_bytes(first_unknown), FileAccess.get_file_as_bytes(second_unknown)])
	assert_string_contains(read["move_list"], "Score: A 2, B 1, drawn 1")


func test_the_bundle_is_named_by_the_match_start_and_its_players() -> void:
	var played := _best_of_three()
	assert_eq(MpnMatch.bundle_name(played), "2026-12-17-Alice vs Bob.zip")
	assert_eq(MpnMatch.bundle(played)["name"], "2026-12-17-Alice vs Bob.zip")
	var odd := _recording(Group.record_text("odd", 1, "A/l:i*c?e\u202e<x>", "../..", "1-0", "2026-12-18T01:00:00Z"))
	assert_eq(MpnMatch.bundle_name([odd] as Array[String]), "2026-12-18-A-l-i-c-e-x- vs Player 2.zip",
		"no folder, no device, no direction control; the date from Started")
	var long := _recording(Group.record_text("long", 1, "Ö".repeat(50), "Zoë 2", "1-0", "not a date"))
	assert_eq(MpnMatch.bundle_name([long] as Array[String]), "%s vs Zoë 2.zip" % "Ö".repeat(32))
	assert_eq(MpnMatch.bundle_name([] as Array[String]), "match.zip")


func test_a_bundle_is_not_made_of_what_it_cannot_hold_whole() -> void:
	var played := _best_of_three()
	var other := _recording(Group.record_text("other", 1, "Alice", "Bob", "1-0"))
	var damaged := _recording(Group.record_text("m3", 4, "Alice", "Bob", "1-0").replace("\n2 state ", "\n2 state {"))
	var with_damaged: Array[String] = played.duplicate()
	with_damaged.append(damaged)
	var cases := {
		"empty": [[] as Array[String], "There is no recording to export."],
		"two matches": [[played[0], other] as Array[String], "These recordings belong to different matches."],
		"damaged": [with_damaged, damaged.get_file() + ": Invalid event payload at line"],
		"missing": [[_folder.path_join("gone.mpn")] as Array[String], "gone.mpn: Cannot open this recording."],
	}
	for name: String in cases:
		var made := MpnMatch.bundle(cases[name][0])
		assert_true((made["bytes"] as PackedByteArray).is_empty(), name)
		assert_true(MpnMatch.bundle_bytes(cases[name][0]).is_empty(), name)
		assert_string_contains(String(made["error"]), String(cases[name][1]), name)
	var many: Array[String] = []
	for i in 16:
		many.append(played[0])
	assert_string_contains(MpnMatch.bundle(many)["error"], "at most 15 games")
	assert_eq(_scratch_left(), [])


# ------------------------------------------------------ reading, untrusted --

## A raw zip of [param entries] (`{name, bytes}`, or `size` to claim).
func _zip(entries: Array, name := "bad.zip") -> String:
	var path := ProjectSettings.globalize_path(_folder.path_join(name))
	Zips.write(path, entries)
	return path


func _game(match_id: String, game: int, damaged := false) -> PackedByteArray:
	var text := Group.record_text(match_id, game, "Alice", "Bob", "1-0")
	if damaged:
		text = text.replace("\n2 state ", "\n2 state {")
	return text.to_utf8_buffer()


func test_a_bundle_is_known_by_its_content_not_its_name() -> void:
	var text := _folder.path_join("not-a-zip.zip")
	Group._put(text, "PK but not a zip\n".to_utf8_buffer())
	assert_false(MpnMatch.is_bundle(text))
	assert_string_contains(MpnMatch.read_bundle(text)["error"], "not a match file")
	var named_mpn := _zip([{"name": "game-1.mpn", "bytes": _game("m", 1)}], "really-a-zip.mpn")
	assert_true(MpnMatch.is_bundle(named_mpn), "a zip named .mpn is a zip")
	assert_eq(MpnMatch.read_bundle(named_mpn)["error"], "")
	assert_false(MpnMatch.is_bundle(_folder.path_join("missing.zip")))
	var record := _recording(Group.record_text("m", 1, "A", "B", "1-0"))
	assert_false(MpnMatch.is_bundle(record), "a record is no bundle")


func test_a_bundle_past_its_bounds_is_refused_before_anything_is_unpacked() -> void:
	var seventeen: Array = []
	for i in 17:
		seventeen.append({"name": "game-%d.mpn" % (i + 1), "bytes": _game("m", i + 1)})
	assert_string_contains(MpnMatch.read_bundle(_zip(seventeen, "17.zip"))["error"], "more than 16 files")
	var huge := _zip([{"name": "game-1.mpn", "bytes": _game("m", 1)},
		{"name": "game-2.mpn", "bytes": PackedByteArray([1, 2, 3]), "size": 40 * MIB}], "huge.zip")
	var before := PluginPackage.unpack_bytes
	assert_string_contains(MpnMatch.read_bundle(huge)["error"], "game-2.mpn in this match file is bigger than 32 MiB")
	var total := _zip([{"name": "game-1.mpn", "bytes": PackedByteArray([1]), "size": 30 * MIB},
		{"name": "notes.bin", "bytes": PackedByteArray([1]), "size": 30 * MIB},
		{"name": "game-2.mpn", "bytes": PackedByteArray([1]), "size": 30 * MIB}], "total.zip")
	assert_string_contains(MpnMatch.read_bundle(total)["error"], "unpacks to more than 64 MiB")
	assert_eq(PluginPackage.unpack_bytes, before, "nothing was unpacked")
	var lying := _zip([{"name": "game-1.mpn", "bytes": _game("m", 1), "size": 10}], "lying.zip")
	assert_string_contains(MpnMatch.read_bundle(lying)["error"], "game-1.mpn could not be read from this match file")
	var cut_bytes := FileAccess.get_file_as_bytes(_zip([{"name": "game-1.mpn", "bytes": _game("m", 1)}], "whole.zip"))
	var cut := _folder.path_join("cut.zip")
	Group._put(cut, cut_bytes.slice(0, cut_bytes.size() / 2))
	assert_ne(MpnMatch.read_bundle(cut)["error"], "", "a zip cut short")
	assert_engine_error_count(0)


func test_only_game_files_and_the_move_list_are_read() -> void:
	var path := _zip([
		{"name": "notes.txt", "bytes": "hello".to_utf8_buffer()},
		{"name": "game-01.mpn", "bytes": PackedByteArray([0xFF])},
		{"name": "Game-2.mpn", "bytes": PackedByteArray([0xFF])},
		{"name": "inside/game-3.mpn", "bytes": PackedByteArray([0xFF])},
		{"name": "../game-4.mpn", "bytes": PackedByteArray([0xFF])},
		{"name": "game-5.mpn.txt", "bytes": PackedByteArray([0xFF])},
		{"name": "game-x.mpn", "bytes": PackedByteArray([0xFF])},
		{"name": "game-1.mpn", "bytes": _game("m", 1)},
		{"name": "match.txt", "bytes": "Alice vs Bob\n".to_utf8_buffer()},
	], "mixed.zip")
	var read := MpnMatch.read_bundle(path)
	assert_eq(read["error"], "")
	assert_eq((read["games"] as Array).size(), 1, "game-1.mpn alone")
	assert_eq(read["move_list"], "Alice vs Bob\n")
	var none := _zip([{"name": "notes.txt", "bytes": "hello".to_utf8_buffer()},
		{"name": "match.txt", "bytes": "x".to_utf8_buffer()}], "none.zip")
	assert_string_contains(MpnMatch.read_bundle(none)["error"], "holds no game records")
	var bad_text := _zip([{"name": "game-1.mpn", "bytes": _game("m", 1)},
		{"name": "match.txt", "bytes": PackedByteArray([0x41, 0xC3, 0x28])}], "bad-text.zip")
	read = MpnMatch.read_bundle(bad_text)
	assert_eq(read["error"], "", "a move list that is not text is passed over")
	assert_eq(read["move_list"], "")
	assert_eq(MpnMatch.game_number("game-12.mpn"), 12)
	for name: String in ["game-0.mpn", "game-01.mpn", "game-1234567.mpn", "game-+1.mpn", "game-.mpn", "game-1.MPN"]:
		assert_eq(MpnMatch.game_number(name), 0, name)
	assert_engine_error_count(0)


func test_games_of_two_matches_a_bad_game_or_a_name_twice_are_refused() -> void:
	var mixed := _zip([{"name": "game-1.mpn", "bytes": _game("m", 1)},
		{"name": "game-2.mpn", "bytes": _game("another", 2)}], "two-matches.zip")
	assert_eq(MpnMatch.read_bundle(mixed)["error"], "game-2.mpn belongs to another match than game-1.mpn.")
	var bad := _zip([{"name": "game-1.mpn", "bytes": _game("m", 1)},
		{"name": "game-2.mpn", "bytes": _game("m", 2, true)}], "bad-game.zip")
	var read := MpnMatch.read_bundle(bad)
	assert_string_contains(read["error"], "game-2.mpn: Invalid event payload at line")
	assert_eq(read["games"], [], "nothing of a refused bundle is handed on")
	var twice := _zip([{"name": "game-1.mpn", "bytes": _game("m", 1)},
		{"name": "game-1.mpn", "bytes": _game("m", 1)}], "twice.zip")
	assert_eq(MpnMatch.read_bundle(twice)["error"], "This match file holds game-1.mpn twice.")
	var not_mpn := _zip([{"name": "game-1.mpn", "bytes": "just text".to_utf8_buffer()}], "not-mpn.zip")
	assert_string_contains(MpnMatch.read_bundle(not_mpn)["error"], "game-1.mpn: ")
	assert_engine_error_count(0)


# ------------------------------------------------------- the records folder --

func test_the_folder_keeps_a_bundle_beside_the_recordings_and_never_prunes_it() -> void:
	var played := _best_of_three()
	var kept := _folder.path_join("import-%s.zip" % MpnArchive.new_id())
	Group._put(kept, MpnMatch.bundle_bytes(played))
	var mine := _folder.path_join("2026-12-17-Alice vs Bob.zip")
	Group._put(mine, MpnMatch.bundle_bytes(played))
	Group._put(_folder.path_join("notes.txt"), "x".to_utf8_buffer())
	assert_eq(MpnArchive.files(_folder).size(), 3, "recordings only")
	assert_eq(MpnArchive.bundles(_folder), [kept, mine] as Array[String], "the bundles, by name, last first")
	assert_eq(MpnArchive.prune(_folder, 0, 0), 3, "every recording past the bound goes")
	assert_true(FileAccess.file_exists(kept) and FileAccess.file_exists(mine), "a bundle is never pruned")
	assert_false(MpnArchive.delete(_folder.path_join("notes.txt"), _folder), "not a recording")
	assert_true(MpnArchive.delete(kept, _folder), "a bundle of the folder is deleted")
	assert_false(FileAccess.file_exists(kept))
	var outside := "user://c1217m-elsewhere.zip"
	Group._put(outside, "x".to_utf8_buffer())
	assert_false(MpnArchive.delete(outside, _folder), "not in the folder")
	DirAccess.remove_absolute(outside)
	var again := _recording(Group.record_text("m", 1, "A", "B", "1-0"))
	assert_eq(MpnArchive.delete_all(_folder), 2, "Delete all: the recording and the bundle")
	assert_false(FileAccess.file_exists(again) or FileAccess.file_exists(mine))
	assert_true(FileAccess.file_exists(_folder.path_join("notes.txt")))
	assert_eq(MpnArchive.bundles(_folder.path_join("no-such-folder")), [] as Array[String])

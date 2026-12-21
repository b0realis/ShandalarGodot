extends GutTest
## A PLAYER'S GLYPH IN THE PLAYERS FILE (campaign 2026-12-21, femb): the
## emblem stays its color (W, U, B, R or G: Arcane Ink's starter follows
## it) and a new optional key, `mark`, names the glyph it wears — absent,
## the plain mana symbol. A file of an older build (no mark) reads as it
## did; a mark this build does not know, and any key it does not know, on
## a player or on the file, are kept when the file is written; the format
## stays version 1 (a newer version is a damaged file to every build so
## far). What an older build makes of a mark (it keeps the color and drops
## the mark) was probed on it (femb phase 1) and needs no code here.

var _folder := ""


func before_each() -> void:
	_folder = "user://c1221e_femb_marks_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 1221


func after_each() -> void:
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _put(doc: Dictionary) -> void:
	var file := FileAccess.open(PlayerProfiles.file, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc, "\t"))
	file.close()
	PlayerProfiles.read_again()


func _file() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PlayerProfiles.file))


func _row_in_file(name: String) -> Dictionary:
	for row in _file()["profiles"]:
		if String(row["name"]) == name: return row
	return {}


func test_a_glyph_is_kept_beside_the_color() -> void:
	var alice := String(PlayerProfiles.add("Alice", "U", "owl")["profile"]["id"])
	assert_eq(_row_in_file("Alice")["emblem"], "U", "the emblem stays the color")
	assert_eq(_row_in_file("Alice")["mark"], "owl", "the glyph beside it")
	PlayerProfiles.read_again()
	assert_eq(PlayerProfiles.by_id(alice)["mark"], "owl")
	assert_eq(PlayerProfiles.by_id(alice)["emblem"], "U")
	PlayerProfiles.add("Bob", "R")
	assert_false(_row_in_file("Bob").has("mark"), "no glyph: no mark, the file as an older build writes it")
	assert_eq(String(PlayerProfiles.by_name("Bob").get("mark", "")), "")
	assert_false(PlayerProfiles.add("Carol", "G", "Not a mark!").has("error"), "a bad mark is no refusal")
	assert_false(_row_in_file("Carol").has("mark"), "but is not kept")
	assert_eq(_file()["version"], 1, "the format stays version 1")
	assert_string_contains(String(_file()["about"]), "mark")


func test_the_glyph_changes_with_the_color_or_alone() -> void:
	var alice := String(PlayerProfiles.add("Alice", "U", "owl")["profile"]["id"])
	assert_true(PlayerProfiles.set_emblem(alice, "G", "stag"))
	assert_eq(PlayerProfiles.by_id(alice)["emblem"], "G")
	assert_eq(PlayerProfiles.by_id(alice)["mark"], "stag")
	assert_true(PlayerProfiles.set_emblem(alice, "R"), "the color alone keeps the glyph")
	assert_eq(PlayerProfiles.by_id(alice)["mark"], "stag")
	assert_true(PlayerProfiles.set_emblem(alice, "R", ""), "no glyph: the mana symbol")
	assert_false(PlayerProfiles.by_id(alice).has("mark"))
	assert_false(_row_in_file("Alice").has("mark"))
	assert_false(PlayerProfiles.set_emblem(alice, "R", "Bad Mark"))
	assert_false(PlayerProfiles.set_emblem(alice, "X", "owl"))
	assert_eq(PlayerProfiles.by_id(alice)["emblem"], "R")


func test_an_older_file_without_marks_reads_as_it_did() -> void:
	_put({"format": PlayerProfiles.FORMAT, "version": 1, "active": "a1a1",
		"profiles": [{"id": "a1a1", "name": "Alice", "emblem": "B", "made": "2026-12-18T10:00:00Z", "purse": 0}],
		"retired": []})
	assert_false(PlayerProfiles.damaged())
	var alice := PlayerProfiles.active()
	assert_eq(alice["emblem"], "B")
	assert_eq(String(alice.get("mark", "")), "", "no glyph: the mana symbol, as before")
	var shown := ProfileEmblem.of(alice, 24.0)
	assert_eq(shown.letter, "B")
	assert_eq(shown.mark, "")
	shown.free()


func test_a_mark_and_keys_this_build_does_not_know_are_kept() -> void:
	_put({"format": PlayerProfiles.FORMAT, "version": 1, "active": "", "later": {"kept": [1, 2]},
		"profiles": [{"id": "a1a1", "name": "Alice", "emblem": "G", "mark": "glyph_of_tomorrow",
			"badge": "gold", "made": "2026-12-21T10:00:00Z", "purse": 0}], "retired": []})
	var alice := PlayerProfiles.by_id("a1a1")
	assert_eq(alice["mark"], "glyph_of_tomorrow", "kept as it is")
	var shown := ProfileEmblem.of(alice, 24.0)
	assert_eq(shown.mark, "glyph_of_tomorrow")
	assert_false(EmblemArt.has(shown.mark), "unknown here: the mana symbol is drawn")
	shown.free()
	assert_true(PlayerProfiles.set_active("a1a1"), "a write")
	var row := _row_in_file("Alice")
	assert_eq(row["mark"], "glyph_of_tomorrow", "an unknown mark is written back")
	assert_eq(row["badge"], "gold", "a key of a later build on a player is kept")
	assert_eq(_file()["later"], {"kept": [1.0, 2.0]}, "and one on the file (JSON's numbers)")
	assert_eq(row["emblem"], "G")


func test_marks_that_are_not_marks_are_dropped() -> void:
	_put({"format": PlayerProfiles.FORMAT, "version": 1, "active": "",
		"profiles": [{"id": "a1a1", "name": "Alice", "emblem": "U", "mark": 7},
			{"id": "b2b2", "name": "Bob", "emblem": "R", "mark": "x".repeat(PlayerProfiles.MARK_MOST + 1)},
			{"id": "c3c3", "name": "Carol", "emblem": "owl"}], "retired": []})
	assert_false(PlayerProfiles.damaged())
	assert_eq(PlayerProfiles.count(), 3, "every player still reads")
	assert_false(PlayerProfiles.by_id("a1a1").has("mark"))
	assert_false(PlayerProfiles.by_id("b2b2").has("mark"))
	assert_eq(PlayerProfiles.by_id("c3c3")["emblem"], "W", "an emblem that is no color is white, as before")
	assert_eq(PlayerProfiles.clean_mark("owl"), "owl")
	assert_eq(PlayerProfiles.clean_mark("Owl"), "")
	assert_eq(PlayerProfiles.clean_mark(""), "")
	assert_eq(PlayerProfiles.clean_mark(null), "")


func test_a_newer_format_is_still_no_file_of_ours() -> void:
	# Why the version stays 1: every build so far sets a newer one aside.
	_put({"format": PlayerProfiles.FORMAT, "version": 2, "active": "",
		"profiles": [{"id": "a1a1", "name": "Alice", "emblem": "U", "mark": "owl"}], "retired": []})
	assert_true(PlayerProfiles.damaged())
	assert_eq(PlayerProfiles.FORMAT_VERSION, 1)


func test_the_starter_follows_the_emblems_color_whatever_its_glyph() -> void:
	var rita := String(PlayerProfiles.add("Rita", "R", "owl")["profile"]["id"])
	var granted := ArcaneInk.grant_starter(rita)
	var cards: Array = granted["cards"]
	assert_gt(cards.size(), 0)
	assert_gte(cards.count("Mountain"), 9, "red leads, the owl or not")
	var gus := String(PlayerProfiles.add("Gus", "G", "flame")["profile"]["id"])
	assert_gte((ArcaneInk.grant_starter(gus)["cards"] as Array).count("Forest"), 9, "green leads, a flame or not")

extends GutTest
## THE PLAYERS', THE INK'S AND THE RECORD'S FILES, READ WHEN THEY ARE WRONG
## (the bug campaign of 2026-12-22, bink-1, bink-3, bink-5). A file whose
## `format` is not text is a damaged file like any other — read from its
## `.bak`, set aside at the next write — where it broke every read with
## script errors; a file that is there and cannot be opened is a file that
## did not read, never "no file" to be written over; two rows with one id
## are one player; a row named as a seat links no seat.

const START := 1_800_000_000
const WRONG_FORMATS: Array = [7, 7.5, [1], {"a": 1}, null, true]

var _folder := ""
var _was: Variant = null


func before_each() -> void:
	_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1222b_bink_files_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = START


func after_each() -> void:
	if _was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _was)
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder):
		FileAccess.set_unix_permissions(folder.path_join(name), 420)   # 0o644: a test may have closed it
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _names() -> Array:
	var out: Array = []
	for row in PlayerProfiles.all(): out.append(String(row["name"]))
	return out


func _win(id: String) -> void:
	ArcaneInk.award({"id": id, "kind": "battle", "result": "won", "at": "2026-12-22T10:00:00Z",
		"cards": ["Grizzly Bears"], "against": ["Island"], "conceded": false})


## Close [param path] to every reader; false where this account opens it
## all the same (the test then has nothing to show).
func _close(path: String) -> bool:
	FileAccess.set_unix_permissions(path, 0)
	return FileAccess.open(path, FileAccess.READ) == null


func _open(path: String) -> void:
	FileAccess.set_unix_permissions(path, 420)


func _drop(path: String) -> void:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)


# ------------------------------------------- a format that is not text --

func test_a_players_file_whose_format_is_not_text_is_a_damaged_file() -> void:
	for wrong: Variant in WRONG_FORMATS:
		_put(PlayerProfiles.file, JSON.stringify({"format": wrong, "version": 1,
			"profiles": [{"id": "ab12", "name": "Zed"}], "retired": [], "active": "ab12"}))
		PlayerProfiles.read_again()
		assert_eq(PlayerProfiles.count(), 0, "no player is read from it: %s" % str(wrong))
		assert_true(PlayerProfiles.damaged(), "it did not read: %s" % str(wrong))
		assert_eq(PlayerProfiles.active_id(), "")
		assert_eq(PlayerProfiles.by_name("Zed"), {})
	var made := PlayerProfiles.add("Alice", "G")
	assert_true(made.has("profile"), "the game goes on: a player is added")
	assert_true(FileAccess.file_exists(PlayerProfiles.file + ".bad"), "and the file is set aside, not lost")
	PlayerProfiles.read_again()
	assert_eq(_names(), ["Alice"])
	assert_false(PlayerProfiles.damaged())


func test_such_a_players_file_is_read_from_its_backup() -> void:
	PlayerProfiles.add("Alice", "G")
	PlayerProfiles.add("Bob", "R")      # the .bak now holds Alice
	_put(PlayerProfiles.file, "{\"format\": 7, \"version\": 1}")
	PlayerProfiles.read_again()
	assert_eq(_names(), ["Alice"], "the copy before the last write")
	assert_true(PlayerProfiles.damaged())


func test_an_ink_file_whose_format_is_not_text_is_a_damaged_file() -> void:
	var id := String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	for wrong: Variant in WRONG_FORMATS:
		_put(ArcaneInk.file_of(id), JSON.stringify({"format": wrong, "version": 1, "ink": {"G": 40}}))
		ArcaneInk.read_again()
		var shown := ArcaneInk.of(id)
		assert_eq(shown["ink"], {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0}, str(wrong))
		assert_true(bool(shown["damaged"]), str(wrong))
		assert_eq(String(shown["notice"]), ArcaneInk.DAMAGED_NOTE)
		assert_eq(ArcaneInk.owned_counts(id), {})
		assert_eq(String(ArcaneInk.last_award(id)["reason"]), "")
	_win(id)
	assert_eq(int(ArcaneInk.of(id)["ink"]["G"]), 10, "the next duel earns")
	assert_true(FileAccess.file_exists(ArcaneInk.file_of(id) + ".bad"), "and the file is set aside")


func test_a_record_file_whose_format_is_not_text_is_a_damaged_file() -> void:
	var id := String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	for wrong: Variant in WRONG_FORMATS:
		_put(DuelRecordBook.file, JSON.stringify({"format": wrong, "version": 1,
			"books": {id: {"total": [5, 0, 0, 0]}}}))
		DuelRecordBook.read_again()
		assert_eq(DuelRecordBook.total_of(id), [0, 0, 0, 0], str(wrong))
		assert_true(DuelRecordBook.damaged(), str(wrong))
		assert_eq(DuelRecordBook.notice(), DuelRecordBook.DAMAGED_NOTE)
	assert_true(DuelRecordBook.count_all([{"id": id, "duel": {"at": "x", "kind": "battle", "result": "won"}}]))
	assert_eq(DuelRecordBook.total_of(id), [1, 0, 0, 0])
	assert_true(FileAccess.file_exists(DuelRecordBook.file + ".bad"))


# ----------------------------------- a file that is there and won't open --

func test_a_players_file_that_does_not_open_is_not_no_file() -> void:
	PlayerProfiles.add("Alice", "G")
	PlayerProfiles.add("Bob", "R")
	_drop(PlayerProfiles.file + ".bak")
	if not _close(PlayerProfiles.file):
		_open(PlayerProfiles.file)
		pass_test("this account opens every file")
		return
	PlayerProfiles.read_again()
	assert_eq(PlayerProfiles.count(), 0)
	assert_true(PlayerProfiles.damaged(), "it is there and did not read: said, not taken for a new installation")
	# The other program lets go of it: the players are back with no restart.
	_open(PlayerProfiles.file)
	assert_eq(_names(), ["Alice", "Bob"], "read again once it opens")
	assert_false(PlayerProfiles.damaged())
	assert_true(PlayerProfiles.add("Carol", "U").has("profile"))
	PlayerProfiles.read_again()
	assert_eq(_names(), ["Alice", "Bob", "Carol"], "nobody was written over")


func test_a_change_while_it_does_not_open_sets_it_aside_whole() -> void:
	PlayerProfiles.add("Alice", "G")
	PlayerProfiles.add("Bob", "R")      # the .bak holds Alice alone
	var whole := FileAccess.get_file_as_bytes(PlayerProfiles.file)
	if not _close(PlayerProfiles.file):
		_open(PlayerProfiles.file)
		pass_test("this account opens every file")
		return
	PlayerProfiles.read_again()
	assert_eq(_names(), ["Alice"], "read from its .bak meanwhile")
	assert_true(PlayerProfiles.damaged())
	assert_true(PlayerProfiles.add("Carol", "U").has("profile"))
	var aside := PlayerProfiles.file + ".bad"
	assert_true(FileAccess.file_exists(aside), "the file that did not open is set aside, never written over")
	_open(aside)
	assert_eq(FileAccess.get_file_as_bytes(aside), whole, "whole: Bob is in it")
	PlayerProfiles.read_again()
	assert_eq(_names(), ["Alice", "Carol"])


func test_an_ink_file_that_does_not_open_says_so_and_comes_back() -> void:
	var id := String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	ArcaneInk._give_ink(id, {"G": 50})
	var path := ArcaneInk.file_of(id)
	_drop(path + ".bak")
	if not _close(path):
		_open(path)
		pass_test("this account opens every file")
		return
	ArcaneInk.read_again()
	var shown := ArcaneInk.of(id)
	assert_true(bool(shown["damaged"]), "not an empty inkwell without a word")
	assert_eq(String(shown["notice"]), ArcaneInk.DAMAGED_NOTE)
	_open(path)
	assert_eq(int(ArcaneInk.of(id)["ink"]["G"]), 50, "whole again once it opens")
	assert_false(bool(ArcaneInk.of(id)["damaged"]))


func test_a_record_file_that_does_not_open_says_so_and_comes_back() -> void:
	var id := String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	DuelRecordBook.count_all([{"id": id, "duel": {"at": "x", "kind": "battle", "result": "won"}}])
	_drop(DuelRecordBook.file + ".bak")
	if not _close(DuelRecordBook.file):
		_open(DuelRecordBook.file)
		pass_test("this account opens every file")
		return
	DuelRecordBook.read_again()
	assert_true(DuelRecordBook.damaged())
	assert_eq(DuelRecordBook.total_of(id), [0, 0, 0, 0])
	_open(DuelRecordBook.file)
	assert_eq(DuelRecordBook.total_of(id), [1, 0, 0, 0])
	assert_false(DuelRecordBook.damaged())


func test_a_file_that_is_not_there_or_is_empty_is_still_no_file() -> void:
	assert_eq(PlayerProfiles.count(), 0)
	assert_false(PlayerProfiles.damaged(), "a new installation is not a damaged one")
	_put(PlayerProfiles.file, "")
	PlayerProfiles.read_again()
	assert_false(PlayerProfiles.damaged(), "empty, and it opens")
	assert_true(PlayerProfiles.add("Alice", "G").has("profile"))
	assert_false(FileAccess.file_exists(PlayerProfiles.file + ".bad"), "nothing to set aside")


# ------------------------------------------- a file changed by hand --

func test_two_rows_with_one_id_are_one_player() -> void:
	_put(PlayerProfiles.file, JSON.stringify({"format": PlayerProfiles.FORMAT, "version": 1, "active": "",
		"profiles": [{"id": "aa11", "name": "Alice", "emblem": "G"}, {"id": "aa11", "name": "Bob", "emblem": "R"},
			{"id": "AA11", "name": "Carl"}, {"id": "bb22", "name": "Dora"}], "retired": []}))
	PlayerProfiles.read_again()
	assert_eq(_names(), ["Alice", "Dora"], "the first row keeps the id; a second, in any case, is left out")
	assert_eq(PlayerProfiles.by_name("Bob"), {})
	assert_eq(String(PlayerProfiles.by_id("aa11")["name"]), "Alice")
	assert_true(PlayerProfiles.delete("bb22"))
	assert_eq(_names(), ["Alice"], "deleting one player deletes that one")


func test_a_row_named_as_a_seat_links_no_seat() -> void:
	_put(PlayerProfiles.file, JSON.stringify({"format": PlayerProfiles.FORMAT, "version": 1, "active": "aa11",
		"profiles": [{"id": "aa11", "name": "Player 1"}, {"id": "bb22", "name": "HAL 9000"},
			{"id": "cc33", "name": "guest 7"}, {"id": "dd44", "name": "Alice"}], "retired": []}))
	PlayerProfiles.read_again()
	assert_eq(PlayerProfiles.count(), 4, "the rows stay: they can be renamed")
	for seat in ["Player 1", "HAL 9000", "guest 7", "Guest 7"]:
		assert_eq(PlayerProfiles.by_name(seat), {}, "%s is a seat's own name: a guest's, counted for nobody" % seat)
	assert_eq(String(PlayerProfiles.by_name("Alice").get("id", "")), "dd44")
	assert_eq(PlayerProfiles.rename("aa11", "Paula"), "")
	assert_eq(String(PlayerProfiles.by_name("Paula").get("id", "")), "aa11", "renamed, the player links again")

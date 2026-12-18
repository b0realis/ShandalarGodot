extends GutTest
## THE PLAYERS (campaign 2026-12-18, oprof): `user://profiles.json` through
## [PlayerProfiles] — add, rename, delete, unique names, the player playing
## now, the Gauntlet's name, and a damaged file kept aside, never lost.

var _folder := ""


func before_each() -> void:
	_folder = "user://c1218o_oprof_profiles_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()


func after_each() -> void:
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	for name in DirAccess.get_files_at(_folder): DirAccess.remove_absolute(_folder.path_join(name))
	DirAccess.remove_absolute(_folder)


func test_a_player_is_added_with_a_clean_unique_name() -> void:
	var made := PlayerProfiles.add("  Alice\u0007  ", "U")
	assert_false(made.has("error"), str(made))
	var alice: Dictionary = made["profile"]
	assert_eq(alice["name"], "Alice", "control letters and spaces around go")
	assert_eq(alice["emblem"], "U")
	assert_eq(int(alice["purse"]), 0)
	assert_true(String(alice["id"]).is_valid_hex_number())
	assert_eq(PlayerProfiles.add("alice", "W").get("error"), "Alice is already a player.", "unique ignoring case")
	assert_eq(PlayerProfiles.add("   ", "W").get("error"), "Type a name.")
	var long := PlayerProfiles.add("A very long name that goes on and on", "Q")
	assert_eq(String(long["profile"]["name"]).length(), PlayerProfiles.NAME_MAX, "the cap")
	assert_eq(long["profile"]["emblem"], "W", "an unknown emblem is white")
	assert_eq(PlayerProfiles.count(), 2)
	PlayerProfiles.read_again()
	assert_eq(PlayerProfiles.by_name("Alice")["id"], alice["id"], "read back from the file")
	assert_true(PlayerProfiles.by_name("alice").is_empty(), "a seat links by the exact name")


func test_rename_keeps_names_unique_and_the_emblem_changes() -> void:
	var alice := String(PlayerProfiles.add("Alice")["profile"]["id"])
	PlayerProfiles.add("Bob")
	assert_eq(PlayerProfiles.rename(alice, "BOB"), "Bob is already a player.")
	assert_eq(PlayerProfiles.rename(alice, "ALICE"), "", "a player may change their own name's case")
	assert_eq(PlayerProfiles.by_id(alice)["name"], "ALICE")
	assert_true(PlayerProfiles.set_emblem(alice, "G"))
	assert_false(PlayerProfiles.set_emblem(alice, "X"))
	assert_eq(PlayerProfiles.by_id(alice)["emblem"], "G")


func test_delete_takes_the_counts_and_never_gives_the_id_again() -> void:
	var alice := String(PlayerProfiles.add("Alice")["profile"]["id"])
	assert_true(PlayerProfiles.set_active(alice))
	DuelRecordBook.count_all([{"id": alice, "duel": {"kind": "battle", "them": "HAL 9000", "level": "Wizard",
		"result": "won", "rec": "a.mpn"}}])
	assert_eq(int(DuelRecordBook.book_of(alice)["total"][0]), 1)
	assert_true(PlayerProfiles.delete(alice))
	assert_eq(PlayerProfiles.active_id(), "", "the guest plays now")
	assert_eq(int(DuelRecordBook.book_of(alice)["total"][0]), 0, "the counts are gone")
	var text := FileAccess.get_file_as_string(PlayerProfiles.file)
	assert_string_contains(text, alice, "kept among the retired ids")
	for i in 20:
		assert_ne(String(PlayerProfiles.add("P%d" % i)["profile"]["id"]), alice)


func test_the_player_playing_now_and_the_gauntlet_name() -> void:
	assert_eq(PlayerProfiles.seat_name("Dana"), "Dana", "a guest goes by their name")
	var alice := String(PlayerProfiles.add("Alice")["profile"]["id"])
	assert_eq(PlayerProfiles.seat_name("Alice"), "Player 1", "a guest is never a player")
	PlayerProfiles.set_active(alice)
	assert_eq(PlayerProfiles.seat_name("Dana"), "Alice")
	assert_false(PlayerProfiles.set_active("feedface"), "no such player")
	assert_eq(PlayerProfiles.active_id(), alice)


func test_a_damaged_file_is_read_from_its_backup_and_set_aside() -> void:
	PlayerProfiles.add("Alice")
	PlayerProfiles.add("Bob")    # the first write is kept as the .bak
	var file := FileAccess.open(PlayerProfiles.file, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	PlayerProfiles.read_again()
	assert_true(PlayerProfiles.damaged())
	assert_eq(PlayerProfiles.count(), 1, "the .bak, one write behind")
	assert_false(PlayerProfiles.add("Carol").has("error"))
	assert_true(FileAccess.file_exists(PlayerProfiles.file + ".bad"), "the damaged file is kept aside")
	assert_eq(FileAccess.get_file_as_string(PlayerProfiles.file + ".bad"), "{ not json")
	PlayerProfiles.read_again()
	assert_false(PlayerProfiles.damaged())
	assert_eq(PlayerProfiles.count(), 2)


func test_a_file_of_bad_fields_keeps_what_reads() -> void:
	var file := FileAccess.open(PlayerProfiles.file, FileAccess.WRITE)
	file.store_string(JSON.stringify({"format": PlayerProfiles.FORMAT, "version": 1, "active": "00ff",
		"profiles": [{"id": "00ff", "name": "Alice", "emblem": "Z", "purse": -5}, {"id": "zz", "name": "Bad id"},
			{"id": "0a0a", "name": 7}, {"id": "0b0b", "name": "alice"}, "nonsense"], "retired": [1, "0c0c"]}))
	file.close()
	PlayerProfiles.read_again()
	assert_false(PlayerProfiles.damaged())
	assert_eq(PlayerProfiles.count(), 1, "one good profile; a second Alice is dropped")
	var alice := PlayerProfiles.active()
	assert_eq(alice["emblem"], "W")
	assert_eq(int(alice["purse"]), 0)
	assert_eq(PlayerProfiles.add("Future", "R").get("error", ""), "")

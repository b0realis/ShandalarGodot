extends GutTest
## THE PLAYERS' FILE (bug campaign 2026-12-22): two copies of the game over
## one file, a damaged file that will not move aside, and the seats Magic
## Battle remembers under a player's old name.

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null
var _upright_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_upright_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	UprightMode.set_mode(UprightMode.OFF)
	_folder = "user://c1222d_file_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	PlayerProfiles.set_active(_alice)


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	if _upright_was == null: Settings.clear_value(UprightMode.KEY)
	else: Settings.set_value(UprightMode.KEY, _upright_was)
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	_erase(_folder)


func _erase(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder): _erase(folder.path_join(sub))
	for each in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(each))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


## Another running copy's players: the file as [param change] leaves it.
func _other_copy(change: Callable) -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlayerProfiles.file))
	change.call(doc)
	var file := FileAccess.open(PlayerProfiles.file, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc, "\t"))
	file.close()


func _row(id: String, player_name: String) -> Dictionary:
	return {"id": id, "name": player_name, "emblem": "R", "made": "2026-12-22T10:00:00Z", "purse": 0}


func test_a_player_added_in_another_copy_is_kept() -> void:
	assert_eq(PlayerProfiles.count(), 1)
	_other_copy(func(doc: Dictionary) -> void: (doc["profiles"] as Array).append(_row("abc123", "Bob")))
	assert_eq(String(PlayerProfiles.by_name("Bob").get("id", "")), "abc123", "seen here at the next question")
	PlayerProfiles.add("Carol", "U")
	PlayerProfiles.read_again()
	var names: Array = PlayerProfiles.all().map(func(row: Dictionary) -> String: return String(row["name"]))
	assert_eq(names, ["Alice", "Bob", "Carol"], "a player added here does not write Bob away")


func test_each_copy_keeps_its_own_player_playing_now() -> void:
	_other_copy(func(doc: Dictionary) -> void:
		(doc["profiles"] as Array).append(_row("abc123", "Bob"))
		doc["active"] = "abc123")
	assert_eq(PlayerProfiles.active_id(), _alice, "Bob plays in the other copy, Alice still here")
	PlayerProfiles.set_active("")
	_other_copy(func(doc: Dictionary) -> void:
		(doc["profiles"] as Array).append(_row("abc1234", "Dora"))
		doc["active"] = "abc123")
	assert_eq(PlayerProfiles.active_id(), "", "and a guest here stays a guest")


func test_a_player_deleted_in_another_copy_leaves_a_guest_here() -> void:
	_other_copy(func(doc: Dictionary) -> void:
		doc["profiles"] = [_row("abc123", "Bob the Second")]
		doc["active"] = "abc123")
	assert_eq(PlayerProfiles.active_id(), "", "not the other copy's choice")


func test_the_file_is_read_once_while_nothing_wrote_it() -> void:
	var kept := PlayerProfiles._doc()
	PlayerProfiles.all()
	PlayerProfiles.by_name("Alice")
	assert_same(PlayerProfiles._doc(), kept)


func test_a_damaged_file_that_will_not_move_aside_is_not_written_over() -> void:
	var file := FileAccess.open(PlayerProfiles.file, FileAccess.WRITE)
	file.store_string("not a players file")
	file.close()
	assert_true(PlayerProfiles.damaged())
	# The folder takes nothing new: the file can be neither moved nor copied.
	var folder := ProjectSettings.globalize_path(_folder)
	if OS.has_feature("windows"):
		pass_test("the folder's leave is asked for on Unix")
		return
	FileAccess.set_unix_permissions(folder, 0x140)   # r-x: 0500
	var probe := FileAccess.open(_folder.path_join("probe"), FileAccess.WRITE)
	if probe != null:
		probe.close()
		FileAccess.set_unix_permissions(folder, 0x1C0)
		pass_test("this account writes anywhere")
		return
	var ok := PlayerProfiles.save_bytes(PlayerProfiles.file, "{}".to_utf8_buffer(), PackedByteArray(), true)
	FileAccess.set_unix_permissions(folder, 0x1C0)
	assert_false(ok, "said")
	assert_eq(FileAccess.get_file_as_string(PlayerProfiles.file), "not a players file", "and left as it was")
	assert_false(FileAccess.file_exists(PlayerProfiles.file + ".bad"))


func test_a_damaged_file_is_set_aside_as_before() -> void:
	var file := FileAccess.open(PlayerProfiles.file, FileAccess.WRITE)
	file.store_string("not a players file")
	file.close()
	assert_true(PlayerProfiles.save_bytes(PlayerProfiles.file, "{}".to_utf8_buffer(), PackedByteArray(), true))
	assert_eq(FileAccess.get_file_as_string(PlayerProfiles.file + ".bad"), "not a players file")
	assert_eq(FileAccess.get_file_as_string(PlayerProfiles.file), "{}")


func test_the_seats_remembered_follow_a_rename() -> void:
	var keys: Array[String] = []
	for pid in 2: keys.append(SetupScreen.REMEMBER_PREFIX + "name_%d" % pid)
	assert_eq(Array(keys), Array(PlayerProfiles.SEAT_KEYS), "Magic Battle's own keys")
	var bob := String(PlayerProfiles.add("Bob", "R")["profile"]["id"])
	Settings.set_value(keys[0], "Alice")
	Settings.set_value(keys[1], "Bob")
	assert_eq(PlayerProfiles.rename(bob, "Bobby"), "")
	assert_eq(str(Settings.get_value(keys[1], "")), "Bobby", "seat 2 is still that player's")
	assert_eq(str(Settings.get_value(keys[0], "")), "Alice", "and seat 1 as it was")
	assert_eq(PlayerProfiles.rename(bob, "Alice"), "Alice is already a player.")
	assert_eq(str(Settings.get_value(keys[1], "")), "Bobby", "a name refused changes no seat")
	for key in keys: Settings.clear_value(key)

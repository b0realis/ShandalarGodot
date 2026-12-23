extends GutTest
## ARCANE INK'S NEW READS (the owner's seven additions, 2026-12-22): what the
## wells pay for, the ink earned in all, the cards new since the Collection
## was last opened, and the collection by set.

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
	_folder = "user://c1222d_ink_" + Crypto.new().generate_random_bytes(6).hex_encode()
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


func test_what_the_wells_pay_for() -> void:
	assert_eq(ArcaneInk.affords(_alice), "")
	ArcaneInk.grant(_alice, {"W": 14, "U": 14, "B": 14, "R": 14})
	assert_eq(ArcaneInk.affords(_alice), "", "56 in all, no 15 of one")
	ArcaneInk.grant(_alice, {"W": 1})
	assert_eq(ArcaneInk.affords(_alice), ArcaneInk.AFFORDS_CARD)
	ArcaneInk.grant(_alice, {"G": 3})
	assert_eq(ArcaneInk.affords(_alice), ArcaneInk.AFFORDS_BOOSTER, "60 in any mix")
	assert_eq(ArcaneInk.affords(""), "", "a guest")
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_eq(ArcaneInk.affords(_alice), "", "players off")


func test_the_reads_give_copies() -> void:
	ArcaneInk.grant(_alice, {"W": 20})
	ArcaneInk.ink_of(_alice)["W"] = 999
	ArcaneInk.earned_of(_alice)["W"] = 999
	assert_eq(int(ArcaneInk.ink_of(_alice)["W"]), 20)
	assert_eq(int(ArcaneInk.earned_of(_alice)["W"]), 0, "given, not earned")


func test_a_first_copy_is_new_until_it_is_seen() -> void:
	ArcaneInk.grant(_alice, {"W": 30, "U": 30, "B": 30, "R": 30, "G": 30})
	var found := {}
	var one := ArcaneInk.reveal_card(_alice, "R")
	found[one["card"]] = true
	for card in ArcaneInk.open_booster(_alice, {"W": 20, "U": 20, "B": 20})["cards"]: found[card["card"]] = true
	assert_eq(ArcaneInk.fresh_of(_alice).size(), found.size())
	ArcaneInk.read_again()
	assert_eq(ArcaneInk.fresh_of(_alice).size(), found.size(), "kept in the file")
	ArcaneInk.seen(_alice, [one["card"], "Not A Card"])
	assert_false(ArcaneInk.fresh_of(_alice).has(one["card"]))
	assert_eq(ArcaneInk.fresh_of(_alice).size(), found.size() - 1, "the others still new")
	var writes := FileAccess.get_modified_time(ArcaneInk.file_of(_alice))
	var bytes := FileAccess.get_file_as_bytes(ArcaneInk.file_of(_alice))
	ArcaneInk.seen(_alice, [one["card"]])
	assert_eq(FileAccess.get_file_as_bytes(ArcaneInk.file_of(_alice)), bytes, "nothing new seen: nothing written (%d)" % writes)


func test_the_starters_cards_are_not_new() -> void:
	assert_false((ArcaneInk.grant_starter(_alice)["cards"] as Array).is_empty())
	assert_eq(ArcaneInk.fresh_of(_alice), {})


func test_a_gift_card_is_new() -> void:
	ArcaneInk.welcome_back(_alice)
	ArcaneInk.now_unix += 3 * ArcaneInk.DAY
	var gift := ArcaneInk.welcome_back(_alice)
	assert_eq((gift["cards"] as Array).size(), 1)
	assert_true(ArcaneInk.fresh_of(_alice).has(gift["cards"][0]))


func test_an_older_file_and_a_strange_one_read_whole() -> void:
	ArcaneInk._give_cards(_alice, ["Terror"])
	var path := ArcaneInk.file_of(_alice)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_eq(data["fresh"], [], "written")
	for strange: Variant in [null, "nope", 12, [3, "Not Owned", "Terror", null, {"a": 1}]]:
		if strange == null: data.erase("fresh")
		else: data["fresh"] = strange
		FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))
		ArcaneInk.read_again()
		assert_eq(ArcaneInk.fresh_of(_alice), {"Terror": true} if strange is Array else {}, str(strange))
		assert_eq(int(ArcaneInk.of(_alice)["collection"]["Terror"]), 1)


func test_the_collection_by_set_adds_up() -> void:
	ArcaneInk._give_cards(_alice, ["Shivan Dragon", "Shivan Dragon", "Juzám Djinn", "Not A Card"])
	var progress := ArcaneInk.progress(_alice)
	assert_eq(int(progress["found"]), 2, "each once; one the game does not hold is in neither number")
	var found := 0
	var whole := 0
	for one in progress["sets"]:
		found += int(one["found"])
		whole += int(one["whole"])
		assert_gt(int(one["whole"]), 0, String(one["code"]))
		if one["code"] == "arn": assert_eq(int(one["found"]), 1)
	assert_eq(found, 2)
	assert_eq(whole, int(progress["whole"]))
	assert_eq(whole, (ArcaneInk.pool()["rarity"] as Dictionary).size(), "the cards that can be discovered")

extends GutTest
## ARCANE INK — A MATCHUP RESTED A DAY EARNS MORE AGAIN, AND NOTHING IS SAID
## THAT WAS NOT WRITTEN (the bug campaign of 2026-12-22, bink-2, bink-4).
## Help: "the same deck against the same deck earns less each time, never
## under 1; a matchup left alone for a day earns more again." The count of a
## matchup had no ceiling, so a matchup played thirty times earned 1 for
## three more weeks whatever it rested; a duel that earns the floor now adds
## nothing to it. The gifts of time were announced when the ink file could not be
## written, and the older duels "counted" when the record book was not.

const DAY := 86400
const START := 1_800_000_000
const GREEN := ["Grizzly Bears", "Grizzly Bears", "Llanowar Elves", "Forest"]
const RED := ["Lightning Bolt", "Shivan Dragon", "Mountain"]

var _folder := ""
var _alice := ""
var _was: Variant = null


func before_each() -> void:
	_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1222b_bink_ink_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = START
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 1222
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])


func after_each() -> void:
	if _was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _was)
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _duel(result: String) -> int:
	ArcaneInk.award({"id": _alice, "kind": "battle", "result": result, "at": "2026-12-22T10:00:00Z",
		"cards": GREEN, "against": RED, "conceded": false})
	var earned := 0
	var ink: Dictionary = ArcaneInk.last_award(_alice)["ink"]
	for color in ink: earned += int(ink[color])
	return earned


func _key() -> String:
	return "%s:%s" % [ArcaneInk.deck_identity(GREEN), ArcaneInk.deck_identity(RED)]


## The matchup's kept count, as the file has it.
func _kept_count() -> int:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ArcaneInk.file_of(_alice)))
	return int(doc["matchups"][_key()][0])


## The write of [param path] fails while this folder holds its pending
## file's name ([method Settings.pending_path]).
func _block(path: String) -> String:
	var pending := Settings.pending_path(path)
	DirAccess.make_dir_recursive_absolute(pending)
	return pending


# --------------------------------------------- the matchup's count --

func test_a_matchup_played_a_lot_earns_more_again_after_a_days_rest() -> void:
	for i in 30: _duel("won")
	assert_eq(_duel("won"), ArcaneInk.FLOOR_INK, "played over and over: the floor")
	ArcaneInk.now_unix += DAY + 60
	assert_eq(_duel("won"), 2, "left alone for a day, it earns more again")
	assert_true(bool(ArcaneInk.last_award(_alice)["declined"]), "still less than in full, and said so")
	assert_eq(_duel("won"), ArcaneInk.FLOOR_INK, "and played again at once, the floor again")


func test_a_long_rest_earns_in_full_however_much_was_played() -> void:
	for i in 60: _duel("lost")
	ArcaneInk.now_unix += 6 * DAY + 60
	assert_eq(_duel("won"), ArcaneInk.WIN_INK, "six days' rest from the floor: in full")
	assert_false(bool(ArcaneInk.last_award(_alice)["declined"]))


func test_the_count_stops_where_the_floor_is_reached() -> void:
	for i in 40: _duel("won")
	var kept := _kept_count()
	assert_eq(kept, 8, "the ninth duel of a matchup is the first whose win earns the floor")
	assert_eq(ArcaneInk.earned_for(ArcaneInk.WIN_INK, kept), ArcaneInk.FLOOR_INK, "kept at the floor")
	assert_gt(ArcaneInk.earned_for(ArcaneInk.WIN_INK, kept - 1), ArcaneInk.FLOOR_INK,
		"and no higher: a day's rest always shows")


func test_a_matchup_only_lost_earns_more_again_after_a_days_rest_too() -> void:
	var losses: Array = []
	for i in 20: losses.append(_duel("lost"))
	assert_eq(losses.slice(0, 7), [4, 4, 4, 3, 2, 1, 1])
	assert_eq(_kept_count(), 5, "a loss that earns the floor adds nothing to the count")
	ArcaneInk.now_unix += DAY + 60
	assert_eq(_duel("lost"), 2, "the day after, a loss earns more again")
	assert_eq(_duel("lost"), ArcaneInk.FLOOR_INK)


func test_wins_after_many_losses_still_decline_to_the_floor() -> void:
	for i in 20: _duel("lost")
	var wins: Array = []
	for i in 5: wins.append(_duel("won"))
	assert_eq(wins, [3, 2, 2, 1, 1], "the count goes on where the losses left it")
	assert_eq(_kept_count(), 8, "and stops where a win earns the floor")


func test_the_awards_of_a_row_of_duels_are_as_they_were() -> void:
	var wins: Array = []
	for i in 12: wins.append(_duel("won"))
	assert_eq(wins, [10, 10, 10, 7, 5, 3, 2, 2, 1, 1, 1, 1])
	ArcaneInk.now_unix += 40 * DAY
	var losses: Array = []
	for i in 8: losses.append(_duel("lost"))
	assert_eq(losses, [4, 4, 4, 3, 2, 1, 1, 1])


func test_a_count_an_older_file_kept_higher_is_read_at_the_ceiling() -> void:
	_duel("won")
	var path := ArcaneInk.file_of(_alice)
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	doc["matchups"][_key()] = [500, START]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc))
	file.close()
	ArcaneInk.read_again()
	assert_eq(_duel("won"), ArcaneInk.FLOOR_INK, "500 duels of it: the floor today")
	ArcaneInk.now_unix += DAY + 60
	assert_eq(_duel("won"), 2, "and more again tomorrow, not in 490 days")


# ------------------------------------ nothing said that was not written --

func test_the_gifts_of_time_are_not_announced_when_they_could_not_be_written() -> void:
	ArcaneInk.welcome_back(_alice)      # the first visit starts the clock
	ArcaneInk.now_unix += 4 * DAY
	var pending := _block(ArcaneInk.file_of(_alice))
	assert_eq(ArcaneInk.welcome_back(_alice), {"days": 0, "ink": {}, "cards": []}, "not written: not said")
	DirAccess.remove_absolute(pending)
	ArcaneInk.read_again()
	var shown := ArcaneInk.of(_alice)
	assert_eq(shown["ink"], {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0})
	assert_eq(int(shown["cards"]), 0)
	var gifts := ArcaneInk.welcome_back(_alice)
	assert_eq(int(gifts["days"]), 4, "still owed: the clock did not move")
	assert_eq(gifts["ink"], {"W": 3, "U": 3, "B": 3})
	assert_eq((gifts["cards"] as Array).size(), 1)
	assert_eq(int(ArcaneInk.of(_alice)["ink"]["W"]), 3, "and kept this time")
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), 1)


func test_older_duels_are_not_said_counted_when_the_book_could_not_be_written() -> void:
	var found := [{"rec": "20261201T100000Z-0123456789abcdef01234567.mpn", "seat": 0, "them": "HAL 9000",
		"at": "2026-12-01T10:00:00Z", "result": "won"}]
	var pending := _block(DuelRecordBook.file)
	assert_eq(DuelRecordBook.take_older(_alice, found), 0, "not written: none counted")
	DirAccess.remove_absolute(pending)
	DuelRecordBook.read_again()
	assert_eq(DuelRecordBook.total_of(_alice), [0, 0, 0, 0])
	assert_eq(String(DuelRecordBook.book_of(_alice)["older"]), "", "and the offer is still to make")
	assert_eq(DuelRecordBook.take_older(_alice, found), 1)
	assert_eq(DuelRecordBook.total_of(_alice), [1, 0, 0, 0])
	assert_eq(String(DuelRecordBook.book_of(_alice)["older"]), "asked")

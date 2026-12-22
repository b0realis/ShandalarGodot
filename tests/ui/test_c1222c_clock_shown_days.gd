extends GutTest
## THE RECORD PAGE AND PAST GAMES SHOW THE PLAYER'S OWN DAY AND HOUR (the
## owner, 2026-12-22: "Yes" to "Should they switch to the computer's local
## day?"). The files keep UTC; the screens read them through [LocalClock].


func after_each() -> void:
	LocalClock.fixed_bias = 0   # the suite's clock (tests/support/pin_calendar.gd)


func _row(at: String) -> Dictionary:
	return {"result": "won", "them": "HAL 9000", "at": at, "level": "", "deck": "Big Green", "kind": "duel"}


func test_a_game_on_a_players_page_is_dated_by_the_players_day() -> void:
	LocalClock.fixed_bias = -300
	assert_eq(ProfileRecordScreen.game_words(_row("2026-12-18T01:00:00Z")), "Won · HAL 9000 · Dec 17",
		"played at eight in the evening of the 17th, five hours west")
	assert_string_contains(ProfileRecordScreen.game_tooltip(_row("2026-12-18T01:00:00Z")), "December 17, 2026")
	LocalClock.fixed_bias = 60
	assert_eq(ProfileRecordScreen.game_words(_row("2026-12-17T23:30:00Z")), "Won · HAL 9000 · Dec 18",
		"played half past midnight on the 18th, an hour east")
	assert_string_contains(ProfileRecordScreen.game_tooltip(_row("2026-12-17T23:30:00Z")), "December 18, 2026")
	LocalClock.fixed_bias = 0
	assert_eq(ProfileRecordScreen.game_words(_row("2026-12-17T23:30:00Z")), "Won · HAL 9000 · Dec 17", "on UTC as it was")
	assert_eq(ProfileRecordScreen.game_words(_row("")), "Won · HAL 9000", "with no day to say")


func test_the_record_says_since_which_day_on_the_players_clock() -> void:
	LocalClock.fixed_bias = -480
	var book := DuelRecordBook.blank()
	book["total"] = [2, 1, 0, 0]
	book["since"] = "2026-12-22T03:00:00Z"
	var view := DuelRecordView.new()
	view.book = book
	add_child_autofree(view)
	var said: Array[String] = []
	for label in view.find_children("*", "Label", true, false): said.append((label as Label).text)
	assert_has(said, "3 duels since December 21, 2026", "seven in the evening of the 21st on the west coast")


func test_past_games_names_a_recording_by_the_players_day_and_hour() -> void:
	LocalClock.fixed_bias = 60
	assert_eq(MpnPlayer.listed_name("user://mpn/20261216T195211Z-0a1b2c.mpn"), "2026-12-16 20:52:11")
	assert_eq(MpnPlayer.listed_name("user://mpn/20261231T233000Z-0a1b2c.mpn"), "2027-01-01 00:30:00", "over the year's end")
	LocalClock.fixed_bias = -480
	assert_eq(MpnPlayer.listed_name("user://mpn/20261217T030000Z-0a1b2c.mpn"), "2026-12-16 19:00:00")
	var entry := {"paths": ["user://mpn/20261217T030000Z-0a1b2c.mpn"], "players": ["Alice", "Bob"]}
	assert_eq(PastGamesScreen.lone_words(entry), "Alice vs Bob · 12-16 19:00:00")
	LocalClock.fixed_bias = 0
	assert_eq(MpnPlayer.listed_name("user://mpn/20261216T195211Z-0a1b2c.mpn"), "2026-12-16 19:52:11", "on UTC as it was")


func test_a_name_that_is_no_time_is_shown_as_it_was() -> void:
	LocalClock.fixed_bias = 60
	assert_eq(MpnPlayer.listed_name("user://mpn/20261340T999999Z-x.mpn"), "2026-13-40 99:99:99", "no time that exists: as written")
	assert_eq(MpnPlayer.listed_name("user://mpn/import-my game.mpn"), "import-my game.mpn", "another file's name")
	assert_eq(MpnPlayer.listed_name("user://mpn/abcdefghTijklmnZ-x.mpn"), "abcd-ef-gh ij:kl:mn", "as it was")
	assert_engine_error_count(0)

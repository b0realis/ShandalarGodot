extends GutTest
## A DUEL'S DAY IS THE DAY ON THE PLAYER'S OWN CLOCK (the owner,
## 2026-12-22). A duel's time is kept in UTC and was shown as written: an
## evening's duel in the Americas was dated the next day. The lead asked
## whether the record page and Past Games should "switch to the computer's
## local day"; the owner: "Yes". [LocalClock] is the one place a kept time
## becomes a shown one; what is kept stays UTC.


func after_each() -> void:
	LocalClock.fixed_bias = 0   # the suite's clock (tests/support/pin_calendar.gd)


func test_a_utc_time_is_moved_onto_the_clock() -> void:
	assert_eq(LocalClock.at("2026-12-18T23:10:05Z", 60), "2026-12-19T00:10:05", "an hour east: the next day")
	assert_eq(LocalClock.at("2026-12-19T01:00:00Z", -300), "2026-12-18T20:00:00", "five hours west: the evening before")
	assert_eq(LocalClock.at("2026-12-18T23:10:05Z", 0), "2026-12-18T23:10:05", "on UTC itself, without the Z")
	assert_eq(LocalClock.at("2026-12-31T23:30:00Z", 60), "2027-01-01T00:30:00", "over the year's end")
	assert_eq(LocalClock.at("2028-02-28T23:30:00Z", 60), "2028-02-29T00:30:00", "into a leap day")
	assert_eq(LocalClock.at("2027-03-01T00:30:00Z", -60), "2027-02-28T23:30:00", "back into February")
	assert_eq(LocalClock.at("2026-06-15T12:00:00Z", 345), "2026-06-15T17:45:00", "a zone of three quarters")


func test_what_is_no_whole_utc_time_comes_back_as_written() -> void:
	for words: String in ["", "2026-12-18", "2026-12-18T23:10:05", "2026-12-18 23:10:05Z", "not a time",
			"2026-12-18T23:10:05+01:00", "2026-02-31T00:00:00Z", "2027-02-29T00:00:00Z", "2026-13-01T00:00:00Z",
			"2026-00-10T00:00:00Z", "2026-12-00T00:00:00Z", "2026-12-18T24:00:00Z", "2026-12-18T23:60:00Z",
			"2026-12-18T23:10:60Z", "+026-12-18T23:10:05Z", "2026-1 -18T23:10:05Z", "1969-12-31T23:59:59Z",
			"2026-12-18T23:10:05ZZ", "２０２６-12-18T23:10:05Z"]:
		assert_false(LocalClock.is_utc(words), "no whole UTC time: \"%s\"" % words)
		assert_eq(LocalClock.at(words, 60), words, "as written: \"%s\"" % words)
	assert_true(LocalClock.is_utc("2028-02-29T23:59:59Z"), "a leap day is a day")
	assert_true(LocalClock.is_utc("1970-01-01T00:00:00Z"))
	assert_engine_error_count(0)   # never handed to the engine's own reader, which would say so


func test_a_wild_zone_is_cut_to_the_widest_there_is() -> void:
	assert_eq(LocalClock.at("2026-06-15T12:00:00Z", 1000000), LocalClock.at("2026-06-15T12:00:00Z", 18 * 60))
	assert_eq(LocalClock.at("2026-06-15T12:00:00Z", -1000000), LocalClock.at("2026-06-15T12:00:00Z", -18 * 60))


func test_the_clock_is_the_systems_unless_one_is_pinned() -> void:
	assert_eq(LocalClock.bias(), 0, "the suite pins UTC")
	LocalClock.fixed_bias = 90
	assert_eq(LocalClock.bias(), 90)
	assert_eq(LocalClock.local("2026-12-18T23:10:05Z"), "2026-12-19T00:40:05")
	LocalClock.fixed_bias = LocalClock.SYSTEM
	assert_eq(LocalClock.bias(), int(Time.get_time_zone_from_system().get("bias", 0)), "the system's own")
	assert_eq(LocalClock.bias(), LocalClock.system_bias())


func test_the_days_of_a_month() -> void:
	assert_eq(LocalClock.days_in(2026, 2), 28)
	assert_eq(LocalClock.days_in(2028, 2), 29)
	assert_eq(LocalClock.days_in(2100, 2), 28, "a century is no leap year")
	assert_eq(LocalClock.days_in(2000, 2), 29, "but every fourth century is")
	assert_eq(LocalClock.days_in(2026, 4), 30)
	assert_eq(LocalClock.days_in(2026, 12), 31)


func test_the_record_book_words_a_day_on_the_players_clock() -> void:
	LocalClock.fixed_bias = -300
	assert_eq(DuelRecordBook.date_words("2026-12-19T01:00:00Z"), "December 18, 2026", "an evening's duel in the Americas is that evening's")
	LocalClock.fixed_bias = 60
	assert_eq(DuelRecordBook.date_words("2026-12-18T23:30:00Z"), "December 19, 2026", "a duel after midnight an hour east is that day's")
	assert_eq(DuelRecordBook.date_words("2026-12-18T12:00:00Z"), "December 18, 2026")
	assert_eq(DuelRecordBook.date_words("2026-12-18"), "December 18, 2026", "a bare day is the day written")
	assert_eq(DuelRecordBook.date_words("2026-12-18T23:30:00"), "December 18, 2026", "a time with no Z is the day written")
	assert_eq(DuelRecordBook.date_words(""), "")
	assert_eq(DuelRecordBook.date_words("soon"), "")
	assert_eq(DuelRecordBook.day_words("2026-12-18T23:30:00Z"), "December 18, 2026", "day_words: as written, whatever the clock")

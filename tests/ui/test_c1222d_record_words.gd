extends GutTest
## THE RECORD'S LAST DUELS AND ITS NOTE (bug campaign 2026-12-22): a chip's
## tooltip says the day on the player's own clock, not the file's UTC time,
## and the note names the LAN duels among those not counted.


func after_each() -> void:
	LocalClock.fixed_bias = 0   # the suite's clock (tests/support/pin_calendar.gd)


func _view(duel: Dictionary) -> DuelRecordView:
	var book := DuelRecordBook.blank()
	DuelRecordBook.add(book, duel)
	var view := DuelRecordView.new()
	view.book = book
	add_child_autofree(view)
	return view


func _tips(view: Node) -> Array:
	return view.find_children("*", "PanelContainer", true, false).map(func(c: Control) -> String: return c.tooltip_text) \
		.filter(func(tip: String) -> bool: return tip != "")


func test_a_chip_says_the_players_own_day() -> void:
	var duel := {"at": "2026-12-22T23:30:00Z", "kind": "battle", "them": "HAL", "level": "Wizard", "result": "won"}
	LocalClock.fixed_bias = 60
	assert_eq(_tips(_view(duel)), ["December 23, 2026 · HAL (Wizard) · Magic Battle · won"])
	LocalClock.fixed_bias = -300
	assert_eq(_tips(_view(duel)), ["December 22, 2026 · HAL (Wizard) · Magic Battle · won"])
	duel["at"] = ""
	duel["result"] = "left"
	assert_eq(_tips(_view(duel)), ["HAL (Wizard) · Magic Battle · left unfinished"], "no day, no empty place for it")


func test_the_note_says_lan_duels_are_not_counted() -> void:
	var said := _view({"at": "", "kind": "battle", "them": "HAL", "result": "won"})._note_words()
	for word in ["LAN", "Test hands", "Try out"]: assert_string_contains(said, word)


func test_past_games_says_when_a_game_began_on_the_players_clock() -> void:
	LocalClock.fixed_bias = 60
	assert_eq(PastGamesScreen.started_words("2026-12-31T23:30:00Z"), "2027-01-01 00:30:00")
	assert_eq(PastGamesScreen.started_words("yesterday"), "yesterday", "no time: as written")
	assert_eq(PastGamesScreen.started_words("2026-12-31"), "2026-12-31")

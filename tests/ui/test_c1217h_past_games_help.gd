extends GameTest
## THE HELP HAS A PAST GAMES PAGE (the owner, 2026-12-17: "Yes do it"):
## the game records and their player, in a chapter of their own before the
## abilities. Every button, key and speed the page names is read here off
## the screens that show them, so a name changed there breaks this test as
## well as the Help.

const Group := preload("res://tests/unit/test_c1217m_mmatch_group.gd")
const TITLE := "Past Games — watching a duel again"

var folder := ""


func before_each() -> void:
	super.before_each()
	folder = ProjectSettings.globalize_path("user://c1217h_past_games_help_" + MpnArchive.new_id())
	DirAccess.make_dir_recursive_absolute(folder)


func after_each() -> void:
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP):
		popup.queue_free()
	Group._remove(folder)
	super.after_each()


## The page's words in one string.
func _page() -> String:
	for page in HelpPages.pages():
		if String(page["title"]) == TITLE:
			var parts := PackedStringArray()
			for block in page["blocks"]:
				parts.append(String(block.get("text", "")))
			return "\n".join(parts)
	fail_test("no Help page titled %s" % TITLE)
	return ""


func _index() -> int:
	var pages := HelpPages.pages()
	for i in pages.size():
		if String(pages[i]["title"]) == TITLE:
			return i
	return -1


func _buttons(node: Node) -> Dictionary:
	var out := {}
	for button in node.find_children("*", "BaseButton", true, false):
		if button is Button:
			out[(button as Button).text] = true
	return out


## A best of three Alice wins 2–1.
func _match() -> void:
	var minute := 0
	for game in [[1, "1-0"], [2, "0-1"], [3, "1-0"]]:
		minute += 1
		Group._put(folder.path_join("20261217T10%02d00Z-%s.mpn" % [minute, MpnArchive.new_id()]),
			Group.record_text("bo3", game[0], "Alice", "Bob", game[1],
				"2026-12-17T10:0%d:00Z" % game[0], "2026-12-17T10:00:00Z").to_utf8_buffer())


func _screen() -> PastGamesScreen:
	var screen := PastGamesScreen.new()
	screen.archive_directory = folder
	screen.size = Vector2(1280, 800)
	add_child_autofree(screen)
	return screen


func test_the_page_is_its_own_chapter_before_the_abilities() -> void:
	var at := _index()
	assert_gt(at, 0, "the page is in the Help")
	var pages := HelpPages.pages()
	var contents: Array = pages[0]["blocks"]
	var heading := -1
	for i in contents.size():
		if contents[i].get("kind") == HelpPages.HEADING and contents[i].get("text") == "Game records":
			heading = i
	assert_gt(heading, 0, "Contents has the chapter Game records")
	if heading > 0:
		# Since 2026-12-18 the chapter has a second page, Players and your
		# record, after this one.
		var entries: Array = contents[heading + 1].get("entries", [])
		assert_eq(entries.size(), 2)
		if not entries.is_empty():
			assert_eq(int(entries[0]["page"]), at, "its first page is this one")
	var next: Dictionary = contents[heading + 2] if heading > 0 and heading + 2 < contents.size() else {}
	assert_eq(next.get("text", ""), "Abilities and card effects",
		"the abilities stay the final chapter, right after this one")


func test_the_words_past_games_and_game_records_lead_to_the_page() -> void:
	var at := _index()
	var found := {}
	for link: Dictionary in HelpPages.link_targets(HelpPages.pages()):
		if String(link["phrase"]) in ["Past Games", "game records"]:
			found[String(link["phrase"])] = int(link["page"])
	assert_eq(found, {"Past Games": at, "game records": at})


func test_the_options_button_is_named_as_options_names_it() -> void:
	var screen: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var button := screen.find_child("ViewPastGames", true, false) as Button
	assert_not_null(button)
	if button != null:
		assert_string_contains(_page(), "Options › " + button.text)


func test_every_button_named_is_one_past_games_shows() -> void:
	_match()
	var screen := _screen()
	await get_tree().process_frame
	var shown := _buttons(screen)
	for name in ["Info", "Open MPN…", "Export…", "Watch duel", "Move list", "Delete", "Delete all",
			"Play", "< Turn", "Turn >", "<", ">", "|<", ">|", "By event"]:
		assert_true(shown.has(name), "Past Games shows %s" % name)
		assert_string_contains(_page(), name)
	screen._choose_game(0)
	assert_string_contains(screen._title.text, "match")
	assert_string_contains(_page(), screen._watch.text, "a match row's Watch")
	assert_string_contains(_page(), screen._export.text, "a match row's Export")
	assert_eq(screen._embedded._match_row.get_child(0).text, "Game", "the word beside the game buttons")
	screen.watch_duel()
	var player := screen._player
	assert_not_null(player)
	if player != null:
		for button in [player._info_button, player._export_button, player._history_button]:
			assert_true((button as Button).visible, "%s full screen" % (button as Button).text)
			assert_string_contains(_page(), (button as Button).text)
	await get_tree().process_frame


func test_the_speeds_and_the_log_key_are_the_players() -> void:
	var page := _page()
	for value in MpnPlayer.SPEEDS:
		assert_string_contains(page, MpnPlayer.speed_text(value))
	var key := Controls.key_text("duel_log")
	if key != Controls.UNBOUND:
		assert_string_contains(page, "its Log button or %s" % key)


func test_the_page_says_what_is_never_recorded() -> void:
	var page := _page()
	assert_string_contains(page, "Test hands duel is not recorded")
	assert_string_contains(page, "Try out menu")
	assert_string_contains(page, "%d recordings" % MpnArchive.KEEP_RECORDS)

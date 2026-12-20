extends GutTest
## THE PLAYERS ON SCREEN (campaign 2026-12-18, oprof): the title's strip
## above the set badges, the Players window (choose, add, rename, delete,
## the older duels), Magic Battle's player button beside each name (linked
## by picking, unlinked by typing, the same player twice refused), a
## player's record page, and Past Games' filter. Runs with and without the
## skin.

var _folder := ""
var _records := ""
var _alice := ""
var _bob := ""
var _profiles_was: Variant = null


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1218o_oprof_screens_" + Crypto.new().generate_random_bytes(6).hex_encode()
	_records = ProjectSettings.globalize_path(_folder.path_join("records"))
	DirAccess.make_dir_recursive_absolute(_records)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	SetupScreen.forget_choices()
	_alice = String(PlayerProfiles.add("Alice", "U")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	SetupScreen.forget_choices()
	_remove(ProjectSettings.globalize_path(_folder))


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


## A finished recording of [param names] in the test's folder: its path.
func _recording(names: Array, winner: int) -> String:
	var game := MtgGame.new()
	var filler: Array = []
	for k in 20: filler.append("Forest")
	game.setup(filler, filler, String(names[0]), String(names[1]), 20, 20, 11)
	game.start(0)
	var archive := MpnArchive.new()
	assert_true(archive.start(game, MpnArchive.metadata(game, "local", "", 1, names), _records))
	game.concede(1 - winner)
	archive.close()
	return archive.path


func test_the_strip_sits_just_above_the_set_badges_and_opens_the_players() -> void:
	var title: Control = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	await get_tree().process_frame
	var strip := get_tree().get_first_node_in_group(ProfileStrip.GROUP) as ProfileStrip
	assert_not_null(strip, "in its group")
	var corner := title.get_node("CatalogueCorner")
	assert_eq(strip.get_parent(), corner)
	assert_eq(strip.get_index() + 1, corner.get_node("CardPool").get_index(), "just above the badges")
	assert_eq(strip._name.text, "Guest")
	assert_eq(strip._emblem.letter, "")
	var window := strip.open_players()
	await get_tree().process_frame
	(window.find_child("Player_" + _alice, true, false) as Button).button_pressed = true
	assert_eq(PlayerProfiles.active_id(), _alice, "a row chosen plays now")
	assert_eq(strip._name.text, "Alice", "the strip follows")
	assert_eq(strip._emblem.letter, "U")
	(window.find_child("Guest", true, false) as Button).button_pressed = true
	assert_eq(PlayerProfiles.active_id(), "")
	assert_eq(strip._name.text, "Guest")
	assert_true((window.find_child("DeletePlayer", true, false) as Button).disabled, "nothing to delete for a guest")
	window.close()
	await get_tree().process_frame
	assert_false(is_instance_valid(window))


func test_the_players_window_adds_renames_and_deletes() -> void:
	var host := Control.new()
	add_child_autofree(host)
	var window := PlayersWindow.open(host)
	await get_tree().process_frame
	var rows := window.find_child("Players", true, false)
	assert_eq(rows.get_child_count(), 3, "the guest and two players")
	assert_string_contains(_text_of(rows.get_child(1)), "Player record: 0/0/0 (0%)")
	var asked := window.ask_add()
	var field := asked.find_child("NameField", true, false) as LineEdit
	field.text = "bob"
	(asked.find_child("Confirm", true, false) as Button).pressed.emit()
	assert_eq((asked.find_child("Why", true, false) as Label).text, "Bob is already a player.")
	field.text = "Carol"
	(asked.find_child("Emblem_G", true, false) as Button).button_pressed = true
	(asked.find_child("Confirm", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	var carol := PlayerProfiles.by_name("Carol")
	assert_eq(carol["emblem"], "G")
	assert_eq(PlayerProfiles.active_id(), carol["id"], "the player made plays now")
	assert_eq(rows.get_child_count(), 4)
	var renamed := window.ask_rename()
	(renamed.find_child("NameField", true, false) as LineEdit).text = "Caroline"
	(renamed.find_child("Confirm", true, false) as Button).pressed.emit()
	assert_eq(PlayerProfiles.by_id(carol["id"])["name"], "Caroline")
	var question := window.ask_delete()
	assert_string_contains(_text_of(question), PlayersWindow.delete_words("Caroline"))
	(question.find_child("Delete", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_true(PlayerProfiles.by_id(carol["id"]).is_empty())
	assert_eq(rows.get_child_count(), 3)
	window.close()


func test_a_new_player_is_offered_the_older_duels_of_their_name_once() -> void:
	var older := _recording(["Carol", "HAL 9000"], 0)
	var directory := GamePaths.records_folder()
	Settings.set_value(GamePaths.KEY_RECORDS, _records)
	var host := Control.new()
	add_child_autofree(host)
	var window := PlayersWindow.open(host)
	await get_tree().process_frame
	var asked := window.ask_add()
	(asked.find_child("NameField", true, false) as LineEdit).text = "Carol"
	(asked.find_child("Confirm", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var offer := UiChrome.open_popup(window)
	assert_not_null(offer)
	if offer != null:
		assert_string_contains(_text_of(offer), "1 older duel as Carol was found. Count it for Carol?")
		(offer.find_child("CountThem", true, false) as Button).pressed.emit()
	var carol := String(PlayerProfiles.by_name("Carol")["id"])
	assert_eq(DuelRecordBook.book_of(carol)["total"], [1, 0, 0, 0])
	assert_true(DuelRecordBook.game_names(carol).has(older.get_file()))
	Settings.clear_value(GamePaths.KEY_RECORDS)
	assert_eq(GamePaths.records_folder(), directory)
	window.close()


func test_magic_battle_links_a_seat_by_picking_and_unlinks_by_typing() -> void:
	PlayerProfiles.set_active(_alice)
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var buttons := screen._profile_buttons
	assert_eq(screen._name_edits[0].text, "Alice", "the player playing now sits in Seat 1")
	assert_eq(buttons[0].get_parent(), screen._name_edits[0].get_parent(), "the button is in the field's own row")
	assert_eq(buttons[0]._emblem.letter, "U")
	assert_eq(buttons[0].note.text, "Counted for Alice.")
	screen._apply_mode(SetupScreen.BattleMode.VS_AI)
	assert_false(buttons[1].visible, "the computer's seat has no player")
	screen._apply_mode(SetupScreen.BattleMode.HOTSEAT)
	assert_true(buttons[1].visible)
	buttons[1].pick(_bob)
	assert_eq(screen._name_edits[1].text, "Bob")
	assert_eq(buttons[1].note.text, "Counted for Bob.")
	screen._name_edits[1].text = "Dave"
	screen._name_edits[1].text_changed.emit("Dave")
	assert_eq(buttons[1]._emblem.letter, "", "another name: a guest")
	assert_eq(buttons[1].note.text, "A guest: not counted.")
	buttons[1].pick(_alice)
	assert_eq(buttons[1].note.text, "Alice is already in Seat 1.")
	screen._seed_edit.text = "7"
	assert_null(screen._build_config(), "the same player twice is refused")
	buttons[1].pick("")
	assert_eq(screen._name_edits[1].text, "Player 2", "a guest: the seat's own name back")
	var config := screen._build_config()
	assert_not_null(config)
	if config != null:
		assert_eq(config.player_names[0], "Alice")
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP): popup.queue_free()


func test_a_players_page_lists_their_games_and_opens_one_in_past_games() -> void:
	var mine := _recording(["Alice", "Bob"], 0)
	_recording(["Carol", "Dave"], 1)
	DuelRecordBook.count_all([{"id": _alice, "duel": {"kind": "hotseat", "them": "Bob", "person": "Bob",
		"deck": "White Knights", "result": "won", "rec": mine.get_file(), "at": "2026-12-17T10:00:00Z"}},
		{"id": _alice, "duel": {"kind": "battle", "them": "HAL 9000", "level": "Wizard", "result": "lost",
			"rec": "20261201T100000Z-000000000000000000000000.mpn", "at": "2026-12-01T10:00:00Z"}}])
	var host := Control.new()
	add_child_autofree(host)
	var page := ProfileRecordScreen.open(host, _alice, _records)
	await get_tree().process_frame
	var games := page.find_child("Games", true, false) as ItemList
	assert_eq(games.item_count, 1, "a game whose recording is gone is not listed")
	assert_eq(games.get_item_text(0), "Won · Bob · Dec 17")
	assert_string_contains(games.get_item_tooltip(0), "Deck: White Knights")
	var view := page.find_child("PlayerRecordScreen", false, false)
	assert_null(view)
	var record := page._view
	assert_eq(record.book["total"], [1, 1, 0, 0])
	var past := page.open_game(0) as PastGamesScreen
	await get_tree().process_frame
	assert_eq(past.player_filter, _alice)
	assert_eq(past._paths, [mine] as Array[String], "her games only")
	assert_eq(past.current_path, mine, "the game clicked is open")
	assert_true(past._delete_all.disabled, "Delete all waits for Everyone")
	assert_true(past._player_filter.visible)
	past.show_player("")
	assert_eq(past._paths.size(), 2, "everyone's")
	assert_false(past._delete_all.disabled)
	past.queue_free()
	await get_tree().process_frame
	var question := page.ask_clear()
	assert_string_contains(_text_of(question), ProfileRecordScreen.clear_words(2, 0))
	(question.find_child("ClearRecord", true, false) as Button).pressed.emit()
	assert_eq(DuelRecordBook.book_of(_alice)["total"], [0, 0, 0, 0])
	assert_eq(page._view.book["total"], [0, 0, 0, 0], "the page follows")
	assert_eq(games.item_count, 1, "the list of games stays")


func test_past_games_hides_the_filter_without_players() -> void:
	PlayerProfiles.delete(_alice)
	PlayerProfiles.delete(_bob)
	var past := PastGamesScreen.new()
	past.archive_directory = _records
	add_child_autofree(past)
	await get_tree().process_frame
	assert_false(past._player_filter.visible)


## Every label's words under [param node], joined.
func _text_of(node: Node) -> String:
	var said := PackedStringArray()
	for label in node.find_children("*", "Label", true, false): said.append((label as Label).text)
	return "\n".join(said)

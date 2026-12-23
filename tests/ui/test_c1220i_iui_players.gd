extends GutTest
## ARCANE INK ON THE PLAYERS' SCREENS (campaign 2026-12-20, iui): the
## Players window's "Collection…" (the Deck Builder on the player's
## collection, when it is offered) and "Inkwells…"; the player's record
## page's inks and collection line ("a reward record, like a wall of medals
## — it never limits which decks you can play") with the gifts of the time
## away; and the End of Duel window's one ink line — only for a duel this
## screen counted, and only the award of this very duel.

var _folder := ""
var _alice := ""
var _bob := ""
var _profiles_was: Variant = null


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1220i_iui_players_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 7
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	get_viewport().gui_release_focus()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return host


# ------------------------------------------------- the Players window --

func test_the_players_window_has_collection_and_inkwells_for_a_player() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(1)
	var collection := window.find_child("Collection", true, false) as Button
	var inkwells := window.find_child("Inkwells", true, false) as Button
	assert_not_null(collection)
	assert_not_null(inkwells)
	assert_eq(inkwells.text, "Inkwells…")
	assert_eq(collection.text, "Collection…")
	window.choose("")
	assert_true(inkwells.disabled, "a guest has no ink")
	assert_false(collection.visible, "nor a collection")
	window.choose(_alice)
	assert_false(inkwells.disabled)
	assert_true(collection.visible)
	var opened := window.open_inkwells()
	await _frames(1)
	assert_not_null(opened)
	assert_eq(opened.player_id, _alice)
	opened.close()
	window.close()


# ------------------------------------------------- the record page --

func test_the_record_page_shows_the_inks_the_collection_and_the_gifts() -> void:
	ArcaneInk._give_ink(_alice, {"G": 34, "W": 5})
	ArcaneInk._give_cards(_alice, ["Llanowar Elves", "Llanowar Elves", "Giant Growth"])
	ArcaneInk.welcome_back(_alice)
	ArcaneInk.now_unix += 2 * ArcaneInk.DAY + 5
	var page := ProfileRecordScreen.open(_host(), _alice, _folder)
	await _frames(2)
	var inks := page.find_child("Inks", true, false) as Control
	assert_not_null(inks)
	assert_eq((page.find_child("PageCount_G", true, false) as Label).text, str(int(ArcaneInk.of(_alice)["ink"]["G"])))
	var line := (page.find_child("CollectionLine", true, false) as Label).text
	assert_string_contains(line, "3 cards")
	assert_string_contains(line, "3 cards, 2 of %d different" % int(ArcaneInk.progress(_alice)["whole"]))
	assert_string_contains(line, "a reward record, like a wall of medals — it never limits which decks you can play")
	var gift := page.find_child("Gift", true, false) as Label
	assert_not_null(gift)
	assert_string_contains(gift.text, "While you were away (2 days):")
	var open := page.find_child("PageInkwells", true, false) as Button
	assert_not_null(open)
	open.pressed.emit()
	await _frames(1)
	assert_not_null(page.find_child("InkwellsWindow", true, false))
	page.queue_free()


func test_no_ink_on_the_page_with_the_players_switched_off() -> void:
	Settings.set_value(PlayerProfiles.SETTING, false)
	var page := ProfileRecordScreen.open(_host(), _alice, _folder)
	await _frames(2)
	assert_null(page.find_child("Inks", true, false))
	page.queue_free()


# ------------------------------------------------- the End of Duel line --

func _screen(names: Array, ai: Array) -> DuelScreen:
	var screen := autofree(DuelScreen.new()) as DuelScreen
	var config := DuelConfig.new()
	config.player_names[0] = String(names[0])
	config.player_names[1] = String(names[1])
	for pid in 2:
		if bool(ai[pid]): config.pilots[pid] = AiProfile.wizard()
	screen.config = config
	return screen


func _count(id: String, result: String, cards: Array, against: Array, conceded := false, at := "2027-01-15T08:00:00Z") -> void:
	DuelRecordBook.count_all([{"id": id, "duel": {"kind": "battle", "them": "HAL", "level": "Wizard", "deck": "Green",
		"rules": "Modern", "result": result, "rec": "", "at": at,
		"ink": {"cards": cards, "against": against, "conceded": conceded}}}])


func test_the_end_of_duel_line_says_this_duels_ink() -> void:
	var screen := _screen(["Alice", "HAL"], [false, true])
	var green := ["Llanowar Elves", "Grizzly Bears", "Giant Growth", "Forest"]
	_count(_alice, "won", green, ["Lightning Bolt"])
	screen.set_meta(DuelRecordBook.COUNTED_META, true)
	assert_eq(screen.ink_award_lines(), ["Alice: +10 green ink"])
	_count(_alice, "lost", green, ["Lightning Bolt"], true, "2027-01-15T08:10:00Z")
	assert_eq(screen.ink_award_lines(), ["Alice: a concession earns no ink"])


func test_the_line_splits_colors_and_says_the_decline() -> void:
	var screen := _screen(["Alice", "HAL"], [false, true])
	screen.set_meta(DuelRecordBook.COUNTED_META, true)
	var gold := ["Llanowar Elves", "Lightning Bolt"]
	_count(_alice, "won", gold, ["Counterspell"])
	assert_eq(screen.ink_award_lines(), ["Alice: +5 red ink, +5 green ink"])
	for i in ArcaneInk.FULL_DUELS + 4:
		_count(_alice, "lost", gold, ["Counterspell"], false, "2027-01-15T09:%02d:00Z" % i)
	var said := screen.ink_award_lines()
	assert_eq(said.size(), 1)
	assert_true(said[0].begins_with("Alice: +1 "), said[0])
	assert_true(said[0].ends_with("(you have played this matchup a lot)"), said[0])


func test_no_line_for_a_duel_this_screen_did_not_count_or_an_older_award() -> void:
	var screen := _screen(["Alice", "HAL"], [false, true])
	_count(_alice, "won", ["Llanowar Elves"], ["Lightning Bolt"])
	assert_eq(screen.ink_award_lines(), [], "not counted here: no line")
	screen.set_meta(DuelRecordBook.COUNTED_META, true)
	# A newer duel the book counted elsewhere leaves this award older than it.
	DuelRecordBook.count_all([{"id": _alice, "duel": {"kind": "shandalar", "them": "Troll", "deck": "", "rules": "Modern",
		"result": "won", "rec": "", "at": "2027-01-16T08:00:00Z"}}])
	assert_eq(screen.ink_award_lines(), [], "the award is not this duel's")
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_eq(screen.ink_award_lines(), [])


func test_hotseat_says_each_players_line() -> void:
	var screen := _screen(["Alice", "Bob"], [false, false])
	screen.set_meta(DuelRecordBook.COUNTED_META, true)
	DuelRecordBook.count_all([
		{"id": _alice, "duel": {"kind": "hotseat", "them": "Bob", "deck": "", "rules": "Modern", "result": "won",
			"rec": "", "at": "2027-01-15T08:00:00Z", "ink": {"cards": ["Llanowar Elves"], "against": ["Lightning Bolt"], "conceded": false}}},
		{"id": _bob, "duel": {"kind": "hotseat", "them": "Alice", "deck": "", "rules": "Modern", "result": "lost",
			"rec": "", "at": "2027-01-15T08:00:00Z", "ink": {"cards": ["Lightning Bolt"], "against": ["Llanowar Elves"], "conceded": false}}}])
	assert_eq(screen.ink_award_lines(), ["Alice: +10 green ink", "Bob: +4 red ink"])

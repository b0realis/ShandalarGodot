extends GutTest
## GITHUB ISSUE #59 (2027-01-01): a player made to play a creature's deck
## ("Why don't you try this deck!") could not see what was in it. `Your deck`
## in the opening window and on your own library's menu shows the list the
## duel began with ([DuelDeckList]); the Campaign Settings' "See a borrowed
## deck" leaves a borrowed one unseen.

const DECK := ["Mountain", "Mons's Goblin Raiders", "Mountain", "Lightning Bolt", "Mountain", "Juggernaut",
	"Goblin King", "Lightning Bolt", "Ironclaw Orcs", "Mountain", "Ankh of Mishra", "Badlands",
	"Mountain", "Mountain", "Ironclaw Orcs", "Mountain", "Mountain", "Mountain"]

var screen: DuelScreen = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func after_each() -> void:
	if screen != null and is_instance_valid(screen) and screen.mini_help_open():
		screen._mini_help.dismiss()
	screen = null
	await get_tree().process_frame


func _config() -> DuelConfig:
	var config := DuelConfig.new()
	config.decks = [DECK.duplicate(), ["Forest", "Grizzly Bears"]]
	for i in 20:
		(config.decks[1] as Array).append("Forest")
	config.deck_names = ["Sorcerer", "High Priest"]
	config.player_names = ["Hero", "High Priest"]
	config.pilots = [null, AiProfile.apprentice()]
	config.pace = 0.0
	config.rng_seed = 5900
	return config


func _table(config: DuelConfig) -> DuelScreen:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await wait_process_frames(2)
	return screen


## The opening window over [param table], asking its mulligan.
func _opening(table: DuelScreen, config: DuelConfig) -> OpeningHand:
	var game := MtgGame.new()
	game.setup(config.decks[0], config.decks[1], "Hero", "High Priest", 20, 20, 59)
	game.deal_opening_hands(7)
	var opening := OpeningHand.new()
	opening.forced_first = true
	opening.deck_readable = table._deck_readable
	opening.deck_asked.connect(table._open_deck)
	table.add_child(opening)
	opening.run(game, 0, func(pid: int) -> bool: return pid == 0)
	await wait_process_frames(2)
	return opening


func _labels(menu: PopupMenu) -> Array[String]:
	var out: Array[String] = []
	for i in menu.item_count:
		out.append(menu.get_item_text(i))
	return out


## The highest depth anything under [param node] is drawn at.
func _deepest(node: Node, above: int) -> int:
	var item := node as CanvasItem
	var here := above + item.z_index if item != null and item.z_as_relative else (item.z_index if item != null else above)
	var most := here
	for child in node.get_children():
		if not child is CardPreview:
			most = maxi(most, _deepest(child, here))
	return most


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		get_viewport().push_input(event)
	await get_tree().process_frame


# --------------------------------------------------------------- the list --

func test_the_list_is_by_kind_and_by_name_never_in_the_decks_order() -> void:
	var said: Array[String] = []
	for row in DuelDeckList.rows(DECK):
		said.append(String(row["heading"]) if row.has("heading") else "%d %s" % [int(row["count"]), row["name"]])
	assert_eq(said, ["Creatures (5)", "1 Goblin King", "2 Ironclaw Orcs", "1 Juggernaut", "1 Mons's Goblin Raiders",
		"Other spells (3)", "1 Ankh of Mishra", "2 Lightning Bolt", "Lands (10)", "1 Badlands", "9 Mountain"] as Array[String])
	var turned := DECK.duplicate()
	turned.reverse()
	assert_eq(DuelDeckList.rows(turned), DuelDeckList.rows(DECK), "the order of the deck says nothing")
	assert_eq(DuelDeckList.rows([]), [] as Array[Dictionary])


# ----------------------------------------------------------- the opening --

func test_the_opening_window_shows_your_deck_and_goes_on_asking() -> void:
	var config := _config()
	var table: DuelScreen = await _table(config)
	var opening: OpeningHand = await _opening(table, config)
	var window := opening.window()
	assert_eq(window.button_labels(), PackedStringArray(["Take mulligan", "Start the duel"]), "the answers as ever")
	var button := window.deck_button()
	assert_not_null(button)
	assert_eq(button.text, "Your deck")
	assert_eq(window._dialog.foot_buttons()[0], button, "first on the row")
	var start: Button = window._buttons[1]
	assert_true(start.has_focus(), "the keys still start on Start the duel")
	button.pressed.emit()
	await wait_process_frames(2)
	assert_true(table.mini_help_open())
	var list := table._mini_help as DuelDeckList
	assert_not_null(list)
	var words := list.shown_text()
	for line in ["Your deck: Sorcerer", "18 cards", "Creatures (5)", "2  Ironclaw Orcs", "9  Mountain"]:
		assert_string_contains(words, line)
	assert_false(words.contains("Grizzly Bears"), "nothing of the opponent's")
	assert_eq(list.shown_card(), "Goblin King", "the first card stands large")
	assert_gt(list.z_index, _deepest(window, 0), "over the window and the hand in it")
	assert_true(window.is_inside_tree() and window._pressed < 0, "the question waits")
	await _key(KEY_DOWN)
	assert_eq(list.shown_card(), "Ironclaw Orcs", "the arrows walk the list")
	await _key(KEY_ESCAPE)
	assert_false(table.mini_help_open(), "Escape closes it")
	assert_true(start.has_focus(), "and the keys are back on the answer")
	assert_true(window.press("Start the duel"))
	await wait_process_frames(2)


func test_every_row_on_the_opening_window_keeps_the_button() -> void:
	var window := OpeningWindow.new()
	add_child_autofree(window)
	window.offer_deck()
	window.offer_deck()
	for labels in [["Draw first", "Play first"], ["Take mulligan", "Start the duel"], ["Start the duel"]]:
		var answers: Array = []
		for i in labels.size():
			answers.append({"answer": i, "label": labels[i]})
		window.set_answers(answers)
		var foot := window._dialog.foot_buttons()
		assert_eq(foot.size(), labels.size() + 1, "%s and Your deck, once" % [labels])
		assert_eq((foot[0] as Button).text, "Your deck")
		# Left and Right go round the whole row.
		var here := foot[0] as Control
		for i in foot.size():
			here = here.get_node(here.focus_neighbor_right) as Control
			assert_eq(here, foot[(i + 1) % foot.size()])
	window.offer_deck(false)
	assert_null(window.deck_button())


func test_a_deck_played_unseen_has_no_button_and_no_row() -> void:
	var config := _config()
	config.decks_unseen[0] = true
	var table: DuelScreen = await _table(config)
	var opening: OpeningHand = await _opening(table, config)
	assert_null(opening.window().deck_button())
	table._open_library_menu(0, Vector2(300, 200))
	assert_eq(_labels(table._library_menu), ["Count library cards", "Help..."] as Array[String])
	table._library_menu.hide()
	table._open_deck(0)
	assert_false(table.mini_help_open())
	opening.window().press("Start the duel")
	await wait_process_frames(2)


# --------------------------------------------------------------- the duel --

func test_your_own_library_shows_your_deck_and_no_other() -> void:
	var table: DuelScreen = await _table(_config())
	table._open_library_menu(1, Vector2(300, 200))
	assert_eq(_labels(table._library_menu), ["Count library cards", "Help..."] as Array[String], "not the opponent's")
	table._library_menu.hide()
	table._open_deck(1)
	assert_false(table.mini_help_open(), "nor by any other way")
	table._open_library_menu(0, Vector2(300, 200))
	assert_eq(_labels(table._library_menu), ["Count library cards", "Your deck...", "Help..."] as Array[String])
	table._library_menu.hide()
	# Cards drawn and played change nothing of it.
	table.game.players[0].library.clear()
	table._library_menu.id_pressed.emit(DuelScreen.YOUR_DECK_ID)
	await wait_process_frames(2)
	assert_true(table.mini_help_open())
	assert_string_contains(table._mini_help.shown_text(), "18 cards, as the duel began.")
	assert_string_contains(table._mini_help.shown_text(), "9  Mountain")
	table._mini_help.dismiss()
	table._library_menu.id_pressed.emit(CardMenu.help_id(CardMenu.LIBRARY))
	assert_eq(table._mini_help.subject, HelpPages.MINI_LIBRARY, "and Help... is still the library's")


func test_the_list_stands_on_every_screen() -> void:
	var table: DuelScreen = await _table(_config())
	for room in [Vector2(1280, 800), Vector2(1706, 800), Vector2(480, 1040), Vector2(600, 960)]:
		table._open_deck(0)
		var list := table._mini_help as DuelDeckList
		list.set_anchors_preset(Control.PRESET_TOP_LEFT)
		list.size = room
		await wait_process_frames(2)
		var panel := Rect2(list._panel.position, list._panel.size)
		assert_true(Rect2(Vector2.ZERO, room).encloses(panel), "%s: %s" % [room, panel])
		assert_gt(list._list.size.y, 120.0, "%s: rows to read" % room)
		assert_gt(list._list.size.x, 200.0, "%s" % room)
		var face := Rect2(list._face_room.global_position, CardPreview.SIZE * list._face.scale)
		assert_false(face.intersects(list._list.get_global_rect()), "%s: the card clear of the list" % room)
		list.dismiss()
		await wait_process_frames(1)


# ---------------------------------------------------------- the adventure --

func _hero(hidden := false) -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Ysolde Starfall"
	setup.borrowed_deck_hidden = hidden
	var record := setup.resolve({})
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


func test_the_campaign_option_is_about_borrowed_decks_alone() -> void:
	for hidden in [false, true]:
		var hero := _hero(hidden)
		assert_eq(hero.borrowed_deck_hidden, hidden)
		var meeting := CreatureMeeting.meet(hero, 22, 3)
		CreatureMeeting.prepare_duel(hero, meeting)
		meeting["swap_row"] = 0
		assert_false(CreatureMeeting.duel_config(hero, meeting).decks_unseen[0], "their own deck")
		meeting["swap_row"] = 5
		var config := CreatureMeeting.duel_config(hero, meeting)
		assert_eq(config.decks_unseen, [hidden, false] as Array[bool])
		assert_eq(config.deck_names[0], CreatureBook.name_of(5), "and its name is the creature's")


func test_the_option_is_saved_and_an_old_save_may_see_it() -> void:
	var hero := _hero(true)
	var data := hero.to_dict()
	assert_true(AdventurePlayer.from_dict(data).borrowed_deck_hidden)
	(data["hero"] as Dictionary).erase("borrowed_deck_hidden")
	assert_false(AdventurePlayer.from_dict(data).borrowed_deck_hidden)

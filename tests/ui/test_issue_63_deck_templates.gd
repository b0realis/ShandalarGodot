extends GutTest
## GITHUB ISSUE #63 (2027-01-01): a player with more ideas than the three
## decks could write a deck out and had no way to bring it back. Save as
## template keeps the list with the saved decks; Load template builds it
## from the hero's own cards, names what is short and lets Undo put the old
## deck back ([AdventureBuilder]).

const TITLE := "Template Test 63"

var builder: AdventureBuilder


func before_each() -> void:
	builder = _open(_hero())
	await get_tree().process_frame


func after_each() -> void:
	for title in [TITLE, TITLE + " B"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DeckStore.path_for(title)))


## Deck 1: 2 Bears, 3 Forests, a Shapeshifter; a Serra Angel, 2 Plains and a
## Giant Growth in the bag.
func _hero() -> AdventurePlayer:
	var hero := AdventurePlayer.new()
	for row: Array in [["Grizzly Bears", 2, [0]], ["Forest", 3, [0]], ["Shapeshifter", 1, [0]],
			["Serra Angel", 1, []], ["Plains", 2, []], ["Giant Growth", 1, []]]:
		for i in int(row[1]):
			hero.cards.append({"card": row[0], "decks": (row[2] as Array).duplicate()})
	return hero


func _open(hero: AdventurePlayer, looking := false) -> AdventureBuilder:
	var out := AdventureBuilder.new()
	out.player = hero
	out.looking = looking
	add_child_autofree(out)
	return out


func _list(counts: Dictionary, title := TITLE) -> DeckModel:
	var model := DeckModel.new()
	model.deck_name = title
	for card_name: String in counts:
		for i in int(counts[card_name]):
			model.add_proxy(card_name) if not CardRegistry.has_card(card_name) else model.add(card_name)
	return model


func _button(words: String) -> Button:
	for dialog in builder.open_dialogs():
		for node in dialog.find_children("*", "Button", true, false):
			if (node as Button).text == words:
				return node
	return null


func _words() -> String:
	var out := PackedStringArray()
	for dialog in builder.open_dialogs():
		for node in dialog.find_children("*", "Label", true, false):
			out.append((node as Label).text)
	return "\n".join(out)


# ----------------------------------------------------------------- saving --

func test_a_deck_is_kept_and_built_again_in_another_slot() -> void:
	builder._run_command(AdventureBuilder.SAVE_TEMPLATE)
	var edit := builder.find_child("TemplateTitle", true, false) as LineEdit
	assert_not_null(edit, "the name is asked")
	edit.text = TITLE
	_button("OK").pressed.emit()
	assert_true(FileAccess.file_exists(DeckStore.path_for(TITLE)))
	assert_string_contains(builder._status_label.text, "%s is kept as a template: 6 cards." % TITLE)
	assert_ne(builder.deck.deck_name, TITLE, "the deck keeps its own name")
	await get_tree().process_frame
	builder._switch_slot(2)
	assert_eq(builder.deck.total(), 0, "control: an empty deck")
	builder._run_command(AdventureBuilder.LOAD_TEMPLATE)
	var row: Button = null
	for node in builder.open_dialogs()[0].find_children("*", "Button", true, false):
		if (node as Button).text.begins_with(TITLE):
			row = node
	assert_not_null(row, "it stands on the list")
	row.pressed.emit()
	assert_eq(builder.deck.counts, {"Grizzly Bears": 2, "Forest": 3, "Shapeshifter": 1})
	assert_eq(builder.deck.deck_name, TITLE)
	assert_eq(builder.open_dialogs().size(), 0, "whole: no window")
	assert_string_contains(builder._status_label.text, "is built: 6 cards.")
	builder.write_back()
	assert_eq(builder.player.cards[0]["decks"], [0, 2], "the same copies in both decks")
	assert_eq(builder.player.cards.size(), 10, "no card came with it")


func test_a_name_in_use_is_asked_about_and_a_shipped_one_refused() -> void:
	builder.keep_template(TITLE)
	builder._remove_one("Shapeshifter")
	builder.keep_template(TITLE)
	assert_string_contains(_words(), "already exists")
	_button("Cancel").pressed.emit()
	var report: Array = []
	assert_eq(DeckStore.load_deck(DeckStore.path_for(TITLE), report).total(), 6, "the old one kept")
	await get_tree().process_frame
	builder.keep_template(TITLE)
	_button("OK").pressed.emit()
	assert_eq(DeckStore.load_deck(DeckStore.path_for(TITLE), report).total(), 5, "written over")
	await get_tree().process_frame
	var shipped := DeckList.load_file(DeckStore.shipped_paths()[0], false, true).deck_name
	builder.keep_template(shipped)
	assert_eq((builder.find_child("TemplateTitle", true, false) as LineEdit).text, DeckStore.suggest_name(shipped))


# ---------------------------------------------------------------- loading --

func test_only_the_heros_cards_and_the_rest_is_named() -> void:
	var short := builder.build_template(_list({"Serra Angel": 3, "Plains": 2, "Black Lotus": 1, "No Such Card": 2}))
	assert_eq(builder.deck.counts, {"Serra Angel": 1, "Plains": 2})
	assert_eq(short["lacks"], {"Serra Angel": 2, "Black Lotus": 1, "No Such Card": 2})
	assert_string_contains(_words(), "%s: 3 of its 8 cards are in the deck." % TITLE)
	assert_string_contains(_words(), "Not in your bag: 1 Black Lotus, 2 No Such Card, 2 Serra Angel")
	_button("OK").pressed.emit()
	await get_tree().process_frame
	builder._run_command("Undo")
	assert_eq(builder.deck.counts, {"Grizzly Bears": 2, "Forest": 3, "Shapeshifter": 1}, "the old deck back")


func test_none_of_it_owned_leaves_the_deck() -> void:
	builder.build_template(_list({"Black Lotus": 4}))
	assert_eq(builder.deck.counts, {"Grizzly Bears": 2, "Forest": 3, "Shapeshifter": 1})
	assert_string_contains(_words(), "You own no card of %s." % TITLE)
	assert_true(builder._undo_steps.is_empty(), "nothing happened, nothing to undo")


func test_a_handicap_keeps_its_cards_out_and_says_so() -> void:
	builder.player.handicaps = {Handicaps.EXCLUDED: ["Serra Angel"]}
	builder.build_template(_list({"Serra Angel": 1, "Plains": 2}))
	assert_eq(builder.deck.counts, {"Plains": 2})
	assert_string_contains(_words(), "Kept out by your handicaps: 1 Serra Angel")


func test_a_pasted_list_and_the_keys() -> void:
	builder._run_command("Load deck")   # Ctrl+O
	assert_eq(builder.open_dialogs().size(), 1)
	_button("Paste…").pressed.emit()
	await get_tree().process_frame
	builder._import_pasted("name: %s\n1 Giant Growth\n2 Forest\n\n1 Serra Angel\n" % TITLE)
	assert_eq(builder.deck.counts, {"Giant Growth": 1, "Forest": 2})
	assert_eq(builder.deck.side_total(), 0)


## The reporter's own way: the file that Export deck wrote, in each format.
func test_an_exported_file_comes_back() -> void:
	builder.deck.deck_name = TITLE
	for format: Array in DeckStore.EXPORT_FORMATS:
		var written: Array = []
		var refusal := DeckStore.export_deck(builder.deck, format[1], written)
		assert_eq(refusal, "", format[1])
		var path := String(written[0])
		builder._switch_slot(1)
		builder.build_template(_list({"Plains": 1}, "Other"))
		builder._load_from_disk(path)
		assert_eq(builder.deck.counts, {"Grizzly Bears": 2, "Forest": 3, "Shapeshifter": 1}, path)
		builder._switch_slot(0)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_outdoors_a_deck_is_kept_and_none_is_loaded() -> void:
	builder = _open(_hero(), true)
	await get_tree().process_frame
	assert_has(builder._menu_entries(), AdventureBuilder.SAVE_TEMPLATE)
	assert_does_not_have(builder._menu_entries(), AdventureBuilder.LOAD_TEMPLATE)
	builder._run_command(AdventureBuilder.LOAD_TEMPLATE)
	assert_eq(builder.open_dialogs().size(), 0)
	assert_eq(builder._status_label.text, AdventureBuilder.LOOK_ONLY)
	builder.build_template(_list({"Plains": 1}))
	assert_eq(builder.deck.total(), 6)
	builder.keep_template(TITLE)
	assert_true(FileAccess.file_exists(DeckStore.path_for(TITLE)))


func test_the_lost_cards_are_the_new_lists_own() -> void:
	builder.player.lost_cards = [{"card": "Black Lotus", "deck": 0, "had": 1, "foe": "", "day": 1},
		{"card": "Serra Angel", "deck": 0, "had": 3, "foe": "", "day": 1},
		{"card": "Black Lotus", "deck": 1, "had": 1, "foe": "", "day": 1}]
	builder.build_template(_list({"Serra Angel": 1, "Plains": 2}))
	assert_eq(builder.lost_line(), "", "the list has its Angel, and asks for no Lotus")
	assert_eq(builder.player.lost_cards.map(func(row: Dictionary) -> Array: return [row["card"], row["deck"], row["had"]]),
		[["Serra Angel", 0, 1], ["Black Lotus", 1, 1]], "another deck's stay")
	builder._run_command("Undo")
	assert_eq(builder.lost_line(), "Lost from this deck: Black Lotus, Serra Angel", "the old deck, and its names")
	builder._run_command("Redo")
	assert_eq(builder.lost_line(), "")
	builder._run_command("Undo")
	builder._run_command("Redo")
	builder._forget.pressed.emit()
	builder._run_command("Undo")
	assert_eq(builder.lost_line(), "", "forgotten is forgotten")


func test_the_menu_holds_both_lines_whole() -> void:
	builder._open_deck_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: Rect2 = builder._menu.get_global_rect()
	var boxes := 0
	for node in builder._menu.find_children("*", "Button", true, false):
		if (node as Button).is_visible_in_tree():
			boxes += 1
			assert_true(panel.encloses((node as Button).get_global_rect()), (node as Button).text)
	assert_gte(boxes, 7, "five lines and two switches")

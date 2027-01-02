extends GutTest
## GitHub issue #48, its second report (2027-01-01): "they're still plain text
## in the context menus". A menu's rows, a question's lines and a window's
## buttons draw the 1997 mana symbols where their words have braces
## ([ManaLines]); without the 1997 pictures the braces stay.

const WORDS := "{2}, {T}: You may cast creature spells this turn as though they had flash."

var screen: DuelScreen
var _next_id := 48000


func before_each() -> void:
	CardRegistry.ensure_loaded()
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var g: MtgGame = screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	for player in g.players:
		player.battlefield.clear()
	screen.mode = DuelScreen.Mode.NORMAL


func after_each() -> void:
	screen._ability_menu.hide()
	screen._card_menu.hide()


func _skinned() -> bool:
	return ManaIcons.symbol("T") != null


func _put(card_name: String) -> CardInstance:
	var card := CardInstance.new(CardRegistry.get_card(card_name), _next_id, 0)
	_next_id += 1
	screen.game._instances[card.id] = card
	screen.game._put_on_battlefield(card, 0)
	screen.game.recalculate()
	return card


func test_the_ability_menu_draws_them_and_keeps_its_words() -> void:
	var factory := _put("Mishra's Factory")
	screen._open_ability_menu(factory)
	var menu := screen._ability_menu
	assert_true(menu.visible)
	assert_string_contains(menu.get_item_text(0), "{T}", "the words stay for whoever reads them")
	assert_eq(menu.get_theme_color("font_color").a, 0.0 if _skinned() else 1.0,
		"clear under the symbols' line, plain without the pictures")
	assert_eq(menu.get_theme_color("font_hover_color").a, 0.0 if _skinned() else 1.0)
	if _skinned():
		assert_eq(menu.get_meta(ManaLines.INKS)[&"font_color"], OriginalDialog.CHOICE, "in the menu's own colour")


func test_a_menu_without_a_symbol_gets_its_own_ink_back() -> void:
	var menu := PopupMenu.new()
	add_child_autofree(menu)
	menu.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	ManaLines.wear_menu(menu)
	menu.add_item("Cycling {2}")
	menu.popup()
	assert_eq(menu.get_theme_color("font_color").a, 0.0 if _skinned() else 1.0)
	menu.hide()
	menu.clear()
	menu.add_item("Show full card")
	menu.popup()
	assert_eq(menu.get_theme_color("font_color"), OriginalDialog.CHOICE)
	assert_false(menu.has_theme_color_override("font_separator_color"), "nothing of ours left on it")
	menu.hide()


## THE ROWS ARE WHERE GODOT HAS THEM: its own height of the whole list, for
## plain rows, checked ones, separators with words and without, and pictures.
func test_the_rows_are_measured_as_godot_draws_them() -> void:
	var steps := [func(menu: PopupMenu) -> void: menu.add_item(WORDS),
		func(menu: PopupMenu) -> void: menu.add_check_item("Mark {T}"),
		func(menu: PopupMenu) -> void: menu.add_separator(),
		func(menu: PopupMenu) -> void: menu.add_separator("Pay {1}"),
		func(menu: PopupMenu) -> void: menu.add_radio_check_item("One"),
		func(menu: PopupMenu) -> void: menu.add_icon_item(ImageTexture.create_from_image(
			Image.create_empty(30, 30, false, Image.FORMAT_RGBA8)), "With a picture {2}")]
	for many in range(1, steps.size() + 1):
		var menu := PopupMenu.new()
		add_child_autofree(menu)
		ManaLines.wear_menu(menu)
		var rows := ManaLines.rows_of(menu)
		assert_not_null(rows, "this Godot keeps the rows where ManaLines looks")
		if rows == null:
			return
		for step: Callable in steps.slice(0, many):
			step.call(menu)
		menu.popup()
		var found := ManaLines.measure(menu)
		for frame in 10:      # Godot writes the height while it draws the rows
			await get_tree().process_frame
			if int(found["whole"]) == int(rows.get_combined_minimum_size().y):
				break
		assert_eq(int(found["whole"]), int(rows.get_combined_minimum_size().y), "%d rows" % many)
		menu.hide()


func test_a_mana_row_shows_its_mana() -> void:
	var red := "{R}" if _skinned() else "1"
	assert_eq(ManaLines.shown("{T}: Add 1 Red"), "{T}: Add %s Red" % red)
	if not _skinned():
		return
	assert_eq(ManaLines.shown("{T}, Pay 1 life: Add 2 Red, 1 Green"), "{T}, Pay 1 life: Add {R}{R} Red, {G} Green")
	assert_eq(ManaLines.shown("{1}, {T}: Add 3 Colorless"), "{1}, {T}: Add {C}{C}{C} Colorless", "drawn as the one 3")
	for text in ["{2}{R}: Add 1 counter", "{T}: Add {R}.", "{T}: Add 0 Green", "{T}: Add 12 Green",
			"Sacrifice this permanent: Add 1 card, 2 Red", "Show full card"]:
		assert_eq(ManaLines.shown(text), text, "nothing it knows how to draw")


func test_drops_that_need_more_room_get_it() -> void:
	var menu := PopupMenu.new()
	add_child_autofree(menu)
	ManaLines.wear_menu(menu)
	menu.add_item("X: Add 9 Red")
	menu.popup()
	await get_tree().process_frame
	var line := (ManaLines.row(menu, 0)["para"] as TextParagraph).get_size().x
	assert_gte(float(menu.size.x), line, "the whole line is in the menu")
	menu.hide()
	menu.clear()
	menu.add_item("Help")
	menu.popup()
	assert_false(menu.has_theme_constant_override("item_end_padding"), "and given back")
	menu.hide()
	menu.add_theme_constant_override("item_end_padding", 12)   # as on the upright table
	for words in ["X: Add 9 Red", "Help"]:
		menu.clear()
		menu.add_item(words)
		menu.popup()
		menu.hide()
	assert_eq(menu.get_theme_constant("item_end_padding"), 12, "its own padding comes back")
	menu.hide()


func test_questions_lines_and_buttons_draw_them() -> void:
	for control: Control in [OriginalDialog.choice_line("Pay {4}: untap it"), OriginalDialog.button("Pay {2}"),
			OriginalDialog.wrapped("Pay {W}{U}{B} to keep it?"), OriginalDialog.ink_label("{R}")]:
		add_child_autofree(control)
		assert_eq(control.has_meta(ManaLines.INKS), _skinned(), String(control.get("text")))
		assert_eq(control.get_theme_color("font_color").a, 0.0 if _skinned() else 1.0)
	for control: Control in [OriginalDialog.choice_line("Creature type?"), OriginalDialog.label("A {brace} of ours")]:
		add_child_autofree(control)
		assert_false(control.has_meta(ManaLines.INKS), "no symbol, no change")


func test_an_ink_given_later_is_the_lines() -> void:
	var label := OriginalDialog.label("Pay {2}")
	add_child_autofree(label)
	label.add_theme_color_override("font_color", Color.RED)
	if _skinned():
		assert_eq(label.get_theme_color("font_color").a, 0.0, "the letters under the line stay clear")
		assert_eq(label.get_meta(ManaLines.INKS)[&"font_color"], Color.RED)
	else:
		assert_eq(label.get_theme_color("font_color"), Color.RED)

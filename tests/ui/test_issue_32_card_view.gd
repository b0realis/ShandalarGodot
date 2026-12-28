extends GutTest
## GitHub issue #32, points 7 and 10: Card view, one size (as it was, the
## default) or Dynamic ([CardView]). Sized in a SubViewport each, so no
## other test's window moves.

var viewport: SubViewport


func before_each() -> void:
	Settings.clear_value(CardView.SETTING)


func after_each() -> void:
	Settings.clear_value(CardView.SETTING)
	Settings.clear_value(DeckBuilderScreen.BIG_CARDS_SETTING)


func _room(size: Vector2i) -> SubViewport:
	viewport = SubViewport.new()
	viewport.size = size
	add_child_autofree(viewport)
	return viewport


func _duel(size: Vector2i) -> DuelScreen:
	_room(size)
	var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	var position := DuelPosition.new()
	position.add(0, DuelPosition.TABLE, "Forest")
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	duel.config = DuelConfig.hotseat_default().for_test(position, 6060)
	viewport.add_child(duel)
	await wait_process_frames(6)
	return duel


func _builder(size: Vector2i) -> DeckBuilderScreen:
	_room(size)
	var builder: DeckBuilderScreen = load("res://game/deck_builder/deck_builder_screen.tscn").instantiate()
	viewport.add_child(builder)
	await wait_process_frames(4)
	return builder


func test_one_size_is_the_default_and_an_odd_word_means_it() -> void:
	assert_false(CardView.dynamic())
	assert_eq(CardView.grown(0.78, Vector2(9000, 9000)), 0.78)
	assert_eq(CardView.most(0.78), 0.78)
	Settings.set_value(CardView.SETTING, "enormous")
	assert_false(CardView.dynamic())


func test_dynamic_grows_into_the_room_and_never_shrinks() -> void:
	Settings.set_value(CardView.SETTING, CardView.DYNAMIC)
	assert_almost_eq(CardView.grown(1.0, CardPreview.SIZE * 1.2), 1.2, 0.001)
	assert_eq(CardView.grown(1.0, Vector2(9000, 9000)), CardView.MOST)
	assert_eq(CardView.grown(1.0, Vector2(10, 10)), 1.0, "never under its one size")
	assert_eq(CardView.grown(1.0, CardPreview.SIZE * 1.02), 1.0, "a hair more is no room")


func test_the_duel_at_one_size_is_as_it_was() -> void:
	var duel := await _duel(Vector2i(1280, 1160))
	assert_eq(duel._card_preview.scale, Vector2.ONE)
	assert_eq(duel._card_preview.global_position.x + CardPreview.SIZE.x, 300.0)
	assert_eq(duel._situation_bar.offset_left, DuelScreen.BAR_SEAT.x)


func test_the_duels_card_grows_on_a_squarish_screen() -> void:
	Settings.set_value(CardView.SETTING, CardView.DYNAMIC)
	var duel := await _duel(Vector2i(1280, 1160))
	var card := duel._card_preview.get_global_rect()
	assert_almost_eq(card.size.x, 1280 * CardView.DUEL_SHARE, 1.0)
	assert_lte(card.end.y + ArrangeButton.FACE.y, duel._life_buttons[0].get_global_rect().position.y,
		"over the buttons and your block")
	assert_gte(duel._situation_bar.get_global_rect().position.x, card.end.x, "the table stands beside it")
	if duel._phase_bar != null:   # the 1997 skin's
		assert_gte(duel._phase_bar.get_global_rect().position.x, card.end.x)
		assert_gte(duel._situation_bar.get_global_rect().position.x, duel._phase_bar.get_global_rect().end.x,
			"the bar clear of the phases, as at one size")
	viewport.size = Vector2i(1280, 800)
	await wait_process_frames(4)
	assert_eq(duel._card_preview.scale, Vector2.ONE, "no room to spare on a wide one")
	assert_eq(duel._situation_bar.offset_left, DuelScreen.BAR_SEAT.x)


func test_the_deck_builders_card_grows_with_the_bar_still_whole() -> void:
	Settings.set_value(CardView.SETTING, CardView.DYNAMIC)
	for size: Vector2i in [Vector2i(1280, 1160), Vector2i(1280, 960), Vector2i(1280, 800)]:
		var builder := await _builder(size)
		var card := builder._showcase.get_global_rect()
		if size.y == 800:
			assert_eq(builder._showcase.scale, Vector2.ONE, "no room at 1280 x 800")
		elif size.y == 1160:
			assert_gt(card.size.x, 350.0, str(size))
		assert_lte(card.end.x, builder._deck_area.global_position.x, "%s: beside the deck" % size)
		assert_lte(builder._command_row.get_global_rect().end.x, 1280.0, "%s: Done whole" % size)
		assert_gte(builder._command_row.size.x, builder._command_row.get_combined_minimum_size().x, str(size))
		assert_lte(builder._left_scroll.get_global_rect().end.y, builder._filter_bar.global_position.y, str(size))
		if builder._bar_under_card():
			assert_lte(builder._left_scroll.get_global_rect().end.y, builder._command_row.global_position.y, str(size))
		viewport.queue_free()
		await wait_process_frames(2)


func test_big_cards_unticked_keeps_the_small_card() -> void:
	Settings.set_value(CardView.SETTING, CardView.DYNAMIC)
	Settings.set_value(DeckBuilderScreen.BIG_CARDS_SETTING, false)
	var builder := await _builder(Vector2i(1280, 1160))
	assert_eq(builder._showcase.scale, Vector2.ONE * DeckBuilderScreen.SHOWCASE_SCALE)


func test_a_panes_card_takes_what_the_window_leaves_it() -> void:
	for look in CardView.CHOICES:
		Settings.set_value(CardView.SETTING, look)
		_room(Vector2i(1280, 800))
		var pane := CardListPane.new()
		pane.cards = {"Shivan Dragon": 1, "Serra Angel": 1}
		viewport.add_child(pane)
		PaneStyle.centre(pane)
		await wait_process_frames(4)
		var seat := pane.find_child("LargeHolder", true, false) as CardView
		assert_not_null(seat)
		assert_almost_eq(pane._large.scale.x, CardListPane.LARGE if look == CardView.ONE_SIZE else CardView.MOST, 0.001, look)
		assert_almost_eq(seat.custom_minimum_size.x, CardPreview.SIZE.x * pane._large.scale.x, 0.5, look)
		assert_true(Rect2(0, 0, 1280, 800).encloses(pane.get_global_rect()), "%s: in the window" % look)
		viewport.queue_free()
		await wait_process_frames(2)


func test_options_offers_it() -> void:
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await wait_process_frames(2)
	var row := options.find_child("CardView", true, false) as OptionButton
	assert_not_null(row)
	assert_eq(row.get_item_text(row.selected), "One size")
	row.item_selected.emit(1)
	assert_true(CardView.dynamic())
	row.item_selected.emit(0)
	assert_false(CardView.dynamic())

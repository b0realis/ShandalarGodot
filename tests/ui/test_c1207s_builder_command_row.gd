extends GutTest
## THE COMMAND ROW FITS THE WINDOW (the smoothness campaign of 2026-12-07,
## the builder's captures): in a town's Edit deck at 1280 × 800 the row —
## Extras … Deck3, Sell, Done — ran past the window's right edge (to about
## x = 1334) and Done read "Don": the row was stepped right for the dice and
## pool medallions, which the adventure's builder hides, and the Sell
## button's 150 px no longer fit. Every visible button of the row whole and
## inside the window, in every builder that shares the row.

const SAVES := "user://adventure_tests_c1207s_builder_row"
const SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(1422, 800), Vector2i(1920, 1080)]

var viewport: SubViewport
var screen: WorldScreen


func after_each() -> void:
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _viewport(size: Vector2i) -> void:
	viewport = SubViewport.new()
	viewport.size = size
	viewport.gui_disable_input = false
	add_child_autofree(viewport)


func _world(size: Vector2i) -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Ilse"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "female"
	setup.seed_text = "12345"
	_viewport(size)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.set_process(false)
	screen._stakes_due = false


func _town() -> int:
	for slot in screen.world.sites.size():
		if int(screen.world.sites[slot]["type"]) == ShandalarWorld.TOWN:
			return slot
	return -1


## Every visible button of [param builder]'s command row (and the medallions
## beside it): inside the window, as wide as its words, none over another.
func _row_fits(builder: DeckBuilderScreen, what: String) -> void:
	var window := Rect2(Vector2.ZERO, Vector2(viewport.size)).grow(0.5)
	var row := builder._command_row
	assert_true(window.encloses(row.get_global_rect()),
		"%s: the row %s inside the window %s" % [what, row.get_global_rect(), viewport.size])
	var done := row.get_node("DoneButton") as Button
	assert_lte(done.get_global_rect().end.x, float(viewport.size.x), "%s: Done's right edge in the window" % what)
	# And where the strip above it ends, as the ordinary builder's row does.
	assert_lte(row.get_global_rect().end.x, builder._sideboard_rect().end.x + 0.5,
		"%s: the row ends with its strip" % what)
	var shown: Array[Control] = []
	for child in row.get_children():
		var button := child as Button
		if button == null or not button.visible:
			continue
		shown.append(button)
		assert_true(window.encloses(button.get_global_rect()), "%s: '%s' in the window" % [what, button.text])
		assert_gte(button.size.x + 0.5, button.get_combined_minimum_size().x,
			"%s: '%s' as wide as its words" % [what, button.text])
	for medallion: Control in [builder._dice_button, builder._pool_button]:
		if medallion != null and medallion.visible:
			shown.append(medallion)
			assert_true(window.encloses(medallion.get_global_rect()), "%s: %s in the window" % [what, medallion.name])
	for i in shown.size():
		for j in range(i + 1, shown.size()):
			assert_false(shown[i].get_global_rect().grow(-0.5).intersects(shown[j].get_global_rect().grow(-0.5)),
				"%s: %s and %s apart" % [what, shown[i].name, shown[j].name])


## Both card layouts (the Showcase full size, the default, and small).
func _both_layouts(builder: DeckBuilderScreen, what: String) -> void:
	var was: bool = builder._big_cards
	for big in [true, false]:
		builder._big_cards = big
		builder._layout()
		await _frames(1)
		_row_fits(builder, "%s, %s cards" % [what, "big" if big else "small"])
	builder._big_cards = was
	builder._layout()


func test_a_towns_edit_deck_keeps_done_in_the_window() -> void:
	for size in SIZES:
		await _world(size)
		var builder := screen.show_deck(_town())
		await _frames(3)
		assert_not_null(builder._sell_button, "the town's Sell is on the row")
		builder.sell_target("Forest")
		await _frames(1)
		await _both_layouts(builder, "town %s" % size)
		builder.closed.emit()
		await _frames(2)
		viewport.queue_free()
		await _frames(1)


func test_a_deck_of_a_hundred_cards_in_a_town_keeps_done_in_the_window() -> void:
	await _world(Vector2i(1280, 800))
	screen.player.cards.clear()
	for i in 118:
		screen.player.cards.append({"card": "Forest", "decks": [0]})
	screen.player.cards.append({"card": "Grizzly Bears", "decks": [0]})
	screen.player.cards.append({"card": "Grizzly Bears", "decks": []})
	screen.player.current_deck = 0
	var builder := screen.show_deck(_town())
	await _frames(3)
	assert_eq(builder._stats_button.text, "Stats (119 cards)")
	builder.sell_target("Grizzly Bears")
	await _frames(1)
	await _both_layouts(builder, "town, 119 cards")
	var sell := builder._sell_button
	assert_gte(sell.size.x, AdventureBuilder.ROW_GIVE_LEAST, "Sell keeps a width to read")
	assert_eq(sell.tooltip_text, sell.text, "its whole words on its tip")
	# Sold down to a deck of forty: Stats narrower, Sell has its room back.
	builder.deck.clear()
	for i in 40:
		builder.deck.add("Forest")
	builder.refresh()
	await _frames(2)
	_row_fits(builder, "town, 40 cards again")
	builder.closed.emit()
	await _frames(2)


func test_edit_deck_outdoors_and_with_conjurers_will() -> void:
	await _world(Vector2i(1280, 800))
	for looking in [true, false]:
		var builder := screen.show_deck(-1, looking)
		await _frames(3)
		assert_null(builder._sell_button)
		await _both_layouts(builder, "outdoors" if looking else "Conjurer's Will")
		builder.closed.emit()
		await _frames(2)


func test_a_bag_full_swap_keeps_its_leave_button_and_done() -> void:
	_viewport(Vector2i(1280, 800))
	var hero := AdventurePlayer.new()
	hero.difficulty = 1
	for card_name in ["Grizzly Bears", "Forest", "Forest", "Giant Growth"]:
		hero.cards.append({"card": card_name, "decks": [0]})
	var builder := TreasureSwapBuilder.new()
	builder.player = hero
	builder.found_card = "Shivan Dragon"
	viewport.add_child(builder)
	await _frames(3)
	assert_not_null(builder.find_child("LeaveButton", true, false))
	await _both_layouts(builder, "bag-full swap")


func test_the_ordinary_builder_keeps_its_row_where_it_was() -> void:
	for size in SIZES:
		_viewport(size)
		var builder: DeckBuilderScreen = load("res://game/deck_builder/deck_builder_screen.tscn").instantiate()
		viewport.add_child(builder)
		await _frames(3)
		await _both_layouts(builder, "deck builder %s" % size)
		# After the dice and the pool medallions, as it always stood.
		var dice := float(FilterBar.DICE_SIZE)
		assert_almost_eq(builder._command_row.position.x,
			builder._sideboard_rect().position.x + 2.0 * (dice + 4.0), 0.5, "the row after the two medallions")
		viewport.queue_free()
		await _frames(1)

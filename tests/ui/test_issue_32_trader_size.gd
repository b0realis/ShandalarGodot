extends GutTest
## THE CARD TRADER AS LARGE AS THE SCREEN ALLOWS (GitHub issue #32, point 4
## as its player explained it on 2026-12-28: *"I meant to make the whole
## trading screen window larger overall, thus making everything in that
## screen larger … (The filters, the cards, and the selected card view window
## all within that trading screen)"*). It was 876 points wide on any screen.

const SAVES := "user://test_issue_32_trader_size"
const FOLD := Vector2i(1280, 1160)
const DESK := Vector2i(1280, 800)
const PHONE := Vector2i(1778, 800)
const KEPT := [WorldHud.BIG_SETTING, WorldHud.BAR_SETTING, CardView.SETTING]

var viewport: SubViewport
var screen: WorldScreen


func before_each() -> void:
	for key in KEPT:
		Settings.clear_value(key)
	AdventurePlayer.saves_folder = SAVES
	CardTradePane.only_affordable = false


func after_each() -> void:
	for key in KEPT:
		Settings.clear_value(key)
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 4) -> void:
	for i in count:
		await get_tree().process_frame


func _trader(window: Vector2i, big: bool, way := CardTrade.TOWN, at_bottom := false) -> CardTradePane:
	if viewport != null and is_instance_valid(viewport):
		viewport.queue_free()
		await _frames(2)
	Settings.set_value(WorldHud.BIG_SETTING, big)
	Settings.set_value(WorldHud.BAR_SETTING, at_bottom)
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	viewport = SubViewport.new()
	viewport.size = window
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames()
	screen.player.amulets = {"black": 0, "blue": 1, "green": 2, "red": 3, "white": 12}
	var trade := screen.open_trade(way, 0 if way in [CardTrade.TOWN, CardTrade.REWARD] else -1,
		{"trade": 0, "color": "red", "words": "Take a card."})
	await _frames()
	return trade


func _points(trade: CardTradePane, part: String) -> int:
	return (trade.find_child(part, true, false) as Control).get_theme_font_size("font_size")


func test_everything_in_the_trader_is_larger_on_a_fold_phone() -> void:
	var trade := await _trader(FOLD, true)
	assert_gt(trade.grown, 1.3, "the pane has grown")
	assert_gt(trade.size.x, 1150.0, "across the screen (it was 876)")
	assert_gt(trade.size.y, 1000.0, "and down it (it was 657)")
	assert_gte(_points(trade, "TradeCards"), 23, "the cards' names (they were 15)")
	assert_gte(_points(trade, "Chip_Summon"), 33, "the filters (they were 24)")
	assert_gte(_points(trade, "TradeAffordable"), 22, "Affordable")
	assert_gte(_points(trade, "TradeSort"), 22, "the sort")
	assert_gte(_points(trade, "TradeYes"), 33, "the answers")
	assert_gt(trade._large.scale.x, 1.0, "the large card (it was %s)" % CardTradePane.LARGE)
	assert_gt(trade._list.size.y, 350.0, "the list takes the height left over (it was 260)")
	for part: Control in [trade._list, trade._search, trade._afford, trade._yes]:
		assert_eq(part.get_global_transform().get_scale(), Vector2.ONE, "%s: set larger, never stretched" % part.name)


func test_it_grows_at_a_desk_too_and_never_covers_the_panel() -> void:
	for window in [DESK, Vector2i(1422, 800), PHONE, Vector2i(1280, 960), FOLD, Vector2i(2560, 1440)]:
		for big in [false, true]:
			for at_bottom in [false, true]:
				var trade := await _trader(window, big, CardTrade.TOWN, at_bottom)
				var where := "%s, Big buttons %s, panel at the bottom %s" % [window, big, at_bottom]
				trade.choose("Shivan Dragon")
				await _frames()
				var pane := trade.get_global_rect()
				# Without the 1997 face the letters are wider: Big buttons on
				# the lowest screen may leave no room to grow.
				if big and window.y == 800:
					assert_gte(trade.grown, 1.0, where)
				else:
					assert_gt(trade.grown, 1.1, where)
				assert_lte(trade.grown, CardTradePane.MOST, where)
				assert_true(Rect2(Vector2.ZERO, window).encloses(pane), "%s: on the screen, %s" % [where, pane])
				var bar := screen.hud._bar.get_global_rect()
				assert_false(pane.intersects(bar), "%s: the panel in sight, %s and %s" % [where, pane, bar])
				for part in ["TradeCards", "TradeDone", "TradeSort", "Chip_Artifact", "Large", "TradeNote"]:
					assert_true(pane.grow(0.5).encloses((trade.find_child(part, true, false) as Control).get_global_rect()),
						"%s: %s inside the pane" % [where, part])


## A phone held sideways is wide and low: the room beside is used, or its
## 800 of height would leave everything as small as it was.
func test_a_phone_held_sideways_uses_its_width() -> void:
	for big in [false, true]:
		var trade := await _trader(PHONE, big)
		assert_gt(trade.layout, 0, "Big buttons %s: it stands wider" % big)
		assert_eq(trade._list.max_columns, int(CardTradePane.LAYOUTS[trade.layout][1]))
		trade.layout = 0
		trade._grow(1.0)
		var narrow := trade._room_for(0)
		trade.fit()
		assert_gt(trade.grown, narrow + 0.05, "Big buttons %s: and everything is larger for it" % big)
		# The rows run on to the last column: a click on it chooses its card.
		trade.fill_now()
		await _frames()
		var last := trade._list.max_columns - 1
		var at := trade._list.get_item_rect(last).get_center() - Vector2(0, trade._list.get_v_scroll_bar().value)
		assert_eq(trade._list.get_item_at_position(at, true), last)
		assert_lt(trade._list.get_item_rect(last).end.x, trade._list.size.x, "the last column inside the list")


func test_every_trader_fits() -> void:
	for way in [CardTrade.TOWN, CardTrade.MINE, CardTrade.BAZAAR, CardTrade.REWARD]:
		var trade := await _trader(FOLD, true, way)
		assert_gt(trade.grown, 1.3, way)
		assert_true(Rect2(Vector2.ZERO, FOLD).encloses(trade.get_global_rect()), "%s: %s" % [way, trade.get_global_rect()])


func test_the_pane_keeps_its_size_while_cards_are_looked_at() -> void:
	for window in [DESK, FOLD]:
		var trade := await _trader(window, true)
		var stood := trade.get_global_rect()
		trade.choose("Shivan Dragon")
		await _frames()
		assert_eq(trade.get_global_rect(), stood, "a card chosen")
		trade._ask.text = "I'll trade you 1 The Tabernacle at Pendrell Vale for 3 red amulets. ".repeat(2) + CardTrade.AFFORD
		await _frames()
		assert_gt(trade._ask.get_line_count(), 1, "control: the question on two lines")
		assert_eq(trade.get_global_rect(), stood, "a question on two lines")
		trade._search.text = "zzzz"
		trade.refresh()
		await _frames()
		assert_eq(trade.get_global_rect(), stood, "nothing listed")


func test_a_window_changed_fits_the_trader_again() -> void:
	var trade := await _trader(DESK, true)
	trade.choose("Shivan Dragon")
	var at_desk := trade.grown
	var stood := trade.get_global_rect()
	viewport.size = FOLD
	await _frames(6)
	assert_gt(trade.grown, at_desk + 0.2, "unfolded")
	assert_gt(trade.size.y, 1000.0)
	assert_eq(trade.chosen, "Shivan Dragon", "the card chosen stays chosen")
	viewport.size = DESK
	await _frames(6)
	assert_almost_eq(trade.grown, at_desk, 0.001, "folded again: as it was")
	assert_almost_eq(trade.get_global_rect().position, stood.position, Vector2(1, 1))
	assert_almost_eq(trade.get_global_rect().size, stood.size, Vector2(1, 1))


func test_no_card_s_name_is_cut_in_its_column() -> void:
	for big in [false, true]:
		var trade := await _trader(FOLD, big, CardTrade.BAZAAR)
		var face := trade._list.get_theme_font("font")
		var points := trade._list.get_theme_font_size("font_size")
		for card_name in trade._shown:
			var wide := face.get_string_size(card_name + "-12", HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
			if wide > trade._list.fixed_column_width - 4.0:
				fail_test("%s: %s wide in a column of %s" % [card_name, wide, trade._list.fixed_column_width])
	pass_test("every name fits")


func test_dynamic_gives_the_large_card_its_full_growth_first() -> void:
	Settings.set_value(CardView.SETTING, CardView.DYNAMIC)
	for window in [DESK, FOLD]:
		var trade := await _trader(window, false)
		assert_gt(trade._large.scale.x, CardView.MOST - 0.03, "%s: the card" % window)
		assert_gt(trade.grown, 1.2, "%s: and the rest beside it" % window)
		assert_true(Rect2(Vector2.ZERO, window).encloses(trade.get_global_rect()), "%s: %s" % [window, trade.get_global_rect()])


func test_a_trader_with_no_room_given_stands_at_its_own_size() -> void:
	var trade := CardTradePane.new()
	trade.player = (await _trader(DESK, false)).player
	trade.way = CardTrade.BAZAAR
	add_child_autofree(trade)
	await _frames()
	assert_eq(trade.grown, 1.0)
	assert_eq(trade._list.size.x, CardTradePane.LIST_SIZE.x)
	assert_eq(trade._list.max_columns, 2)
	assert_eq(trade._list.get_theme_font_size("font_size"), CardTradePane.LIST_POINTS)

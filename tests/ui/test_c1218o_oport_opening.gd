extends GutTest
## THE OPENING HAND'S WINDOW UPRIGHT (campaign 2026-12-18, oport): on the
## upright table's canvas the window is as wide as the canvas allows, the
## two cards side by side at the size that width gives, the hand window
## under them, the answers along the foot a finger tall — nothing off the
## canvas at 720x1280, 720x1560 and an upright tablet; on a desk it is the
## 977 x 584 window it always was.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture
var game: MtgGame


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)
	game = MtgGame.new()
	var deck: Array = []
	for i in 20:
		deck.append("Mountain" if i % 2 == 0 else "Grizzly Bears")
	game.setup(deck.duplicate(), deck.duplicate(), "P0", "P1", 20, 20, 4242)
	game.deal_opening_hands(7)


func after_each() -> void:
	await fx.restore()


func _window() -> OpeningWindow:
	fx.stage = CanvasLayer.new()
	fx.stage.layer = 200
	add_child(fx.stage)
	var table := Control.new()
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.stage.add_child(table)
	var window := OpeningWindow.new()
	table.add_child(window)
	window.show_antes(game, 0)
	window.show_hand(game, 0, "red")
	window.set_lead("You won the coin toss.")
	window.set_answers([{"answer": OpeningWindow.Answer.PLAY_FIRST, "label": "Play first"},
		{"answer": OpeningWindow.Answer.DRAW_FIRST, "label": "Draw first"}])
	await wait_process_frames(3)
	return window


func test_upright_the_window_fits_the_canvas_and_the_hand_stands_under_the_cards() -> void:
	for size in [Vector2i(720, 1280), Vector2i(720, 1560), Vector2i(1200, 1920)]:
		await fx.turn(size)
		assert_true(UprightMode.claim(get_window()), "control: the canvas is upright")
		var window := await _window()
		assert_true(window.is_upright(), "%s: laid out upright" % size)
		var canvas := get_viewport().get_visible_rect().size
		var panel := Fixture.drawn(window._dialog)
		assert_true(Rect2(Vector2.ZERO, canvas).encloses(panel), "%s: %s on the canvas %s" % [size, panel, canvas])
		var cards := [Fixture.drawn(window._cards[0]), Fixture.drawn(window._cards[1])]
		assert_almost_eq(cards[0].position.y, cards[1].position.y, 1.0, "%s: the cards side by side" % size)
		assert_false(cards[0].intersects(cards[1]), "%s: apart" % size)
		for card in cards:
			assert_true(panel.encloses(card), "%s: a card %s in the window" % [size, card])
		var hand := Fixture.drawn(window.hand_window())
		assert_true(hand.position.y >= cards[0].end.y - 0.5, "%s: the hand %s under the cards" % [size, hand])
		assert_true(panel.encloses(hand), "%s: the hand in the window" % size)
		for b in window._buttons:
			var r := Fixture.drawn(b)
			assert_true(r.size.y >= OpeningWindow.UPRIGHT_BUTTON_H - 0.5, "%s: %s a finger tall" % [size, b.text])
			assert_true(panel.encloses(r), "%s: %s in the window" % [size, b.text])
			assert_false(r.intersects(hand), "%s: %s clear of the hand" % [size, b.text])
		window.queue_free()
		fx.stage.queue_free()
		fx.stage = null
		await wait_process_frames(2)


func test_turned_sideways_it_is_the_desk_window_again() -> void:
	await fx.turn(Vector2i(720, 1280))
	UprightMode.claim(get_window())
	var window := await _window()
	assert_true(window.is_upright())
	await fx.turn(Fixture.SIDEWAYS)
	UprightMode.claim(get_window())
	await wait_process_frames(2)
	assert_false(window.is_upright(), "sideways")
	assert_eq(window.panel_rect().size, OpeningWindow.SIZE, "the desk's window")
	assert_eq(window._cards[0].scale, Vector2.ONE, "full-size cards")
	assert_eq(window._cards[0].get_parent().get_parent(), window._ante_row, "in their columns again")
	for b in window._buttons:
		assert_eq(b.custom_minimum_size, OpeningWindow.BUTTON_SIZE)

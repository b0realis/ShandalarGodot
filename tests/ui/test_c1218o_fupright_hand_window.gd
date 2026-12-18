extends GutTest
## THE 1997 HAND WINDOW ON THE UPRIGHT TABLE (the bug campaign of
## 2026-12-18, hupright-5 and hupright-6; [UprightTable]). A window the
## player dragged upright opens there in the next upright duel and when
## the device is turned upright again — not at the desk's place squeezed
## onto the canvas; a relayout leaves it where it stands. A long hand lists
## what fits above the Situation Bar and scrolls, so the newest card is not
## under the bar and the window does not cover your piles at the foot; a
## private hotseat's seat windows end at their own seat's foot.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

const LONG_HAND := ["Lightning Bolt", "Giant Growth", "Fireball", "Shivan Dragon", "Forest",
	"Kird Ape", "Giant Spider", "Grizzly Bears", "Llanowar Elves", "Mountain", "Craw Wurm", "Hill Giant"]

var fx: Fixture


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)


func after_each() -> void:
	await fx.restore()


## The pictures' board with [param hand] in each seat's hand.
static func _board_with(hand: Array) -> DuelPosition:
	var p := DuelPosition.new()
	for n in Fixture.MINE:
		p.add(0, DuelPosition.TABLE, n)
	for n in Fixture.THEIRS:
		p.add(1, DuelPosition.TABLE, n)
	for pid in 2:
		for n in hand:
			p.add(pid, DuelPosition.HAND, n)
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	return p


# ------------------------------------------------- the dragged place (-5) --

func test_a_window_dragged_upright_opens_there_next_time() -> void:
	Settings.set_value("hand_style", "stack")
	Settings.set_value("hand_stack_pos", Vector2(300, 120))           # a desk's place
	Settings.set_value("hand_stack_pos_upright", Vector2(20, 500))    # dragged there upright before
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	var window := fx.screen._hand_rows[1] as StackHand
	assert_not_null(window, "control: the 1997 window")
	assert_eq(window.position, Vector2(20, 500), "the next upright duel opens it where it was dragged")
	await fx.turn(Fixture.SIDEWAYS)
	assert_eq(window.position, Vector2(300, 120), "sideways: the desk's place")
	await fx.turn(Vector2i(720, 1280))
	assert_eq(window.position, Vector2(20, 500), "turned upright again: its upright place")
	# A move the window has not saved yet (a drag under way) survives a
	# relayout of the table.
	window.position = Vector2(40, 520)
	fx.screen._upright.layout()
	assert_eq(window.position, Vector2(40, 520), "a relayout leaves the window where it stands")


func test_a_saved_upright_place_wins_over_the_desks_default() -> void:
	Settings.set_value("hand_style", "stack")
	Settings.set_value("hand_stack_pos_upright", Vector2(20, 500))
	await fx.turn(Vector2i(720, 1560))
	await fx.open()
	var window := fx.screen._hand_rows[1] as StackHand
	assert_eq(window.position, Vector2(20, 500), "not the desk's default squeezed onto the canvas")
	var theirs: Rect2 = Fixture.drawn(fx.screen._half_rows[1].get_parent())
	assert_false(Fixture.drawn(window).intersects(theirs.grow(-0.5)), "clear of the opponent's territory")


func test_never_dragged_it_opens_at_its_upright_home() -> void:
	Settings.set_value("hand_style", "stack")
	Settings.set_value("hand_stack_pos", Vector2(300, 120))
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	var window := fx.screen._hand_rows[1] as StackHand
	assert_eq(window.position, fx.screen.hand_home(), "control: the upright home")


# ------------------------------------------------- the long hand (-6) --

func test_a_long_hand_lists_what_fits_above_the_bar() -> void:
	Settings.set_value("hand_style", "stack")
	for size in [Vector2i(720, 1280), Vector2i(720, 1560)]:
		await fx.turn(size)
		await fx.open(_board_with(LONG_HAND))
		var s := fx.screen
		var window := s._hand_rows[1] as StackHand
		var label := "%dx%d" % [size.x, size.y]
		assert_true(s.upright_on(), label + ": control: upright")
		assert_eq(s.game.players[0].hand.size(), LONG_HAND.size(), label + ": control: the long hand")
		var drawn := Fixture.drawn(window)
		var bar := Fixture.drawn(s._situation_bar)
		var piles := Fixture.drawn(s._deck_stacks[0].get_parent())
		assert_true(drawn.end.y <= bar.position.y + 0.5, "%s: the window %s ends above the bar %s" % [label, drawn, bar])
		assert_false(drawn.grow(-0.5).intersects(piles), "%s: your piles %s stay clear" % [label, piles])
		assert_true(window.is_scrolling(), label + ": the rest of the hand scrolls")
		assert_eq(window.hidden_below(), 0, label + ": at rest the newest card is listed")
		fx.screen.queue_free()
		fx.stage.queue_free()
		fx.screen = null
		fx.stage = null
		await wait_process_frames(2)


func test_a_hotseats_seat_windows_end_at_their_own_seats_foot() -> void:
	await fx.turn(Vector2i(720, 1560))
	await fx.open(_board_with(LONG_HAND.slice(0, 9)), DuelConfig.hotseat_default(), true)
	var s := fx.screen
	assert_true(s.upright_on(), "control: upright")
	assert_eq(s.game.players[1].hand.size(), 9, "control: the seat above holds nine")
	var seam: Rect2 = s._upright.seats["seam"]
	var bar := Fixture.drawn(s._situation_bar)
	for window in s._hand_rows:
		var seat := window as HotseatHand
		assert_not_null(seat, "control: a seat window")
		seat.present(s.game.players[seat.seat].hand, true, true, s._card_preview, s._on_card_clicked, s._highlight_for)
		var r := Fixture.drawn(seat)
		if seat.seat == 1:
			assert_true(r.end.y <= seam.position.y + 0.5, "the seat above ends at the seam: %s" % r)
		else:
			assert_true(r.end.y <= bar.position.y + 0.5, "the seat below ends above the bar: %s, bar %s" % [r, bar])
		assert_true(seat.is_scrolling(), "seat %d: a hand of nine scrolls" % seat.seat)


func test_sideways_the_window_still_reaches_the_screens_foot() -> void:
	Settings.set_value("hand_style", "stack")
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open(_board_with(LONG_HAND))
	var window := fx.screen._hand_rows[1] as StackHand
	assert_false(fx.screen.upright_on(), "control: sideways")
	assert_eq(window._foot(), (window.get_parent() as Control).get_global_rect().end.y, "the screen's foot, as ever")

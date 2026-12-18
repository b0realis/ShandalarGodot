extends GutTest
## THE UPRIGHT TABLE AT EVERY KIND OF SEAT (campaign 2026-12-18, oport): a
## private hotseat's two seat windows stand at the right edge, each over
## its own seat's territory and clear of the bar; the 1997 hand window
## lists its rows a finger apart and keeps an upright place of its own; the
## cards moved by hand keep their upright places apart from their sideways
## ones; and the opponent's mana pool, folded upright, shows itself laid
## flat while it holds mana.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)


func after_each() -> void:
	await fx.restore()


func test_a_private_hotseat_seats_both_windows_upright() -> void:
	await fx.turn(Vector2i(720, 1560))
	await fx.open(null, DuelConfig.hotseat_default(), true)
	var s := fx.screen
	assert_true(s.config.private_hotseat(), "control: a private hotseat")
	assert_true(s.upright_on(), "upright")
	assert_eq(fx.faults().size(), 0, "; ".join(fx.faults()))
	var seam: Rect2 = s._upright.seats["seam"]
	var bar := Fixture.drawn(s._situation_bar)
	for window in s._hand_rows:
		assert_true(window is HotseatHand, "control: both seats have their window")
		var r := Fixture.drawn(window)
		assert_true(Rect2(Vector2.ZERO, fx.canvas()).grow(0.5).encloses(r), "%s on the canvas" % r)
		assert_true(r.end.y <= bar.position.y + 0.5, "%s clear of the bar" % r)
	var top := Fixture.drawn(s._hand_rows[0])
	var below := Fixture.drawn(s._hand_rows[1])
	assert_true(top.position.y < seam.position.y, "the seat above's window over its own territory")
	assert_true(below.position.y >= seam.position.y - 0.5, "the seat below's window over its own territory")
	assert_true(fx.reachable((s._hand_rows[1] as HotseatHand).toggle_button), "Show / Hide takes a finger")


func test_the_1997_hand_window_has_finger_rows_and_an_upright_place() -> void:
	Settings.set_value("hand_style", "stack")
	Settings.set_value("hand_stack_pos", Vector2(300, 120))   # a desk's place
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	var s := fx.screen
	var window := s._hand_rows[1] as StackHand
	assert_not_null(window, "control: the 1997 window")
	assert_eq(window.row_pitch(), UprightTable.HAND_ROW_PITCH, "rows a finger apart")
	assert_eq(window.position, s.hand_home(), "upright it opens at its upright home, not the desk's place")
	var seam: Rect2 = s._upright.seats["seam"]
	assert_almost_eq(window.position.y, seam.position.y + DuelScreen.HAND_HOME_DROP, 1.0, "just under the seam")
	assert_true(window.position.x + StackHand.WIDTH <= fx.canvas().x, "against the right edge")
	window.position = Vector2(20, 500)
	window._remember_position()
	assert_eq(Settings.get_value("hand_stack_pos_upright", null), Vector2(20, 500), "a drag upright is kept upright")
	assert_eq(Settings.get_value("hand_stack_pos", null), Vector2(300, 120), "and the desk's place is untouched")
	await fx.turn(Fixture.SIDEWAYS)
	assert_false(s.upright_on())
	assert_eq(window.row_pitch(), CardPile.OVERLAP, "sideways: the desk's rows")
	assert_eq(window.settings_key, "hand_stack_pos", "sideways: the desk's place")
	assert_eq(window.position, Vector2(300, 120), "back at the desk's place")


func test_cards_moved_by_hand_keep_two_sets_of_places() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open()
	var s := fx.screen
	var bears: CardInstance = null
	for inst in s.game.players[0].battlefield:
		if inst.data.card_name == "Grizzly Bears":
			bears = inst
	var half := s._half_rows[0].get_parent() as Control
	s._place_card(0, bears, half.get_global_rect().position + Vector2(400, 40))
	s._refresh()
	await wait_process_frames(1)
	var sideways: Vector2 = s._placements[bears.id]
	await fx.turn(Vector2i(720, 1280))
	assert_true(s.upright_on())
	assert_false(s._placements.has(bears.id), "upright, the sideways place is not used")
	assert_ne(fx.widget(bears).get_parent(), s._free_layers[0], "the Bears back in their row")
	half = s._half_rows[0].get_parent() as Control
	s._place_card(0, bears, half.get_global_rect().position + Vector2(60, 30))
	s._refresh()
	await wait_process_frames(1)
	var upright: Vector2 = s._placements[bears.id]
	await fx.turn(Fixture.SIDEWAYS)
	assert_eq(s._placements.get(bears.id), sideways, "sideways: the sideways place again")
	await fx.turn(Vector2i(720, 1280))
	assert_eq(s._placements.get(bears.id), upright, "upright: the upright place again")


func test_the_opponents_pool_shows_itself_while_it_holds_mana() -> void:
	await fx.turn(Vector2i(720, 1280))
	await fx.open()
	var s := fx.screen
	var pool: Control = s._upright._pools[1]
	assert_false(pool.visible, "folded while empty")
	s.game.players[1].mana_pool.add(Mtg.ManaColor.B, 2)
	s._refresh()
	await wait_process_frames(1)
	assert_true(pool.visible, "laid flat while it holds mana")
	assert_true(Rect2(Vector2.ZERO, fx.canvas()).encloses(Fixture.drawn(pool)), "on the canvas")
	var label: Label = s._mana_labels[1][Mtg.ManaColor.B]
	assert_true(pool.is_ancestor_of(label), "its own live count")
	assert_eq(label.text, "2")

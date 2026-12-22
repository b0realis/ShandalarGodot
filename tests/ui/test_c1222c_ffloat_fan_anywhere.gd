extends GutTest
## THE SIDEWAYS FAN MAY STAND ANYWHERE ON THE TABLE (campaign 2026-12-22,
## ffloat). The owner, asked whether the sideways fan may float over the
## opponent's half as it can upright: "Yes".
##
## Sideways each half of the board cuts off what lies outside it, and the
## fan was a row of your half's column, so a moved fan was kept on your half
## (bduel-2, the same day). It now stands on a floor over the whole board,
## exactly over its home row, which stays a bare row of that column
## ([method FanHand.stand_over]): dragged by its grip it goes anywhere on the
## board — your half, the opponent's, across the seam — drawn whole and
## working there as on your half. What stays:
##
##   - a fan is never lost: whatever place is remembered, it comes back into
##     view with its grip under the mouse;
##   - it is never under the Situation Bar, which takes the mouse over
##     whatever lies under it (a card drawn over its Done would pass at a
##     click): it stands beside the bar, over it or under its foot;
##   - at home nothing changes: the fan lies where its half lays its last
##     row, and the table has that row back while the fan is away;
##   - the upright table holds the fan itself, as it did.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")
const Rows := preload("res://tests/ui/test_c1218h_hfan_sliding_row.gd")

## Where the opponent's hand window is kept out of the fan's way: the top
## left corner of the board.
const WINDOW_ASIDE := Vector2(372.0, 4.0)

var fx: Fixture
var _kept := {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	for key in [FanHand.BIG_HAND_KEY, FanHand.POS_KEY, FanHand.POS_KEY_UPRIGHT]:
		_kept[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	Settings.set_value("hand_style", "fan")
	fx.switch(false)


func after_each() -> void:
	for key in _kept:
		if _kept[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _kept[key])
	_kept.clear()
	await fx.restore()


# ------------------------------------------------------------- helpers --

func _open(n: int) -> FanHand:
	await fx.open(Rows.board(n))
	fx.screen.game.players[0].lands_played_this_turn = 1
	fx.screen._refresh()
	await wait_process_frames(3)
	return fx.screen._hand_rows[1] as FanHand


func _close() -> void:
	fx.screen.queue_free()
	fx.stage.queue_free()
	fx.screen = null
	fx.stage = null
	await wait_process_frames(2)


func _canvas() -> Rect2:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)


func _half(pid: int) -> Rect2:
	return Fixture.drawn(fx.screen._half_rows[pid].get_parent() as Control)


func _bar() -> Rect2:
	return Fixture.drawn(fx.screen._situation_bar)


func _button(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.double_click = twice
	e.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)
	await wait_process_frames(1)


func _motion(at: Vector2, held: bool) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	get_viewport().push_input(m, true)
	await wait_process_frames(1)


func _wheel(at: Vector2, button: MouseButton) -> void:
	fx.point(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.factor = 1.0
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)
	await wait_process_frames(2)


## Press the grip, drag it [param by] and let go.
func _drag_grip(fan: FanHand, by: Vector2) -> void:
	var at := Fixture.drawn(fan.grip()).get_center()
	fx.point(at)
	await _button(at, true)
	for i in range(1, 7):
		await _motion(at + by * i / 6.0, true)
	await _button(at + by, false)
	await wait_process_frames(3)


## Is [param card] the one the viewport finds under the mouse at [param at]?
func _finds(card: Control, at: Vector2) -> bool:
	fx.point(at)
	var under := get_viewport().gui_get_hovered_control()
	return under == card or (under != null and card.is_ancestor_of(under))


## The strip of a card that shows: a little under its name, or — a card of
## the row behind, which peeks out over the front row — on its name.
func _strip(card: Control) -> Vector2:
	var behind := card.z_index < FanHand.FRONT_Z
	return card.get_global_transform() * (Vector2(40.0, 10.0) if behind else Vector2(26.0, 46.0))


## THE FAN WHOLE, WHERE IT STANDS: nothing above it cuts it off, all of it
## on the board, none of it under the Situation Bar, and its grip, its tabs
## and every card it shows found under the mouse by the viewport's own
## picking.
func _check_whole(fan: FanHand, label: String) -> void:
	var box := fan.content_rect()
	var node := fan.get_parent()
	var cutters := 0
	while node != null:
		if node is Control and (node as Control).clip_contents:
			cutters += 1
		node = node.get_parent()
	assert_eq(cutters, 0, label + ": nothing above the fan cuts off what lies outside it")
	assert_true(fx.screen._board_area().grow(0.5).encloses(box), "%s: the fan %s on the board %s" % [label, box, fx.screen._board_area()])
	assert_true(_canvas().grow(0.5).encloses(box), "%s: the fan %s on the canvas" % [label, box])
	assert_false(box.intersects(_bar()), "%s: the fan %s not under the Situation Bar %s" % [label, box, _bar()])
	assert_true(box.grow(0.5).encloses(Fixture.drawn(fan.grip())), label + ": the grip is part of the fan")
	assert_true(fx.reachable(fan.grip()), label + ": the grip takes the mouse")
	var cards := 0
	var reached := 0
	for c in fan.get_children():
		var card := c as Control
		if not card.visible:
			continue
		cards += 1
		if _finds(card, _strip(card)):
			reached += 1
	assert_gt(cards, 0, label + ": control: cards shown")
	assert_eq(reached, cards, label + ": every card shown takes the mouse")
	if fan.sliding():
		for d in [-1, 1]:
			assert_true(box.grow(0.5).encloses(Fixture.drawn(fan.tab(d))), "%s: tab %d is part of the fan" % [label, d])
			assert_true(fx.reachable(fan.tab(d)), "%s: tab %d takes the mouse" % [label, d])


## THE FAN AT HOME, AS AT 71359ac9: the last row of your half's column — the
## half less its margins, as high as the fan's rows — with the cards dealt on
## it as [method FanHand._lay_row] deals one row, the grip at their top left,
## the creatures' row ending just over it, and every piece under the mouse.
func _check_home(fan: FanHand, label: String) -> void:
	var half := _half(0)
	var n := fan.get_child_count()
	var want := Rect2(half.position.x + DuelScreen.BOARD_INSET,
		half.end.y - DuelScreen.BOARD_INSET_V - FanHand.ONE_ROW_HEIGHT,
		half.size.x - 2.0 * DuelScreen.BOARD_INSET, FanHand.ONE_ROW_HEIGHT)
	assert_eq(fan.get_global_rect(), want, label + ": the fan fills the last row of your half's column")
	assert_false(fan.moved(), label + ": home")
	var spacing := minf(FanHand.MAX_SPACING, (want.size.x - FanHand.CARD_SIZE.x - 20.0) / maxf(n - 1, 1))
	var total := spacing * (n - 1) + FanHand.CARD_SIZE.x
	var start_x := (want.size.x - total) / 2.0
	var off := 0
	for i in n:
		var card := fan.get_child(i) as Control
		var t := 0.5 if n == 1 else float(i) / (n - 1)
		var at := Vector2(start_x + i * spacing, 8.0 + FanHand.ARC_DROP * 4.0 * (t - 0.5) * (t - 0.5))
		var turn := lerpf(-FanHand.MAX_TILT_DEGREES, FanHand.MAX_TILT_DEGREES, t)
		# Where the card's own corner lands on the canvas: turned about the
		# middle of its foot, on the fan's row.
		var pivot := Vector2(FanHand.CARD_SIZE.x / 2.0, FanHand.CARD_SIZE.y)
		var corner := want.position + at + pivot - pivot.rotated(deg_to_rad(turn))
		if card.get_parent() != fan or not card.visible or card.z_index != FanHand.FRONT_Z + i \
				or card.size != FanHand.CARD_SIZE or absf(card.rotation_degrees - turn) > 0.001 \
				or card.position.distance_to(at) > 0.01 \
				or (card.get_global_transform() * Vector2.ZERO).distance_to(corner) > 0.01 \
				or not _finds(card, _strip(card)):
			off += 1
	assert_eq(off, 0, label + ": every card stands, stacks and takes the mouse as the row deals it")
	var grip := Fixture.drawn(fan.grip())
	assert_eq(grip, Rect2(want.position + Vector2(start_x - FanHand.TILT_SWING, 0.0), FanHand.GRIP), label + ": the grip at the row's top left")
	assert_true(fx.reachable(fan.grip()), label + ": the grip takes the mouse")
	assert_eq(fan.content_rect(), Rect2(want.position + Vector2(start_x - FanHand.TILT_SWING, 0.0),
		Vector2(total + 2.0 * FanHand.TILT_SWING, FanHand.ONE_ROW_HEIGHT)), label + ": the fan as drawn")
	# The bare row beside the cards is the fan's own (its menu, its wheel).
	assert_true(_finds(fan, want.position + Vector2(6.0, 100.0)), label + ": the bare row beside the cards is the fan's")
	var creatures := fx.screen._field_rows[0][DuelScreen.Row.CREATURES] as Control
	assert_almost_eq(Fixture.drawn(creatures).end.y, want.position.y - SqueezeColumn.SEPARATION, 0.01,
		label + ": the creatures' row ends just over the fan's")


# ------------------------------------------------ anywhere on the board --

func test_a_fan_dragged_over_the_opponents_half_stands_there_whole() -> void:
	Settings.set_value("opp_hand_stack_pos", WINDOW_ASIDE)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	var home := fan.content_rect()
	await _drag_grip(fan, Vector2(40.0, -500.0))
	assert_true(fan.moved(), "moved")
	var box := fan.content_rect()
	assert_almost_eq(box.position.x, home.position.x + 40.0, 1.0, "where the drag let it go")
	assert_almost_eq(box.position.y, home.position.y - 500.0, 1.0, "where the drag let it go: over the opponent's half")
	assert_true(_half(1).grow(0.5).encloses(box), "all of it over the opponent's half %s: %s" % [_half(1), box])
	await _check_whole(fan, "over the opponent's half")
	assert_eq(Settings.get_value(FanHand.POS_KEY, null), box.position, "the place is remembered as it stands")
	# The halves still cut off everything else.
	for pid in 2:
		var holder := fx.screen._half_rows[pid].get_parent() as Control
		assert_true(holder.clip_contents, "half %d still cuts off its rows, its ground and its moved cards" % pid)
		assert_true(holder.is_ancestor_of(fx.screen._free_layers[pid]), "half %d: its moved cards inside it" % pid)
	# A card of it plays at a tap, there.
	var bolt := fan.get_child(0) as MiniCard
	assert_true(bolt.castable, "control: Lightning Bolt castable")
	await fx.click(Rows.on_strip(bolt))
	await wait_process_frames(2)
	assert_true(fx.screen.mode != DuelScreen.Mode.NORMAL or fx.screen._pending_card != null,
		"a tap on its first card plays it")


func test_the_fan_stands_across_the_seam_beside_the_situation_bar() -> void:
	Settings.set_value("opp_hand_stack_pos", WINDOW_ASIDE)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(3)
	var home := fan.content_rect()
	var bar := _bar()
	var seam := _half(0).position.y
	var want := Vector2(bar.end.x + 40.0, seam - 70.0)
	assert_lt(want.x + home.size.x, _canvas().end.x, "control: a hand of three fits beside the bar")
	await _drag_grip(fan, want - home.position)
	var box := fan.content_rect()
	assert_almost_eq(box.position.x, want.x, 1.0, "where the drag let it go")
	assert_almost_eq(box.position.y, want.y, 1.0, "where the drag let it go: across the seam")
	assert_lt(box.position.y, seam, "its top over the opponent's half")
	assert_gt(box.end.y, seam, "its foot over yours")
	assert_gt(box.position.x, bar.end.x, "beside the bar")
	await _check_whole(fan, "across the seam")


func test_a_fan_is_never_under_the_situation_bar() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	var bar := _bar()
	var board: Rect2 = fx.screen._board_area()
	var high := fan.content_rect().size.y
	# Every wish on and round the bar.
	var under: Array = []
	var out: Array = []
	var y := bar.position.y - high - 40.0
	while y < bar.end.y + 40.0:
		for x in [board.position.x - 50.0, bar.position.x + 8.0, bar.get_center().x, bar.end.x - 20.0]:
			fan._free_at = Vector2(x, y)
			fan.relayout()
			var box := fan.content_rect()
			if box.intersects(bar) or Fixture.drawn(fan.grip()).intersects(bar):
				under.append([Vector2(x, y), box])
			if not board.grow(0.5).encloses(box):
				out.append([Vector2(x, y), box])
		y += 9.0
	assert_eq(under, [], "no wish puts the fan or its grip under the bar")
	assert_eq(out, [], "no wish puts it off the board")
	# Out from under the bar the nearest way: under its foot...
	fan._free_at = Vector2(bar.position.x + 60.0, bar.end.y - 12.0)
	fan.relayout()
	var low := fan.content_rect()
	assert_almost_eq(low.position.y, bar.end.y + 2.0, 1.0, "a little under the foot: just under the foot")
	assert_true(fx.reachable(fan.grip()), "under the foot the grip takes the mouse")
	# ...or over its top, on the opponent's half.
	fan._free_at = Vector2(bar.position.x + 60.0, bar.position.y - high + 12.0)
	fan.relayout()
	var up := fan.content_rect()
	assert_almost_eq(up.end.y, bar.position.y, 0.5, "a little over the top: just over the bar")
	assert_true(fx.reachable(fan.grip()), "over the bar the grip takes the mouse")
	await _check_whole(fan, "just over the bar")


func test_a_longer_sentence_moves_the_fan_from_under_the_bar_and_back() -> void:
	Settings.set_value("opp_hand_stack_pos", WINDOW_ASIDE)
	await fx.turn(Fixture.SIDEWAYS)
	await _open(3)
	var place := Vector2(_bar().end.x + 6.0, _half(0).position.y - 70.0)
	await _close()
	Settings.set_value(FanHand.POS_KEY, place)
	var fan := await _open(3)
	assert_eq(fan.content_rect().position, place, "beside the bar, across the seam")
	fx.screen._set_prompt("Illegal blocker. It can't block creatures whose power is at least this creature's toughness")
	await wait_process_frames(3)
	var longer := _bar()
	assert_gt(longer.end.x, place.x + 40.0, "control: the bar grew over the fan's place")
	var box := fan.content_rect()
	assert_false(box.intersects(longer), "the fan %s stands clear of the longer bar %s" % [box, longer])
	assert_true(fx.reachable(fan.grip()), "its grip takes the mouse")
	assert_eq(Settings.get_value(FanHand.POS_KEY, null), place, "the place itself is kept as it was said")
	fx.screen._set_prompt("Done")
	await wait_process_frames(3)
	assert_lt(_bar().end.x, place.x, "control: the bar short again")
	assert_eq(fan.content_rect().position, place, "the sentence gone, the fan is back at its place")


# ----------------------------------------------------- remembered places --

func test_a_remembered_place_over_the_other_half_comes_back_there() -> void:
	Settings.set_value("opp_hand_stack_pos", WINDOW_ASIDE)
	await fx.turn(Fixture.SIDEWAYS)
	# Over the opponent's lands; and over their creatures, just over the bar.
	for place in [Vector2(500.0, 150.0), Vector2(400.0, 240.0)]:
		Settings.set_value(FanHand.POS_KEY, place)
		var fan := await _open(7)
		assert_true(fan.moved(), "control: a moved fan")
		assert_eq(fan.content_rect().position, place, "the fan is where it was left")
		await _check_whole(fan, "remembered at %s" % place)
		assert_eq(Settings.get_value(FanHand.POS_KEY, null), place, "the place itself is kept")
		await _close()


func test_a_place_on_your_half_shows_where_it_was() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	# As an earlier version kept it: under the bar's foot, and by the foot of
	# the screen.
	await _open(7)
	var foot := _bar().end.y + 2.0
	var low := _half(0).end.y - 140.0
	await _close()
	for place in [Vector2(520.0, foot), Vector2(380.0, foot), Vector2(470.0, 520.0), Vector2(366.0, low)]:
		Settings.set_value(FanHand.POS_KEY, place)
		var fan := await _open(7)
		assert_eq(fan.content_rect().position, place, "the fan is where it was left")
		assert_true(fx.reachable(fan.grip()), "its grip takes the mouse at %s" % place)
		await _close()


func test_a_place_outside_the_table_comes_back_into_view() -> void:
	Settings.set_value("opp_hand_stack_pos", WINDOW_ASIDE)
	await fx.turn(Fixture.SIDEWAYS)
	# Over the sidebar, far off the canvas either way, and on the bar itself.
	for lost in [Vector2(20.0, 120.0), Vector2(5000.0, -300.0), Vector2(-4000.0, 9000.0), Vector2(600.0, 392.0)]:
		Settings.set_value(FanHand.POS_KEY, lost)
		var fan := await _open(7)
		assert_true(fan.moved(), "control: a moved fan")
		await _check_whole(fan, "remembered at %s" % lost)
		assert_eq(Settings.get_value(FanHand.POS_KEY, null), lost, "the place itself is kept as it was said")
		await _close()


func test_a_place_that_is_no_point_is_home() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	Settings.set_value(FanHand.POS_KEY, Vector2(NAN, 120.0))
	var fan := await _open(7)
	assert_false(fan.moved(), "no place: home")
	await _check_home(fan, "a place that is no point")


# ---------------------------------------------------------------- at home --

func test_at_home_the_fan_lies_where_it_always_did() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	await _check_home(fan, "never moved")
	var half := _half(0)
	var creatures := fx.screen._field_rows[0][DuelScreen.Row.CREATURES] as Control
	# Away, the table has the fan's row back: the creatures' row at the foot.
	await _drag_grip(fan, Vector2(-60.0, -150.0))
	assert_true(fan.moved(), "control: moved")
	assert_almost_eq(Fixture.drawn(creatures).end.y, half.end.y - DuelScreen.BOARD_INSET_V - SqueezeColumn.SEPARATION, 0.01,
		"away, the creatures' row has the fan's row")
	# A double-click on the grip puts it home: as it was.
	var at := Fixture.drawn(fan.grip()).get_center()
	fx.point(at)
	await _button(at, true, MOUSE_BUTTON_LEFT, true)
	await _button(at, false)
	await wait_process_frames(3)
	assert_false(Settings.has_value(FanHand.POS_KEY), "home: no place remembered")
	await _check_home(fan, "put home by a double-click")


func test_a_card_moved_by_hand_onto_the_fans_bare_row_is_still_that_cards() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(3)
	var half := _half(0)
	var mountain: CardInstance = null
	for inst in fx.screen.game.players[0].battlefield:
		if inst.data.card_name == "Mountain":
			mountain = inst
	# Parked at the foot of your half, on the fan's row, left of its cards.
	fx.screen._place_card(0, mountain, Vector2(half.position.x + 20.0, half.end.y - MiniCard.SIZE.y))
	fx.screen._refresh()
	await wait_process_frames(3)
	var parked := fx.widget(mountain)
	var box := Fixture.drawn(parked)
	assert_true(fan.get_global_rect().intersects(box), "control: the card lies on the fan's row")
	assert_false(fan.content_rect().intersects(box), "control: beside the fan's cards")
	assert_true(_finds(parked, box.get_center()), "the card moved by hand takes the mouse on the fan's bare row")
	assert_true(_finds(fan, Vector2(box.end.x + 12.0, box.get_center().y)), "beside it the bare row is the fan's")
	assert_true(fx.reachable(fan.grip()), "and the grip is the grip")


func test_the_fans_card_takes_the_click_over_a_card_moved_under_it() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	var mountain: CardInstance = null
	for inst in fx.screen.game.players[0].battlefield:
		if inst.data.card_name == "Mountain":
			mountain = inst
	var over := fan.get_child(3) as Control
	fx.screen._place_card(0, mountain, over.global_position + Vector2(-10.0, 10.0))
	fx.screen._refresh()
	await wait_process_frames(3)
	var parked := fx.widget(mountain)
	over = fan.get_child(3) as Control
	var at := _strip(over)
	assert_true(Fixture.drawn(parked).has_point(at), "control: the card moved by hand lies under the fan's card there")
	assert_lt(parked.z_index + (parked.get_parent() as Control).z_index, FanHand.FRONT_Z, "control: and is drawn under it")
	assert_true(_finds(over, at), "the fan's card, drawn on top, takes the click meant for it")


func test_upright_and_back_the_fan_is_where_it_was() -> void:
	fx.switch(true)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	assert_false(fan.upright, "control: sideways")
	await _check_home(fan, "before the turn")
	var parent := fan.get_parent()
	# Upright the table holds the fan, and your half's column has no row for it.
	await fx.turn(Vector2i(720, 1280))
	await wait_process_frames(3)
	assert_true(fan.upright, "control: upright")
	assert_eq(fan.get_parent(), fx.screen._upright, "upright the table holds the fan itself")
	var column := fx.screen._half_rows[0] as Control
	var creatures := fx.screen._field_rows[0][DuelScreen.Row.CREATURES] as Control
	assert_almost_eq(Fixture.drawn(creatures).end.y, Fixture.drawn(column).end.y, 0.01,
		"upright the creatures' row is the column's last: no row kept for the fan")
	await fx.turn(Fixture.SIDEWAYS)
	await wait_process_frames(3)
	assert_false(fan.upright, "control: sideways again")
	assert_eq(fan.get_parent(), parent, "the fan is back where the table took it from")
	await _check_home(fan, "after the turn")


# ------------------------------------------- it works there as on your half --

func test_two_rows_and_a_sliding_row_work_over_the_other_half() -> void:
	Settings.set_value("opp_hand_stack_pos", WINDOW_ASIDE + Vector2(0.0, 700.0))
	await fx.turn(Fixture.SIDEWAYS)
	for n in [12, 20]:
		var fan := await _open(n)
		var home := fan.content_rect()
		await _drag_grip(fan, Vector2(-60.0, -560.0))
		var box := fan.content_rect()
		assert_almost_eq(box.position.y, home.position.y - 560.0, 1.0, "%d cards: over the opponent's half" % n)
		assert_eq(fan.rows(), 2, "control: %d cards in two rows" % n)
		await _check_whole(fan, "%d cards over the opponent's half" % n)
		var behind := 0
		for c in fan.get_children():
			if (c as Control).z_index < FanHand.FRONT_Z and (c as Control).z_index < FanHand.MOVED_BACK_Z:
				behind += 1
		assert_eq(behind, 0, "%d cards: the row behind stands over the table's cards" % n)
		if n == 20:
			assert_true(fan.sliding(), "control: twenty cards slide")
			var card := fan.get_child(fan.get_child_count() - 1) as Control
			await _wheel(_strip(card), MOUSE_BUTTON_WHEEL_UP)
			assert_almost_eq(fan.slide_back(), fan.slide_spacing(), 0.5, "the wheel slides the row there")
			await fx.tap(fan.tab(-1))
			await get_tree().create_timer(FanHand.GLIDE_SECONDS + 0.2).timeout
			await wait_process_frames(2)
			assert_gt(fan.slide_back(), fan.slide_spacing() + 1.0, "the left tab slides it on")
			await _check_whole(fan, "20 cards, slid")
		await _close()
		Settings.clear_value(FanHand.POS_KEY)


func test_the_hover_and_the_card_menu_work_over_the_other_half() -> void:
	Settings.set_value("opp_hand_stack_pos", WINDOW_ASIDE)
	Settings.set_value(FanHand.POS_KEY, Vector2(480.0, 150.0))
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	assert_eq(fan.content_rect().position, Vector2(480.0, 150.0), "control: over the opponent's half")
	var card := fan.get_child(2) as MiniCard
	var rest := card.position.y
	fx.point(_strip(card))
	await wait_process_frames(2)
	assert_almost_eq(card.position.y, rest - FanHand.HOVER_RAISE, 0.01, "the card under the pointer rises")
	assert_eq(fx.screen._card_preview._shown, card.instance, "and the Showcase shows it")
	# A right-click opens the card's mini-menu.
	var at := _strip(card)
	await _button(at, true, MOUSE_BUTTON_RIGHT)
	await _button(at, false, MOUSE_BUTTON_RIGHT)
	assert_eq(fx.screen._card_menu_inst, card.instance, "a right-click opens that card's menu")
	fx.screen._card_menu.hide()
	await wait_process_frames(1)


func test_over_the_other_half_the_fan_lies_under_the_windows_as_on_yours() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	await _open(3)
	# The opponent's hand window at its own corner, just over the seam.
	var window := Fixture.drawn(fx.screen._hand_rows[0])
	await _close()
	# The second card's strip under the window's title bar.
	var place := Vector2(window.get_center().x - 142.0, window.get_center().y - 56.0)
	Settings.set_value(FanHand.POS_KEY, place)
	var fan := await _open(3)
	assert_eq(fan.content_rect().position, place, "control: the fan under the window")
	var card := fan.get_child(1) as Control
	var at := _strip(card)
	assert_true(window.has_point(at), "control: the card's strip %s under the window %s" % [at, window])
	var held := fx.screen._hand_rows[0] as Control
	fx.point(at)
	var under := get_viewport().gui_get_hovered_control()
	assert_true(under == held or (under != null and held.is_ancestor_of(under)), "the window takes the mouse over the fan")
	assert_true(_finds(fan.get_child(0) as Control, _strip(fan.get_child(0) as Control)), "a card beside the window is the fan's")
	assert_true(fx.reachable(fan.grip()), "and so is the grip")
	# The table's cards lie under the fan: a card of the opponent's there.
	var theirs: Control = null
	for inst in fx.screen.game.players[1].battlefield:
		var w := fx.widget(inst)
		if w != null and Fixture.drawn(w).has_point(_strip(fan.get_child(0) as Control)):
			theirs = w
	if theirs == null:
		Settings.set_value(FanHand.POS_KEY, Vector2(400.0, 240.0))
		await _close()
		fan = await _open(7)
		for inst in fx.screen.game.players[1].battlefield:
			var w := fx.widget(inst)
			if w != null and Fixture.drawn(w).has_point(_strip(fan.get_child(0) as Control)):
				theirs = w
	assert_not_null(theirs, "control: a card of the opponent's under the fan's first card")
	assert_true(_finds(fan.get_child(0) as Control, _strip(fan.get_child(0) as Control)), "the fan's card takes the mouse over the table's")


# ------------------------------------------------------------ the pad's way --

func test_a_pad_step_carries_the_fan_over_the_bar_not_back_against_it() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	var bar := _bar()
	fan._free_at = Vector2(bar.position.x + 60.0, bar.end.y + 30.0)
	fan.relayout()
	assert_gt(fan.content_rect().position.y, bar.end.y, "control: under the bar's foot")
	var steps := 0
	while fan.content_rect().end.y > bar.position.y + 0.5 and steps < 12:
		fan._pad_step(Vector2.UP)
		steps += 1
		assert_false(fan.content_rect().intersects(bar), "step %d up: not under the bar" % steps)
	assert_lte(fan.content_rect().end.y, bar.position.y + 0.5, "the D-pad carries the fan over the bar")
	assert_lte(steps, 2, "in a press or two")
	steps = 0
	while fan.content_rect().position.y < bar.end.y and steps < 12:
		fan._pad_step(Vector2.DOWN)
		steps += 1
		assert_false(fan.content_rect().intersects(bar), "step %d down: not under the bar" % steps)
	assert_gte(fan.content_rect().position.y, bar.end.y, "and back under its foot")
	assert_lte(steps, 2, "in a press or two")
	# The stick carries it under the pad's pointer: over the bar too.
	fan._pad_grab = Vector2.ZERO
	var grip := fan.grip()
	fan._pad_follow(Vector2(grip.get_global_transform_with_canvas() * (grip.size / 2.0)) + Vector2(0.0, -260.0))
	assert_lte(fan.content_rect().end.y, bar.position.y + 0.5, "the stick carries it over the bar")
	await _check_whole(fan, "carried over the bar")

extends GutTest
## THE COMPACT, MOVABLE FAN (campaign 2026-12-19, hfan round 3). The owner:
## "The fan on full screen should have 7 cards max! And the whole fan should
## be movable." Picks: seven at most "Everywhere - the goal is to make the
## fan more compact and not take the whole screen width"; movable "Drag a
## grip, both tables".
##
## A row of the fan shows seven cards at most, and the fan is only as wide
## as its row, centred under its home. Past seven: with `Big hand: Sliding
## row` (and always upright) the row slides; with `Two rows` a second row of
## up to seven goes behind, and past fourteen both rows slide as one. A grip
## at the fan's top left drags the whole fan anywhere on the table, kept on
## the canvas; the place is remembered apart sideways and upright, and a
## double-click on the grip puts the fan home. A drag of the grip plays
## nothing.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")
const Rows := preload("res://tests/ui/test_c1218h_hfan_sliding_row.gd")

const COUNTS: Array[int] = [5, 7, 8, 14, 15, 30]
const WIDE := Vector2i(1920, 1080)
const PHONES: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560)]

var fx: Fixture
var _kept := {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	Settings.clear_value(ArrangeButton.KEPT_MINE)   # kept between duels (issue #37)
	Settings.clear_value(ArrangeButton.KEPT_THEIRS)
	fx = Fixture.new(self)
	fx.save()
	for key in [FanHand.BIG_HAND_KEY, FanHand.POS_KEY, FanHand.POS_KEY_UPRIGHT]:
		_kept[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	Settings.set_value("hand_style", "fan")


func after_each() -> void:
	Settings.clear_value(ArrangeButton.KEPT_MINE)   # kept between duels (issue #37)
	Settings.clear_value(ArrangeButton.KEPT_THEIRS)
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
	if fx.screen != null and is_instance_valid(fx.screen):
		fx.screen.queue_free()
	if fx.stage != null and is_instance_valid(fx.stage):
		fx.stage.queue_free()
	fx.screen = null
	fx.stage = null
	await wait_process_frames(2)


func _canvas() -> Rect2:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)


## The cards of each row, in hand order: [back, front] (back empty for one row).
static func rows_of(fan: FanHand) -> Array:
	var back: Array = []
	var front: Array = []
	for c in fan.get_children():
		if (c as Control).z_index < FanHand.FRONT_Z:
			back.append(c)
		else:
			front.append(c)
	return [back, front]


## The cards of [param row] whose own strip reads now: inside the fan's
## window when it slides, every visible card when it does not.
static func reading_in(fan: FanHand, row: Array) -> int:
	var count := 0
	var w := fan.window_x()
	for i in row.size():
		var c: Control = row[i]
		if not c.visible:
			continue
		if not fan.sliding():
			count += 1
			continue
		var x := c.position.x - fan.shift().x
		var strip := FanHand.CARD_SIZE.x if i == row.size() - 1 else FanHand.MIN_SPACING
		if x >= w.x - 6.5 and x + strip <= w.y + 6.5:
			count += 1
	return count


## The fan's spacing in [param row]: every gap equal, and that gap.
static func spacing_of(row: Array) -> float:
	if row.size() < 2:
		return FanHand.MAX_SPACING
	var gap := (row[1] as Control).position.x - (row[0] as Control).position.x
	for i in range(1, row.size()):
		if absf((row[i] as Control).position.x - (row[i - 1] as Control).position.x - gap) > 0.01:
			return -1.0
	return gap


## Today's one-row fan of [param k] cards at [param width] (0.80.0's own
## arithmetic): the left edge of the row and its spacing.
static func today_row(k: int, width: float) -> Vector2:
	var spacing: float = minf(FanHand.MAX_SPACING, (width - FanHand.CARD_SIZE.x - 20.0) / maxf(k - 1, 1))
	var total: float = spacing * (k - 1) + FanHand.CARD_SIZE.x
	return Vector2((width - total) / 2.0, spacing)


func _check_shape(fan: FanHand, n: int, choice: int, label: String) -> void:
	var cap := mini(FanHand.ROW_MOST, FanHand.row_capacity(fan.size.x))
	var slides := fan.upright or choice == FanHand.SLIDING_ROW
	var want_rows := 1 if (n <= cap or slides) else 2
	var want_slide := n > (cap if slides else 2 * cap)
	assert_eq(fan.row_most(), cap, label + ": seven a row at most")
	assert_eq(fan.sliding(), want_slide, label + ": sliding %s" % want_slide)
	assert_eq(fan.rows(), want_rows, label + ": %d row(s)" % want_rows)
	assert_eq(fan.custom_minimum_size.y, FanHand.ONE_ROW_HEIGHT
		+ (FanHand.BACK_ROW_RISE if want_rows == 2 else 0.0), label + ": its height")
	var rows := rows_of(fan)
	var dealt := 0
	for r in rows:
		dealt += (r as Array).size()
		if (r as Array).is_empty():
			continue
		assert_lte(reading_in(fan, r), FanHand.ROW_MOST, label + ": a row reads seven at most")
		var gap := spacing_of(r)
		assert_true(gap >= FanHand.MIN_SPACING - 0.01 and gap <= FanHand.MAX_SPACING + 0.01,
			"%s: a row's spacing %.1f legible and no looser than three quarters of a card" % [label, gap])
		if not want_slide:
			assert_eq(reading_in(fan, r), (r as Array).size(), label + ": every card of a row that does not slide reads")
	assert_eq(dealt, n, label + ": every card dealt")
	if n <= cap:
		# Seven or fewer: today's fan of that many, card for card.
		var row: Array = rows[1]
		var want := today_row(n, fan.size.x)
		assert_almost_eq((row[0] as Control).position.x, want.x, 0.01, label + ": where today's fan starts")
		assert_almost_eq(spacing_of(row), want.y, 0.01, label + ": at today's spacing")
	# The fan as drawn: on the canvas, centred under its home, and (sideways)
	# never the whole width.
	var box := fan.content_rect()
	var home := fan.get_global_rect()
	assert_true(_canvas().grow(0.5).encloses(box), "%s: the fan %s on the canvas" % [label, box])
	assert_almost_eq(box.get_center().x, home.get_center().x, 1.0, label + ": centred under its home")
	if not fan.upright:
		assert_lt(box.size.x, home.size.x, label + ": narrower than the whole table")
		assert_lte(box.size.x, 6.0 * FanHand.MAX_SPACING + FanHand.CARD_SIZE.x
			+ 2.0 * (FanHand.ARROW_W + FanHand.TAB_GAP) + 0.5, label + ": no wider than a row of seven and its tabs")
	if want_slide:
		for d in [-1, 1]:
			assert_true(fan.tab(d) != null and fan.tab(d).is_visible_in_tree(), "%s: tab %d" % [label, d])
			assert_true(box.grow(0.5).encloses(Fixture.drawn(fan.tab(d))), "%s: tab %d hugs the row" % [label, d])
		assert_true(box.grow(0.5).encloses(fan.bar_rect()), label + ": the bar under the row")
	else:
		assert_true(fan.tab(-1) == null or not fan.tab(-1).is_visible_in_tree(), label + ": no tabs")


# ------------------------------------------------------------ the shapes --

func test_sideways_a_row_holds_seven_at_most_and_the_fan_is_compact() -> void:
	fx.switch(false)
	for choice in [FanHand.TWO_ROWS, FanHand.SLIDING_ROW]:
		FanHand.set_big_hand(choice)
		for size in [Fixture.SIDEWAYS, WIDE]:
			await fx.turn(size)
			for n in COUNTS:
				var fan := await _open(n)
				_check_shape(fan, n, choice, "%dx%d %s, %d cards" % [size.x, size.y,
					FanHand.BIG_HAND_WORDS[choice], n])
				await _close()


func test_upright_a_row_holds_seven_at_most_and_slides_past_it() -> void:
	fx.switch(true)
	for choice in [FanHand.TWO_ROWS, FanHand.SLIDING_ROW]:
		FanHand.set_big_hand(choice)
		for size in PHONES:
			await fx.turn(size)
			for n in COUNTS:
				var fan := await _open(n)
				assert_true(fan.upright, "control: upright")
				_check_shape(fan, n, choice, "%dx%d %s, %d cards" % [size.x, size.y,
					FanHand.BIG_HAND_WORDS[choice], n])
				await _close()


# -------------------------------------------------------------- the grip --

func _grip_at(fan: FanHand) -> Vector2:
	return Fixture.drawn(fan.grip()).get_center()


func _drag_grip(fan: FanHand, by: Vector2) -> void:
	var at := _grip_at(fan)
	fx.point(at)
	await _button(at, true)
	for i in range(1, 7):
		var m := InputEventMouseMotion.new()
		m.position = at + by * i / 6.0
		m.global_position = m.position
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(m, true)
		await wait_process_frames(1)
	await _button(at + by, false)
	await wait_process_frames(3)


func _button(at: Vector2, down: bool, double := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.double_click = double
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)
	await wait_process_frames(1)


func test_the_grip_drags_the_whole_fan_and_each_table_remembers_its_place() -> void:
	fx.switch(true)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	var g := fan.grip()
	assert_not_null(g, "the grip")
	if g == null:
		return
	assert_true(g.is_visible_in_tree(), "the grip shows")
	assert_false(fan.moved(), "control: at home")
	var home := fan.content_rect()
	var hand_before := fx.screen.game.players[0].hand.size()
	await _drag_grip(fan, Vector2(-60.0, -200.0))
	var moved := fan.content_rect()
	assert_true(fan.moved(), "moved")
	assert_almost_eq(moved.position.x, home.position.x - 60.0, 1.0, "the whole fan followed the grip across")
	assert_almost_eq(moved.position.y, home.position.y - 200.0, 1.0, "and up")
	assert_eq(fan.custom_minimum_size.y, 0.0, "its home row given back to the table")
	assert_eq(fx.screen.mode, DuelScreen.Mode.NORMAL, "a drag of the grip plays nothing")
	assert_null(fx.screen._pending_card, "nothing waits to be cast")
	assert_eq(fx.screen.game.players[0].hand.size(), hand_before, "no card left the hand")
	assert_true(Settings.get_value(FanHand.POS_KEY, null) is Vector2, "the place remembered sideways")
	assert_false(Settings.has_value(FanHand.POS_KEY_UPRIGHT), "the upright place untouched")
	# A card of the moved fan still plays at a tap.
	var bolt := fan.get_child(0) as MiniCard
	assert_true(bolt.castable, "control: Lightning Bolt castable")
	await fx.click(Rows.on_strip(bolt))
	await wait_process_frames(2)
	assert_true(fx.screen.mode != DuelScreen.Mode.NORMAL or fx.screen._pending_card != null,
		"a tap on a card of the moved fan plays it")
	await _close()
	# The next duel opens the fan where it was left.
	fan = await _open(7)
	assert_true(fan.moved(), "reopened: still moved")
	assert_almost_eq(fan.content_rect().position.x, moved.position.x, 1.0, "reopened where it was left")
	assert_almost_eq(fan.content_rect().position.y, moved.position.y, 1.0)
	# Upright the fan has its own place: home until moved there.
	await fx.turn(PHONES[0])
	assert_true(fx.screen.upright_on(), "control: turned upright")
	await wait_process_frames(3)
	assert_false(fan.moved(), "upright: at its own home")
	await _drag_grip(fan, Vector2(30.0, -200.0))
	assert_true(fan.moved(), "upright: moved")
	assert_true(Settings.get_value(FanHand.POS_KEY_UPRIGHT, null) is Vector2, "the upright place remembered")
	var upright_place: Variant = Settings.get_value(FanHand.POS_KEY_UPRIGHT, null)
	await fx.turn(Fixture.SIDEWAYS)
	await wait_process_frames(3)
	assert_true(fan.moved(), "sideways again: its own place")
	assert_almost_eq(fan.content_rect().position.x, moved.position.x, 1.0, "the sideways place kept")
	assert_eq(Settings.get_value(FanHand.POS_KEY_UPRIGHT, null), upright_place, "the upright place kept")


func test_a_double_click_on_the_grip_puts_the_fan_home() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	FanHand.set_big_hand(FanHand.SLIDING_ROW)
	var fan := await _open(20)
	assert_true(fan.sliding(), "control: a sliding row (the grip tops the left tab)")
	var home := fan.content_rect()
	await _drag_grip(fan, Vector2(0.0, -200.0))
	assert_true(fan.moved(), "control: moved")
	var at := _grip_at(fan)
	fx.point(at)
	await _button(at, true)
	await _button(at, false)
	await _button(at, true, true)
	await _button(at, false)
	await wait_process_frames(3)
	assert_false(fan.moved(), "a double-click: home")
	assert_false(Settings.has_value(FanHand.POS_KEY), "the place forgotten")
	assert_eq(fan.custom_minimum_size.y, FanHand.ONE_ROW_HEIGHT, "its row taken back")
	var back := fan.content_rect()
	assert_almost_eq(back.position.x, home.position.x, 1.0, "back where it was")
	assert_almost_eq(back.position.y, home.position.y, 1.0)


func test_the_fan_stays_on_the_canvas() -> void:
	fx.switch(true)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(14)
	await _drag_grip(fan, Vector2(3000.0, 3000.0))
	assert_true(fan.moved(), "control: moved")
	assert_true(_canvas().grow(0.5).encloses(fan.content_rect()), "dragged past the corner: still on the canvas")
	var kept: Vector2 = Settings.get_value(FanHand.POS_KEY, Vector2(-1, -1))
	assert_true(_canvas().grow(0.5).has_point(kept), "the place kept is on the canvas")
	await _drag_grip(fan, Vector2(-3000.0, -3000.0))
	assert_true(_canvas().grow(0.5).encloses(fan.content_rect()), "and past the other corner")
	# Arrange, and a turn of the device and back, keep it there.
	fx.screen._arrange_button.pressed.emit()
	await wait_process_frames(3)
	assert_true(_canvas().grow(0.5).encloses(fan.content_rect()), "after Arrange")
	await fx.turn(PHONES[1])
	await wait_process_frames(3)
	assert_true(_canvas().grow(0.5).encloses(fan.content_rect()), "upright")
	await fx.turn(Fixture.SIDEWAYS)
	await wait_process_frames(3)
	assert_true(_canvas().grow(0.5).encloses(fan.content_rect()), "sideways again")
	assert_true(fan.moved(), "still where it was put")


func test_the_grip_is_a_finger_large_upright_and_takes_the_finger() -> void:
	fx.switch(true)
	for size in PHONES:
		await fx.turn(size)
		for n in [5, 20]:
			var fan := await _open(n)
			var label := "%dx%d, %d cards" % [size.x, size.y, n]
			var g := fan.grip()
			assert_not_null(g, label + ": the grip")
			if g == null:
				await _close()
				continue
			var px := fx.pixels_per_unit()
			var r := Fixture.drawn(g)
			assert_true(r.size.x * px >= 56.0 and r.size.y * px >= 48.0, "%s: grip %s px" % [label, r.size * px])
			assert_true(_canvas().grow(0.5).encloses(r), label + ": the grip on the canvas")
			assert_true(fx.reachable(g), label + ": the grip takes a finger")
			if fan.sliding():
				assert_true(fx.reachable(fan.tab(-1)), label + ": the left tab still takes one")
				assert_false(r.intersects(Fixture.drawn(fan.tab(-1)).grow(-0.5)), label + ": the grip clear of the tab")
			assert_eq(fx.faults().size(), 0, label + ": " + "; ".join(fx.faults()))
			await _close()

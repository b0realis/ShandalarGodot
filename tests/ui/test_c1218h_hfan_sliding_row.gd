extends GutTest
## THE SLIDING ROW (campaign 2026-12-18, hfan; the owner's pick "B one
## sliding row"): on the upright table, once your hand no longer fits one
## legible row of the fan, the fan is ONE row at legible spacing that slides
## under a finger, the wheel and the pad's right stick, with a tab at each
## end (dim at its end, glowing while a card you can play now lies that way)
## and a slim bar under the row. A draw brings the newest card back whole; a
## card played leaves the view where it is; a drag slides and never plays,
## a tap still plays. A hand that fits one row is the fan as it was.
## Sideways the fan is today's two rows unless `Big hand:` says
## `Sliding row` (Duel Screen Options; off by default).

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

## The hand, oldest first. With a Mountain and a Forest untapped and the
## turn's land played, 1-3 (Lightning Bolt, Giant Growth, Llanowar Elves),
## 16 (Kird Ape) and 30 (Grizzly Bears) can be cast.
const HAND30 := ["Lightning Bolt", "Giant Growth", "Llanowar Elves", "Shivan Dragon", "Forest",
	"Craw Wurm", "Hill Giant", "Mountain", "Stone Rain", "War Mammoth", "Tranquility",
	"Earth Elemental", "Ironroot Treefolk", "Gray Ogre", "Giant Spider", "Kird Ape",
	"Uthden Troll", "Fire Elemental", "Durkwood Boars", "Thicket Basilisk", "Pyrotechnics",
	"Tsunami", "Hurloon Minotaur", "Keldon Warlord", "Forest", "Lure", "Orcish Artillery",
	"Mountain", "Shatter", "Grizzly Bears"]
const MINE := ["Mountain", "Forest", "Wall of Wood", "Elvish Archers"]
const PHONES: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560)]
## The names that read at once at rest, at least: 7 on the 125% canvas,
## 5 on the 150% one (the tabs and the end cards' tilt take the rest).
const READS := {Vector2i(720, 1280): 7, Vector2i(720, 1560): 5}

var fx: Fixture
var _kept_big_hand: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	_kept_big_hand = Settings.get_value(FanHand.BIG_HAND_KEY, null) \
		if Settings.has_value(FanHand.BIG_HAND_KEY) else null
	Settings.clear_value(FanHand.BIG_HAND_KEY)
	Settings.set_value("hand_style", "fan")


func after_each() -> void:
	if _kept_big_hand == null:
		Settings.clear_value(FanHand.BIG_HAND_KEY)
	else:
		Settings.set_value(FanHand.BIG_HAND_KEY, _kept_big_hand)
	await fx.restore()


# ------------------------------------------------------------- helpers --

static func board(n: int) -> DuelPosition:
	var p := DuelPosition.new()
	for c in MINE:
		p.add(0, DuelPosition.TABLE, c)
	for i in n:
		p.add(0, DuelPosition.HAND, HAND30[i % HAND30.size()])
	for c in Fixture.THEIRS:
		p.add(1, DuelPosition.TABLE, c)
	for c in Fixture.THEIR_HAND:
		p.add(1, DuelPosition.HAND, c)
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	return p


## A duel with a hand of [param n], the turn's land played; its fan.
func _open(n: int, config: DuelConfig = null) -> FanHand:
	await fx.open(board(n), config)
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


func _cards(fan: FanHand) -> Array:
	return fan.get_children()


func _card(fan: FanHand, card_name: String) -> MiniCard:
	for c in fan.get_children():
		if c is MiniCard and (c as MiniCard).instance.data.card_name == card_name:
			return c
	return null


## A point on [param card]'s own exposed strip (its left part, under the name).
static func on_strip(card: Control) -> Vector2:
	return card.get_global_transform() * Vector2(26.0, 46.0)


## The cards whose names read now: the card's own strip (MIN_SPACING, or the
## whole card for the last) lies between the two tabs.
func _reading(fan: FanHand) -> Array:
	var out: Array = []
	var left := Fixture.drawn(fan.tab(-1)).end.x
	var right := Fixture.drawn(fan.tab(1)).position.x
	var cards := _cards(fan)
	for i in cards.size():
		var c: Control = cards[i]
		if not c.visible:
			continue
		var x := (fan.get_global_transform() * c.position).x
		var strip := FanHand.CARD_SIZE.x if i == cards.size() - 1 else FanHand.MIN_SPACING
		if x >= left - 0.5 and x + strip <= right + 0.5:
			out.append(c)
	return out


## Today's two-row fan, worked out by hand (FanHand.relayout as it stood
## at 0.80.0): each card's position, turn and z for [param n] cards at
## [param width].
static func today(n: int, width: float) -> Array:
	var out: Array = []
	var cap := FanHand.row_capacity(width)
	var back := 0
	if n > cap:
		back = n / 2 + n % 2
	var front_top := 8.0 + (FanHand.BACK_ROW_RISE if back > 0 else 0.0)
	for row in 2:
		var k := back if row == 0 else n - back
		var top := 8.0 if row == 0 else front_top
		if k == 0:
			continue
		var spacing: float = minf(FanHand.MAX_SPACING, (width - FanHand.CARD_SIZE.x - 20.0) / maxf(k - 1, 1))
		var total: float = spacing * (k - 1) + FanHand.CARD_SIZE.x
		var start_x: float = (width - total) / 2.0
		for i in k:
			var t := 0.5 if k == 1 else float(i) / (k - 1)
			out.append({"position": Vector2(start_x + i * spacing,
				top + FanHand.ARC_DROP * 4.0 * (t - 0.5) * (t - 0.5)),
				"rotation": lerpf(-FanHand.MAX_TILT_DEGREES, FanHand.MAX_TILT_DEGREES, t),
				"z": i if row == 0 else FanHand.FRONT_Z + i})
	return out


func _assert_today(fan: FanHand, label: String) -> void:
	var cards := _cards(fan)
	var want := today(cards.size(), fan.size.x)
	assert_false(fan.sliding(), label + ": not a sliding row")
	assert_eq(fan.custom_minimum_size.y, FanHand.ONE_ROW_HEIGHT
		+ (FanHand.BACK_ROW_RISE if cards.size() > FanHand.row_capacity(fan.size.x) else 0.0),
		label + ": today's height")
	var off := 0
	for i in cards.size():
		var c: Control = cards[i]
		if not c.visible or c.position.distance_to(want[i].position) > 0.01 \
				or absf(c.rotation_degrees - float(want[i].rotation)) > 0.01 or c.z_index != int(want[i].z):
			off += 1
	assert_eq(off, 0, "%s: every card where today's fan deals it" % label)
	assert_true(fan.tab(-1) == null or not fan.tab(-1).is_visible_in_tree(), label + ": no tabs")


func _press(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)


func _move(at: Vector2, held: bool) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	get_viewport().push_input(m, true)


## A press at [param at], dragged [param dx] in steps, released.
func _drag(at: Vector2, dx: float) -> void:
	_move(at, false)
	_press(at, true)
	await wait_process_frames(1)
	var steps := 6
	for i in range(1, steps + 1):
		_move(at + Vector2(dx * i / steps, 0.0), true)
		await wait_process_frames(1)
	_press(at + Vector2(dx, 0.0), false)
	await wait_process_frames(2)


func _wheel(at: Vector2, button: MouseButton, notches := 1) -> void:
	_move(at, false)
	for i in notches:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = button
			e.pressed = down
			e.factor = 1.0
			e.position = at
			e.global_position = at
			get_viewport().push_input(e, true)
	await wait_process_frames(2)


## A tab's glide has run its course.
func _glided() -> void:
	await get_tree().create_timer(FanHand.GLIDE_SECONDS + 0.2).timeout
	await wait_process_frames(2)


func _began_cast(inst: CardInstance) -> bool:
	var s := fx.screen
	return s.mode != DuelScreen.Mode.NORMAL or s._pending_card != null \
		or not s.game.players[0].hand.has(inst)


# ------------------------------------------------- upright: the shapes --

func test_upright_a_big_hand_is_one_sliding_row_resting_on_the_newest_card() -> void:
	fx.switch(true)
	for size in PHONES:
		await fx.turn(size)
		for n in [12, 20, 30]:
			var label := "%dx%d, %d cards" % [size.x, size.y, n]
			var fan := await _open(n)
			assert_true(fx.screen.upright_on(), label + ": control: upright")
			assert_true(fan.sliding(), label + ": a sliding row")
			assert_eq(fan.custom_minimum_size.y, FanHand.ONE_ROW_HEIGHT, label + ": one row high")
			var cards := _cards(fan)
			var gap := (cards[1] as Control).position.x - (cards[0] as Control).position.x
			var gaps_ok := gap >= FanHand.MIN_SPACING - 0.01
			for i in range(1, cards.size()):
				if not is_equal_approx((cards[i] as Control).position.x - (cards[i - 1] as Control).position.x, gap):
					gaps_ok = false
			assert_true(gaps_ok, label + ": every card the same legible gap apart (%.1f)" % gap)
			assert_eq(fan.slide_back(), 0.0, label + ": at rest")
			assert_gt(fan.slide_room(), 0.0, label + ": room to slide back")
			# Both tabs there, the newer one dim at its end.
			assert_not_null(fan.tab(-1), label + ": the left tab")
			assert_not_null(fan.tab(1), label + ": the right tab")
			assert_true(fan.tab(-1).is_visible_in_tree() and not fan.tab(-1).disabled, label + ": the left tab live")
			assert_true(fan.tab(1).is_visible_in_tree() and fan.tab(1).disabled, label + ": the right tab dim at the end")
			# The newest card whole, clear of the tabs, on the canvas.
			var newest := Fixture.drawn(cards[cards.size() - 1])
			var canvas := Rect2(Vector2.ZERO, fx.canvas())
			assert_true(canvas.encloses(newest), label + ": the newest card on the canvas")
			assert_false(newest.intersects(Fixture.drawn(fan.tab(1))), label + ": the newest card clear of the tab")
			assert_true(newest.end.x <= Fixture.drawn(fan.tab(1)).position.x + 0.5, label + ": left of the tab")
			assert_gte(_reading(fan).size(), int(READS[size]), label + ": names that read at once")
			assert_lte(_reading(fan).size(), FanHand.ROW_MOST, label + ": seven at most (hfan round 3)")
			# The tabs a finger can take, on the canvas, and nothing laid over anything.
			for d in [-1, 1]:
				assert_true(canvas.grow(0.5).encloses(Fixture.drawn(fan.tab(d))), "%s: tab %d on the canvas" % [label, d])
			assert_true(fx.reachable(fan.tab(-1)), label + ": the left tab takes a finger")
			assert_eq(fx.faults().size(), 0, label + ": " + "; ".join(fx.faults()))
			# The slim bar under the row, inside the fan's own height.
			var bar := fan.bar_rect()
			assert_true(bar.has_area(), label + ": the slim bar")
			assert_true(Fixture.drawn(fan).grow(0.5).encloses(bar), label + ": the bar under the row")
			await _close()


func test_upright_a_hand_that_fits_one_row_is_the_fan_as_it_was() -> void:
	fx.switch(true)
	for size in PHONES:
		await fx.turn(size)
		var fits := mini(FanHand.ROW_MOST, FanHand.row_capacity(UprightMode.canvas_for(size).x - 20.0))
		for n in [3, fits]:
			var fan := await _open(n)
			_assert_today(fan, "%dx%d, %d cards" % [size.x, size.y, n])
			await _close()


# --------------------------------------------- upright: moving the row --

func test_a_drag_slides_the_row_and_plays_nothing_and_a_tap_still_plays() -> void:
	fx.switch(true)
	await fx.turn(PHONES[0])
	var fan := await _open(20)
	var ape := _card(fan, "Kird Ape")
	assert_true(ape.visible and ape.castable, "control: Kird Ape in view and castable")
	var inst := ape.instance
	var x_before := (fan.get_global_transform() * ape.position).x
	await _drag(on_strip(ape), 120.0)
	await _glided()
	# Let go, the row glides to the nearest whole card (round 3).
	var whole := roundf(120.0 / fan.slide_spacing()) * fan.slide_spacing()
	assert_almost_eq(fan.slide_back(), whole, 0.5, "the row followed the finger, to a whole card")
	assert_almost_eq((fan.get_global_transform() * ape.position).x, x_before + whole, 0.5, "Kird Ape moved with it")
	assert_false(_began_cast(inst), "a drag plays nothing")
	assert_eq(fx.screen.mode, DuelScreen.Mode.NORMAL, "the duel still waits")
	# A wobble under the slop is still a tap, and a tap plays the card.
	var back := fan.slide_back()
	var at := on_strip(ape)
	_move(at, false)
	_press(at, true)
	_move(at + Vector2(FanHand.SLIDE_SLOP - 3.0, 0.0), true)
	_press(at + Vector2(FanHand.SLIDE_SLOP - 3.0, 0.0), false)
	await wait_process_frames(3)
	assert_eq(fan.slide_back(), back, "a wobble does not slide")
	assert_true(_began_cast(inst), "a tap plays Kird Ape")


func test_the_wheel_and_the_tabs_slide_and_stop_at_the_ends() -> void:
	fx.switch(true)
	await fx.turn(PHONES[0])
	var fan := await _open(30)
	var room := fan.slide_room()
	assert_gt(room, FanHand.MIN_SPACING * 10.0, "control: a long way back")
	# The wheel over a card: up goes toward the first card, a card a notch.
	await _wheel(on_strip(_reading(fan)[2]), MOUSE_BUTTON_WHEEL_UP, 2)
	assert_almost_eq(fan.slide_back(), 2.0 * fan.slide_spacing(), 0.5, "two notches up: two cards back")
	# ...and over the fan's own foot, under the row.
	var foot := Fixture.drawn(fan)
	await _wheel(Vector2(foot.get_center().x, foot.end.y - 4.0), MOUSE_BUTTON_WHEEL_DOWN, 1)
	assert_almost_eq(fan.slide_back(), fan.slide_spacing(), 0.5, "a notch down: a card toward the newest")
	await _wheel(Vector2(foot.get_center().x, foot.end.y - 4.0), MOUSE_BUTTON_WHEEL_DOWN, 5)
	assert_eq(fan.slide_back(), 0.0, "the wheel stops at the newest card")
	# The left tab: a step a press, the tab's step most of the row.
	assert_gte(fan.slide_step(), fan.slide_spacing() * 4.0, "a tab's step is most of the row")
	await fx.tap(fan.tab(-1))
	await _glided()
	assert_almost_eq(fan.slide_back(), fan.slide_step(), 0.5, "the left tab: a step back")
	assert_false(fan.tab(1).disabled, "the right tab live again")
	for i in 12:
		if fan.tab(-1).disabled:
			break
		await fx.tap(fan.tab(-1))
		await _glided()
	assert_almost_eq(fan.slide_back(), room, 0.5, "the left tab stops at the first card")
	assert_true(fan.tab(-1).disabled, "the left tab dim at its end")
	var first := _cards(fan)[0] as Control
	assert_true(_reading(fan).has(first), "the first card's name reads at the start")
	fan.slide_by(1000.0)
	assert_almost_eq(fan.slide_back(), room, 0.5, "never past the first card")
	await fx.tap(fan.tab(1))
	await _glided()
	assert_almost_eq(fan.slide_back(), room - fan.slide_step(), 0.5, "the right tab: a step toward the newest")
	fan.slide_by(-10000.0)
	assert_eq(fan.slide_back(), 0.0, "never past the newest card")


func test_a_draw_brings_the_newest_card_back_whole_and_a_card_played_leaves_the_view() -> void:
	fx.switch(true)
	await fx.turn(PHONES[1])
	var fan := await _open(20)
	fan.slide_by(5.0 * FanHand.MIN_SPACING)
	await wait_process_frames(2)
	var back := fan.slide_back()
	assert_almost_eq(back, 5.0 * FanHand.MIN_SPACING, 0.5, "control: slid back five cards")
	# A card played (discarded here) from the left of the view: the view stays.
	var reading := _reading(fan)
	var keep := reading[reading.size() - 1] as MiniCard
	var keep_x := (fan.get_global_transform() * keep.position).x
	var bolt := _card(fan, "Lightning Bolt").instance
	fx.screen.game.discard_cards(0, [bolt], false)
	fx.screen._refresh()
	await wait_process_frames(3)
	assert_eq(_cards(fan).size(), 19, "control: the card has left the hand")
	assert_almost_eq(fan.slide_back(), back, 0.5, "a card played leaves the view where it was")
	assert_true(is_instance_valid(keep) and keep.get_parent() == fan, "control: the same widget")
	assert_almost_eq((fan.get_global_transform() * keep.position).x, keep_x, 0.5,
		"the cards in view stay where they were")
	# A draw: back to rest, the new card whole at the row's end.
	fx.screen.game.draw_cards(0, 1)
	fx.screen._refresh()
	await wait_process_frames(3)
	assert_eq(fan.slide_back(), 0.0, "a draw brings the row back to rest")
	var cards := _cards(fan)
	var newest := cards[cards.size() - 1] as MiniCard
	assert_eq(newest.instance, fx.screen.game.players[0].hand.back(), "control: the newest card is the last")
	assert_true(_reading(fan).has(newest), "the card drawn reads")
	assert_true(Rect2(Vector2.ZERO, fx.canvas()).encloses(Fixture.drawn(newest)), "the card drawn whole")


func test_a_tab_glows_while_a_card_you_can_play_now_lies_that_way() -> void:
	fx.switch(true)
	await fx.turn(PHONES[0])
	var fan := await _open(20)
	# At rest the cards 1-3 (castable) lie off to the left.
	assert_true(fan.tab_lit(-1), "at rest: the left tab glows (Lightning Bolt and two more)")
	assert_false(fan.tab_lit(1), "at rest: nothing that way")
	fan.slide_by(10000.0)
	await wait_process_frames(2)
	assert_false(fan.tab_lit(-1), "at the start: nothing that way")
	assert_true(fan.tab_lit(1), "at the start: Kird Ape lies to the right")
	# Nothing to pay with: no card can be played, no tab glows.
	for inst in fx.screen.game.players[0].battlefield:
		inst.tapped = true
	fx.screen._refresh()
	await wait_process_frames(3)
	assert_false(fan.tab_lit(-1) or fan.tab_lit(1), "no card to play: no glow")


func test_a_touch_on_a_card_of_the_row_still_raises_the_showcase() -> void:
	fx.switch(true)
	await fx.turn(PHONES[0])
	var fan := await _open(20)
	var card := _reading(fan)[1] as MiniCard
	assert_false(fx.screen._upright.showcase_up(), "control: the Showcase folded")
	fx.point(on_strip(card))
	await wait_process_frames(4)
	assert_true(fx.screen._upright.showcase_up(), "a card of the row touched: the Showcase raised")


# ------------------------------------------------- sideways and off --

func test_sideways_two_rows_hold_seven_each_and_slide_together_past_fourteen() -> void:
	# Round 3 (the compact fan): sideways `Two rows` puts at most seven in a
	# row — a second row of up to seven behind past seven, both rows sliding
	# as one past fourteen; seven or fewer are today's fan.
	fx.switch(true)
	await fx.turn(Fixture.SIDEWAYS)
	for n in [5, 12, 20]:
		var fan := await _open(n)
		var label := "sideways, %d cards" % n
		assert_false(fx.screen.upright_on(), "control: sideways")
		if n <= FanHand.ROW_MOST:
			_assert_today(fan, label)
		else:
			assert_eq(fan.rows(), 2, label + ": two rows")
			assert_eq(fan.sliding(), n > 2 * FanHand.ROW_MOST, label + ": slides past fourteen")
			assert_eq(fan.custom_minimum_size.y, FanHand.ONE_ROW_HEIGHT + FanHand.BACK_ROW_RISE, label + ": two rows high")
		await _close()


func test_the_upright_switch_off_keeps_the_sideways_fan_on_a_phone() -> void:
	fx.switch(false)
	await fx.turn(PHONES[0])
	for n in [6, 12]:
		var fan := await _open(n)
		assert_false(fx.screen.upright_on(), "control: the switch off")
		assert_false(fan.upright, "%d cards: the sideways fan" % n)
		if n <= FanHand.ROW_MOST:
			_assert_today(fan, "switch off, %d cards" % n)
		else:
			assert_eq(fan.rows(), 2, "switch off, %d cards: two rows of up to seven" % n)
			assert_false(fan.sliding(), "switch off, %d cards: not sliding" % n)
		await _close()


func test_sideways_sliding_row_chosen_slides_past_one_row() -> void:
	FanHand.set_big_hand(FanHand.SLIDING_ROW)
	fx.switch(false)
	for size in [Fixture.SIDEWAYS, Vector2i(1920, 1080)]:
		await fx.turn(size)
		var label := "%dx%d" % [size.x, size.y]
		var fits := 0
		for n in [5, 12, 30]:
			var fan := await _open(n)
			fits = mini(FanHand.ROW_MOST, FanHand.row_capacity(fan.size.x))
			if n <= fits:
				_assert_today(fan, "%s, %d cards (fits one row)" % [label, n])
			else:
				assert_true(fan.sliding(), "%s, %d cards: a sliding row" % [label, n])
				assert_eq(fan.custom_minimum_size.y, FanHand.ONE_ROW_HEIGHT, label + ": one row high")
				assert_true(fan.tab(-1).is_visible_in_tree() and fan.tab(1).is_visible_in_tree(), label + ": both tabs")
				var canvas := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(0.5)
				for d in [-1, 1]:
					assert_true(canvas.encloses(Fixture.drawn(fan.tab(d))), "%s: tab %d on the canvas" % [label, d])
				assert_eq(_reading(fan).size(), FanHand.ROW_MOST, label + ": seven read at once")
				assert_true(fan.bar_rect().has_area(), label + ": the slim bar")
				await _wheel(on_strip(_reading(fan)[1]), MOUSE_BUTTON_WHEEL_UP, 1)
				assert_almost_eq(fan.slide_back(), fan.slide_spacing(), 0.5, label + ": the wheel slides it, a card a notch")
			await _close()
		assert_eq(fits, FanHand.ROW_MOST, label + ": control: seven a row sideways")


func test_the_choice_reaches_an_open_duel_when_the_window_closes() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(12)
	assert_false(fan.sliding(), "control: two rows by default")
	fx.screen._open_screen_options()
	await wait_process_frames(2)
	var dialog := fx.screen._screen_options_dialog as OriginalDialog
	var list := dialog.find_child("BigHand", true, false) as OptionButton
	assert_not_null(list, "the Big hand: row")
	if list == null:
		return
	assert_eq(list.item_count, 2, "two ways")
	assert_eq(list.get_item_text(0), "Two rows", "the default first")
	assert_eq(list.get_item_text(1), "Sliding row")
	assert_eq(list.selected, 0, "Two rows by default")
	list.select(1)
	list.item_selected.emit(1)
	assert_eq(FanHand.big_hand(), FanHand.SLIDING_ROW, "the choice written")
	dialog.dismiss()
	await wait_process_frames(4)
	assert_true(fan.sliding(), "the open duel's fan slides now")


func test_duel_screen_options_still_fit_at_every_scale_with_the_row() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	await _open(6)
	for scale in DuelScreenOptions.UI_SCALES:
		Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, scale)
		fx.screen._open_screen_options()
		await wait_process_frames(2)
		var dialog := fx.screen._screen_options_dialog as OriginalDialog
		var label := DuelScreenOptions.scale_words(scale)
		assert_null(dialog.find_child("BodyScroll", true, false), label + ": nothing scrolls")
		assert_almost_eq(dialog.size.y, 500.0, 0.5, label + ": the window as tall as before")
		var drawn := Fixture.drawn(dialog)
		var row := dialog.find_child("BigHand", true, false) as Control
		assert_not_null(row, label + ": the row")
		if row != null:
			assert_true(drawn.grow(0.5).encloses(Fixture.drawn(row)), label + ": the row inside the window")
		var column := dialog._column as Control
		assert_true(column.get_combined_minimum_size().x + 2.0 * OriginalDialog.MARGIN <= dialog.size.x + 1.0,
			"%s: the rows %s as wide as the window %s" % [label, column.get_combined_minimum_size(), dialog.size])
		dialog.dismiss()
		await wait_process_frames(2)


# ------------------------------------------------------ a hotseat duel --

func test_a_hotseat_duel_slides_as_the_local_screen_and_a_private_one_keeps_its_windows() -> void:
	fx.switch(true)
	await fx.turn(PHONES[0])
	# An open hotseat: the bottom seat's hand is the fan, and it slides as at
	# a duel against the computer.
	var fan := await _open(20, DuelConfig.hotseat_default())
	assert_not_null(fan, "control: an open hotseat's bottom hand is the fan")
	if fan != null:
		assert_true(fan.sliding(), "an open hotseat's fan slides upright")
		await _wheel(on_strip(_reading(fan)[1]), MOUSE_BUTTON_WHEEL_UP, 1)
		assert_almost_eq(fan.slide_back(), fan.slide_spacing(), 0.5, "the wheel slides it")
	await _close()
	# A private hotseat: each seat's hand is its own window, never the fan.
	FanHand.set_big_hand(FanHand.SLIDING_ROW)
	for upright in [true, false]:
		fx.switch(upright)
		await fx.turn(PHONES[0] if upright else Fixture.SIDEWAYS)
		await fx.open(board(20), DuelConfig.hotseat_default(), true)
		await wait_process_frames(2)
		for row in fx.screen._hand_rows:
			assert_false(row is FanHand, "%s: a private hotseat seat's hand is its window" % (
				"upright" if upright else "sideways"))
		await _close()

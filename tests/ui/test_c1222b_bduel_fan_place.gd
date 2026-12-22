extends GutTest
## A MOVED FAN STAYS WHERE ITS TABLE SHOWS IT (campaign 2026-12-22, bduel-2
## and bduel-4).
##
## Sideways each half of the board cuts off what lies outside it, and the
## fan was a row of your half: dragged above the middle of the table it was
## cut at the seam and then gone — no cards, no grip to drag it back or to
## double-click — and the place was remembered, so every later sideways duel
## opened with no hand. A moved fan is kept where its table shows it and its
## grip takes the mouse: sideways the board — your half at first, and since
## the owner's ruling of the same day (campaign 2026-12-22, ffloat: the fan
## stands on a floor over the board, `tests/ui/test_c1222c_ffloat_fan_
## anywhere.gd`) both halves, clear of the Situation Bar, which takes the
## mouse over whatever lies under it; upright the whole canvas, as it was. A
## place remembered outside it comes back into view. The tests below pinned
## "your half" until that ruling; they now pin the two guarantees over the
## whole board.
##
## And the grip's hold ends with the grip: held while your last card left
## your hand, the fan stayed "held" with no release to come, its place was
## never kept, and the pointer passing over the grip later dragged it along.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")
const Rows := preload("res://tests/ui/test_c1218h_hfan_sliding_row.gd")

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


func _canvas() -> Rect2:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)


## What the table draws of the fan: whatever above it cuts off its contents
## (nothing does), and sideways the board — both halves, never the sidebar or
## the Phase Bar beside it; upright the canvas.
func _shown(fan: FanHand) -> Rect2:
	var shown := _canvas()
	var node := fan.get_parent()
	while node != null:
		var c := node as Control
		if c != null and c.clip_contents:
			shown = shown.intersection(Fixture.drawn(c))
		node = node.get_parent()
	if not fan.upright:
		shown = shown.intersection(fx.screen._board_area())
	return shown


func _button(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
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


## Press the grip and drag it [param by]; let go unless [param keep_held].
func _drag_grip(fan: FanHand, by: Vector2, keep_held := false) -> void:
	var at := Fixture.drawn(fan.grip()).get_center()
	fx.point(at)
	await _button(at, true)
	for i in range(1, 7):
		await _motion(at + by * i / 6.0, true)
	if not keep_held:
		await _button(at + by, false)
	await wait_process_frames(3)


## The fan as a player finds it: drawn inside what the table shows, its
## grip and every card it shows under the mouse.
func _check_in_reach(fan: FanHand, label: String) -> void:
	var shown := _shown(fan)
	var box := fan.content_rect()
	assert_true(shown.grow(0.5).encloses(box), "%s: the fan %s inside what its table shows %s" % [label, box, shown])
	assert_true(fx.reachable(fan.grip()), label + ": the grip takes the mouse")
	var bar := Fixture.drawn(fx.screen._situation_bar)
	assert_false(not fan.upright and box.intersects(bar), "%s: the fan %s is not under the Situation Bar %s" % [label, box, bar])
	var cards := 0
	var reached := 0
	for c in fan.get_children():
		var card := c as Control
		if not card.visible:
			continue
		cards += 1
		# The strip of the card that shows: a little under its name, or —
		# a card of the row behind, which peeks out over the front row —
		# on its name.
		var behind := card.z_index < FanHand.FRONT_Z
		var at: Vector2 = card.get_global_transform() * (Vector2(40.0, 10.0) if behind else Vector2(26.0, 46.0))
		fx.point(at)
		var under := get_viewport().gui_get_hovered_control()
		if under == card or (under != null and card.is_ancestor_of(under)):
			reached += 1
	assert_gt(cards, 0, label + ": control: cards shown")
	assert_eq(reached, cards, label + ": every card shown takes the mouse")


# ------------------------------------------- sideways: the board (bduel-2) --

func test_sideways_a_fan_dragged_over_the_middle_of_the_table_stays_in_reach() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(7)
	assert_ne(_shown(fan), _canvas(), "control: sideways the board is not the whole canvas")
	await _check_in_reach(fan, "at home")
	var home := fan.content_rect()
	# Far up, over the opponent's half.
	await _drag_grip(fan, Vector2(0.0, -500.0))
	assert_true(fan.moved(), "moved")
	assert_lt(fan.content_rect().position.y, home.position.y - 100.0, "up, over the opponent's half")
	await _check_in_reach(fan, "dragged over the opponent's half")
	var kept: Variant = Settings.get_value(FanHand.POS_KEY, null)
	assert_true(kept is Vector2, "the place remembered")
	if kept is Vector2:
		assert_true(_shown(fan).grow(0.5).has_point(kept), "a place the table shows: %s" % [kept])
	# From there to the left, over the sidebar; and back to the right edge.
	await _drag_grip(fan, Vector2(-900.0, 0.0))
	await _check_in_reach(fan, "dragged over the sidebar")
	await _drag_grip(fan, Vector2(1500.0, 200.0))
	await _check_in_reach(fan, "dragged past the right edge")
	# A card of it still plays at a tap.
	var bolt := fan.get_child(0) as MiniCard
	assert_true(bolt.castable, "control: Lightning Bolt castable")
	await fx.click(Rows.on_strip(bolt))
	await wait_process_frames(2)
	assert_true(fx.screen.mode != DuelScreen.Mode.NORMAL or fx.screen._pending_card != null,
		"a tap on its first card plays it")


func test_sideways_a_place_remembered_anywhere_comes_back_into_view() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	# Where an earlier version let the fan be dropped: over the opponent's
	# lands (a place of the board now), over the sidebar, and where the
	# Situation Bar lies.
	for lost in [Vector2(520.0, 150.0), Vector2(20.0, 20.0), Vector2(400.0, 330.0)]:
		Settings.set_value(FanHand.POS_KEY, lost)
		var fan := await _open(7)
		assert_true(fan.moved(), "control: a moved fan")
		await _check_in_reach(fan, "remembered at %s" % lost)
		assert_eq(Settings.get_value(FanHand.POS_KEY, null), lost, "the place itself is kept as it was said")
		fx.screen.queue_free()
		fx.stage.queue_free()
		fx.screen = null
		fx.stage = null
		await wait_process_frames(2)


func test_sideways_two_rows_and_a_sliding_row_stay_in_reach_too() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	for n in [12, 20]:
		var fan := await _open(n)
		await _drag_grip(fan, Vector2(-100.0, -600.0))
		await _check_in_reach(fan, "%d cards dragged up" % n)
		if fan.sliding():
			for d in [-1, 1]:
				assert_true(_shown(fan).grow(0.5).encloses(Fixture.drawn(fan.tab(d))), "%d cards: tab %d shown" % [n, d])
		fx.screen.queue_free()
		fx.stage.queue_free()
		fx.screen = null
		fx.stage = null
		Settings.clear_value(FanHand.POS_KEY)
		await wait_process_frames(2)


func test_upright_the_fan_still_goes_anywhere_on_the_canvas() -> void:
	fx.switch(true)
	await fx.turn(Vector2i(720, 1280))
	var fan := await _open(7)
	assert_true(fan.upright, "control: upright")
	assert_eq(_shown(fan), _canvas(), "control: upright nothing cuts the fan off")
	var home := fan.content_rect()
	await _drag_grip(fan, Vector2(0.0, -600.0))
	assert_almost_eq(fan.content_rect().position.y, home.position.y - 600.0, 1.0, "the whole way up")
	await _check_in_reach(fan, "upright, over their territory")


# ------------------------------------------ the grip's hold (bduel-4) --

func test_the_hold_ends_when_the_grip_goes_with_the_last_card() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(2)
	await _drag_grip(fan, Vector2(-150.0, -120.0), true)   # still held
	assert_true(fan.moved(), "control: dragged")
	var dragged_to := fan.content_rect().position
	# The computer makes you discard your hand while you hold the grip.
	fx.screen.game.discard_cards(0, fx.screen.game.players[0].hand.duplicate())
	fx.screen._refresh()
	await wait_process_frames(3)
	assert_eq(fan.get_child_count(), 0, "control: no card left")
	assert_false(fan.grip().is_visible_in_tree(), "control: the grip went with it")
	assert_true(Settings.get_value(FanHand.POS_KEY, null) is Vector2, "the drag's place is kept, as a release keeps it")
	# A card comes back; the pointer passes over the grip, no button down.
	fx.screen.game.draw_cards(0, 1)
	fx.screen._refresh()
	await wait_process_frames(3)
	assert_true(fan.grip().is_visible_in_tree(), "control: the grip is back")
	var before := fan.content_rect().position
	assert_almost_eq(before.y, dragged_to.y, 1.0, "the fan where the drag left it")
	var at := Fixture.drawn(fan.grip()).get_center()
	for i in 6:
		await _motion(at + Vector2(30.0, 20.0) * i, false)
	await wait_process_frames(2)
	assert_eq(fan.content_rect().position, before, "the pointer passing over the grip drags nothing")


func test_a_hold_whose_release_went_elsewhere_ends_at_the_next_motion() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await _open(5)
	var at := Fixture.drawn(fan.grip()).get_center()
	fx.point(at)
	await _button(at, true)
	var before := fan.content_rect().position
	# No release reaches the grip; the pointer comes back with no button down.
	for i in range(1, 6):
		await _motion(at + Vector2(25.0, -15.0) * i, false)
	await wait_process_frames(2)
	assert_eq(fan.content_rect().position, before, "no button, no drag")
	assert_false(fan.moved(), "the fan stays home")
	# And the grip still drags when held.
	await _drag_grip(fan, Vector2(-80.0, -60.0))
	assert_true(fan.moved(), "a real drag still moves it")

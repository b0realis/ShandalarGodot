extends GutTest
## THE PAD WALKS THE FAN (campaign 2026-12-20, fpad; the owner on "The
## gamepad's D-pad doesn't step onto the fan's ‹ › tabs or its grip": "ok?
## Anything better to do?" — the lead: make the fan fully playable with a
## pad, in the pad scheme's own way).
##
## The D-pad hops the pad's pointer ([PadControls]); over the fan of cards
## ([FanHand]) the fan guides the hop:
##
##   - Left and Right walk the cards in the hand's order; with two rows they
##     read like lines of text, the back row (the older cards) first, and
##     Up and Down cross to the nearest card of the other row;
##   - past the last card in view comes the ‹ or › tab, a stop of its own
##     (A on it slides the row, as a click); one more press the same way
##     slides the row as the tab does and lands on the first card it
##     brought into view, so the focus carries the view and the tabs are
##     never needed;
##   - before the hand's first card comes the grip ([FanHand.FanGrip]);
##   - a hand that fits one row is walked as it always was (the plain hop).
##
## Sideways (1280x800, `Two rows`) and upright (720x1280), 5, 9 and 20
## cards. With no pad nothing of this runs.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")
const Sliding := preload("res://tests/ui/test_c1218h_hfan_sliding_row.gd")

const UPRIGHT := Vector2i(720, 1280)

var fx: Fixture
var layer: Node
var _saved_pad: Variant = null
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
	for key in [FanHand.POS_KEY, FanHand.POS_KEY_UPRIGHT]:
		Settings.clear_value(key)
	layer = get_tree().root.get_node_or_null("PadControls")
	_saved_pad = Settings.get_value(PadControls.KEY, null) if Settings.has_value(PadControls.KEY) else null
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()


func after_each() -> void:
	if _saved_pad == null:
		Settings.clear_value(PadControls.KEY)
	else:
		Settings.set_value(PadControls.KEY, _saved_pad)
	layer.apply_settings()
	layer.flush()
	if _kept_big_hand == null:
		Settings.clear_value(FanHand.BIG_HAND_KEY)
	else:
		Settings.set_value(FanHand.BIG_HAND_KEY, _kept_big_hand)
	for key in [FanHand.POS_KEY, FanHand.POS_KEY_UPRIGHT]:
		Settings.clear_value(key)
	get_viewport().gui_release_focus()
	await fx.restore()


# ------------------------------------------------------------- helpers --

## A pad button down or up, through the engine's own door, spent at once.
func pad(button: int, pressed: bool) -> void:
	var jb := InputEventJoypadButton.new()
	jb.device = 0
	jb.button_index = button
	jb.pressed = pressed
	Input.parse_input_event(jb)
	Input.flush_buffered_events()
	layer.flush()


## One D-pad press.
func hop(button: int) -> void:
	pad(button, true)
	pad(button, false)
	await wait_process_frames(1)


## The pad's pointer put on [param target], as a hop puts it there.
func point(target: Control) -> void:
	assert_true(layer.point_at(target), "control: the pointer can go to %s" % target)
	layer.flush()
	await wait_process_frames(1)


## A duel with a hand of [param n], the turn's land played; its fan.
func open(n: int, config: DuelConfig = null) -> FanHand:
	await fx.open(Sliding.board(n), config)
	fx.screen.game.players[0].lands_played_this_turn = 1
	fx.screen._refresh()
	await wait_process_frames(3)
	return fx.screen._hand_rows[1] as FanHand


func close() -> void:
	if fx.screen != null and is_instance_valid(fx.screen):
		fx.screen.queue_free()
	if fx.stage != null and is_instance_valid(fx.stage):
		fx.stage.queue_free()
	fx.screen = null
	fx.stage = null
	await wait_process_frames(2)


## What the pointer is on, as a word: `c<i>` a card (its place in the
## hand), `‹` / `›` a tab, `grip`, or `out` (anything off the fan).
static func stop_of(fan: FanHand, hovered: Control) -> String:
	if hovered == null:
		return "out"
	var cards := fan.get_children()
	var node: Node = hovered
	while node != null and node != fan:
		if node.get_parent() == fan and cards.has(node):
			return "c%d" % cards.find(node)
		node = node.get_parent()
	if fan.grip() != null and (hovered == fan.grip() or fan.grip().is_ancestor_of(hovered)):
		return "grip"
	for d in [-1, 1]:
		var t: Control = fan.tab(d)
		if t != null and (hovered == t or t.is_ancestor_of(hovered)):
			return "‹" if d < 0 else "›"
	return "out"


func where(fan: FanHand) -> String:
	return stop_of(fan, get_tree().root.gui_get_hovered_control())


## Whether [param card] stands whole between the tabs (or anywhere, while
## the row does not slide): the view has followed the focus.
static func whole(fan: FanHand, card: Control) -> bool:
	if not card.visible:
		return false
	if not fan.sliding():
		return true
	var x := (fan.get_global_transform() * card.position).x
	var left := Fixture.drawn(fan.tab(-1)).end.x
	var right := Fixture.drawn(fan.tab(1)).position.x
	return x >= left - 0.5 and x + FanHand.CARD_SIZE.x <= right + 0.5


## Walk from [param start] with [param button], one press a stop, and check
## each stop against [param want] (its first word is the start); every card
## stepped on must stand whole in view.
func walk(fan: FanHand, start: Control, button: int, want: PackedStringArray, label: String) -> void:
	await point(start)
	var got := PackedStringArray([where(fan)])
	var not_whole := PackedStringArray()
	for i in range(1, want.size()):
		await hop(button)
		var at := where(fan)
		got.append(at)
		if at.begins_with("c") and not whole(fan, fan.get_children()[int(at.substr(1))]):
			not_whole.append(at)
	assert_eq(" ".join(got), " ".join(want), label)
	assert_eq(not_whole.size(), 0, "%s: every card stepped on stands whole in view (not: %s)" % [
		label, " ".join(not_whole)])


static func words(text: String) -> PackedStringArray:
	return text.split(" ", false)


## The cards that stand whole in view now.
static func in_view(fan: FanHand) -> int:
	var count := 0
	for c in fan.get_children():
		if whole(fan, c):
			count += 1
	return count


## What falls through every layer: the duel's own buttons arrive here.
class Catcher extends Node:
	var caught: Array[int] = []

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventJoypadButton and event.pressed:
			caught.append(event.button_index)


# --------------------------------------------------------- the pad's word --

func test_the_fan_speaks_the_pad_layers_words() -> void:
	assert_eq(FanHand.PAD_TARGET, PadControls.TARGET_META, "the grip is a hop target by the pad layer's own word")
	assert_eq(FanHand.PAD_GUIDE_GROUP, PadControls.GUIDE_GROUP, "the fan stands in the pad layer's group")
	assert_eq(FanHand.PAD_GUIDE_METHOD, PadControls.GUIDE_METHOD)
	assert_eq(FanHand.PAD_STOPS_METHOD, PadControls.STOPS_METHOD)
	assert_eq(FanHand.PAD_DEVICE, PadControls.SYNTH_DEVICE, "a press of the pad's own")
	assert_eq(FanHand.PAD_CLICK, PadControls.CLICK_BUTTON, "the pad's A")
	var fan := FanHand.new()
	add_child_autofree(fan)
	assert_true(fan.is_in_group(PadControls.GUIDE_GROUP), "every fan guides the pad's hop")


# ------------------------------------------------------ sideways, two rows --

func test_sideways_a_hand_of_five_is_walked_as_it_always_was_and_ends_on_the_grip() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(5)
	assert_eq(fan.rows(), 1, "control: one row")
	assert_false(fan.sliding(), "control: not sliding")
	var cards := fan.get_children()
	await walk(fan, cards[4], JOY_BUTTON_DPAD_LEFT, words("c4 c3 c2 c1 c0 grip"),
		"left: the cards as today, then the grip")
	await walk(fan, cards[0], JOY_BUTTON_DPAD_RIGHT, words("c0 c1 c2 c3 c4 out"),
		"right: the cards as today, then off the fan")
	# The plain hop still decides Up over one row (today it climbs the arc).
	await walk(fan, cards[4], JOY_BUTTON_DPAD_UP, words("c4 c3 c2"), "up: today's hop along the arc")


func test_sideways_nine_cards_in_two_rows_read_like_lines() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(9)
	assert_eq(fan.rows(), 2, "control: two rows")
	assert_false(fan.sliding(), "control: not sliding")
	var cards := fan.get_children()
	await walk(fan, cards[0], JOY_BUTTON_DPAD_RIGHT, words("c0 c1 c2 c3 c4 c5 c6 c7 c8 out"),
		"right: the back row, then on to the front row")
	await walk(fan, cards[8], JOY_BUTTON_DPAD_LEFT, words("c8 c7 c6 c5 c4 c3 c2 c1 c0 grip"),
		"left: the front row, back to the back row, then the grip")
	# Up and Down cross to the nearest card of the other row, and come back.
	for pair in [["c8", "c4"], ["c6", "c2"], ["c5", "c1"], ["c7", "c3"]]:
		await point(cards[int(String(pair[0]).substr(1))])
		await hop(JOY_BUTTON_DPAD_UP)
		assert_eq(where(fan), String(pair[1]), "up from %s: the back row's card above" % pair[0])
		await hop(JOY_BUTTON_DPAD_DOWN)
		assert_eq(where(fan), String(pair[0]), "down again: back to %s" % pair[0])


func test_sideways_twenty_cards_slide_under_the_walk() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	var fan := await open(20)
	assert_eq(fan.rows(), 2, "control: two rows")
	assert_true(fan.sliding(), "control: sliding past fourteen")
	assert_eq(in_view(fan), 14, "control: seven of each row in view")
	var cards := fan.get_children()
	await walk(fan, cards[19], JOY_BUTTON_DPAD_LEFT,
		words("c19 c18 c17 c16 c15 c14 c13 ‹ c12 c11 c10 c9 c8 c7 c6 c5 c4 c3 ‹ c2 c1 c0 grip"),
		"left from the newest: the tab at the view's edge, then the view slides with the walk")
	assert_almost_eq(fan.slide_back(), fan.slide_room(), 0.5, "the walk took the view to the first card")
	await walk(fan, cards[0], JOY_BUTTON_DPAD_RIGHT,
		words("c0 c1 c2 c3 c4 c5 c6 › c7 c8 c9 c10 c11 c12 c13 c14 c15 c16 › c17 c18 c19 out"),
		"right from the oldest, the same way back")
	assert_eq(fan.slide_back(), 0.0, "the walk took the view back to rest")
	# Up and Down cross the rows in view.
	await point(cards[16])
	await hop(JOY_BUTTON_DPAD_UP)
	assert_eq(where(fan), "c6", "up from c16: the back row's card above it")
	await hop(JOY_BUTTON_DPAD_DOWN)
	assert_eq(where(fan), "c16", "down again")


# ---------------------------------------------------------- upright, one row --

func test_upright_five_nine_and_twenty_cards() -> void:
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var walks := {
		5: [words("c4 c3 c2 c1 c0 grip"), words("c0 c1 c2 c3 c4 out")],
		9: [words("c8 c7 c6 c5 c4 c3 c2 ‹ c1 c0 grip"), words("c0 c1 c2 c3 c4 c5 c6 › c7 c8 out")],
		20: [words("c19 c18 c17 c16 c15 c14 c13 ‹ c12 c11 c10 c9 c8 c7 ‹ c6 c5 c4 c3 c2 c1 ‹ c0 grip"),
			words("c0 c1 c2 c3 c4 c5 c6 › c7 c8 c9 c10 c11 c12 › c13 c14 c15 c16 c17 c18 › c19 out")],
	}
	for n in walks:
		var fan := await open(n)
		var label := "upright, %d cards" % n
		assert_true(fx.screen.upright_on(), label + ": control: upright")
		assert_eq(fan.rows(), 1, label + ": control: one row")
		assert_eq(fan.sliding(), n > 7, label + ": control: slides past seven")
		if fan.sliding():
			assert_eq(in_view(fan), 7, label + ": control: seven in view")
		var cards := fan.get_children()
		await walk(fan, cards[n - 1], JOY_BUTTON_DPAD_LEFT, walks[n][0], label + ", left")
		await walk(fan, cards[0], JOY_BUTTON_DPAD_RIGHT, walks[n][1], label + ", right")
		await close()


# -------------------------------------------------------------- the tabs --

func test_a_on_a_tab_slides_the_row_as_a_click_and_the_pointer_stays() -> void:
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var fan := await open(20)
	var cards := fan.get_children()
	await walk(fan, cards[19], JOY_BUTTON_DPAD_LEFT, words("c19 c18 c17 c16 c15 c14 c13 ‹"), "to the left tab")
	for pressed in [true, false]:
		pad(PadControls.CLICK_BUTTON, pressed)
	await get_tree().create_timer(FanHand.GLIDE_SECONDS + 0.2).timeout
	await wait_process_frames(2)
	assert_almost_eq(fan.slide_back(), fan.slide_step(), 0.5, "A on the tab: a tab's step back")
	assert_true(layer.is_on(fan.tab(-1)), "the pointer stays on the tab")
	# Inward from a tab: the card in view nearest it.
	await hop(JOY_BUTTON_DPAD_RIGHT)
	assert_true(where(fan).begins_with("c"), "right from the left tab: a card")
	var first := where(fan)
	assert_true(whole(fan, cards[int(first.substr(1))]), "a card in view")
	await hop(JOY_BUTTON_DPAD_LEFT)
	assert_eq(where(fan), "‹", "and back to the tab")
	# The right tab, live now, from the right end of the view; left of it the
	# card in view nearest it.
	var right_end := ""
	for i in range(19, -1, -1):
		if whole(fan, cards[i]):
			right_end = "c%d" % i
			break
	await point(cards[int(right_end.substr(1))])
	await hop(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(where(fan), "›", "right from the view's last card: the right tab")
	await hop(JOY_BUTTON_DPAD_LEFT)
	assert_eq(where(fan), right_end, "left from the right tab: the view's last card")


func test_the_grip_leads_to_the_left_tab_or_the_first_card() -> void:
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var fan := await open(20)
	await point(fan.grip())
	assert_true(layer.is_on(fan.grip()), "control: the pointer can stand on the grip")
	await hop(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(where(fan), "‹", "right from the grip: the live left tab")
	await hop(JOY_BUTTON_DPAD_UP)
	assert_eq(where(fan), "grip", "up from the left tab: the grip on its head")
	await hop(JOY_BUTTON_DPAD_DOWN)
	assert_eq(where(fan), "‹", "down from the grip: the left tab")
	fan.slide_by(100000.0)
	await wait_process_frames(2)
	await point(fan.grip())
	await hop(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(where(fan), "c0", "the left tab dim at its end: right from the grip is the first card")


func test_a_tab_or_the_grip_reached_from_the_table() -> void:
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var fan := await open(20)
	# The pad layer finds them as it finds a button: a hop's targets.
	var targets: Array = layer._targets(get_tree().root, get_viewport().get_visible_rect())
	assert_true(targets.has(fan.grip()), "the grip is a hop target")
	assert_true(targets.has(fan.tab(-1)), "the live tab is a hop target")
	assert_false(targets.has(fan.tab(1)), "a dim tab is not")
	assert_true(fan.grip().has_meta(PadControls.TARGET_META), "the grip marked for the D-pad")


# ------------------------------------------------- a hotseat, and no pad --

func test_an_open_hotseat_seat_walks_the_same() -> void:
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var fan := await open(9, DuelConfig.hotseat_default())
	assert_not_null(fan, "control: an open hotseat's bottom hand is the fan")
	if fan == null:
		return
	var cards := fan.get_children()
	await walk(fan, cards[8], JOY_BUTTON_DPAD_LEFT, words("c8 c7 c6 c5 c4 c3 c2 ‹ c1 c0 grip"),
		"the hotseat seat's fan, as at a duel against the computer")


func test_with_no_pad_the_fan_offers_nothing_and_slides_nothing() -> void:
	Settings.set_value(PadControls.KEY, PadControls.OFF)
	layer.apply_settings()
	fx.switch(true)
	await fx.turn(UPRIGHT)
	var fan := await open(20)
	assert_false(layer.is_active(), "control: the pad layer is off")
	assert_false(layer.point_at(fan.grip()), "the layer off points at nothing")
	for b in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		await hop(b)
	assert_eq(fan.slide_back(), 0.0, "the D-pad slides nothing without the pad layer")
	assert_false(fan.pad_carrying(), "nothing picked up")
	# The fan answers the guide only for its own pieces.
	var other := Button.new()
	add_child_autofree(other)
	assert_null(fan.pad_guide(other, Vector2.LEFT), "a control off the fan is not the fan's")

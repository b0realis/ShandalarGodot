extends GutTest
## THE SITUATION BAR UNDER A CENTRE WINDOW, THE HAND WINDOW'S REVOLVING
## SCROLL, AND THE TWO NEW ROWS OF THE DUEL SCREEN OPTIONS (the duel-screen
## campaign of 2026-12-15).
##
## The bar: while the X window or a "You select" window stands on its
## seat the bar is put away — nothing of it sticks out beside the window —
## and it is back when the window goes; an open pile keeps issue #20's
## rule.
##
## The hand: a window that holds more cards than fit between its title bar
## and the foot of the screen lists as many as fit, ending at the hand's
## last card, and its two arrows — 1997's scroll arrows — turn the list
## round the hand; the wheel does too, and the arrows are a pad's hop
## targets. At 15 cards on 800 rows the whole hand fits; at 16 it scrolls.
## A hand that fits keeps the fold.

var screen: DuelScreen
var g: MtgGame
var layer: Node
var _saved := {}
var _saved_pad: Variant = null
const KEYS := [ManaBurnWindow.STYLE_KEY, CoinFlipShow.STYLE_KEY, DuelScreenOptions.UI_SCALE_KEY,
	"hand_stack_pos"]
const NAMES := ["Lightning Bolt", "Giant Growth", "Raise Dead", "Dark Ritual", "Shatter",
	"Stream of Life", "Terror", "Counterspell", "Unsummon", "Healing Salve"]


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	for key in KEYS:
		_saved[key] = Settings.get_value(key, null)
		Settings.clear_value(key)
	layer = get_tree().root.get_node_or_null("PadControls")
	_saved_pad = Settings.get_value(PadControls.KEY, null) if Settings.has_value(PadControls.KEY) else null


func after_each() -> void:
	for key in KEYS:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	if _saved_pad == null:
		Settings.clear_value(PadControls.KEY)
	else:
		Settings.set_value(PadControls.KEY, _saved_pad)
	layer.apply_settings()
	layer.flush()
	get_viewport().gui_release_focus()
	await wait_process_frames(2)


# ---------------------------------------------------------------- fixture --

## A duel on 1280 x 800 with [param hand] in the hand of the seat below.
func _open(hand: Array) -> void:
	var position := DuelPosition.new()
	for n in ["Mountain", "Mountain", "Mountain", "Plains", "Plains", "Grizzly Bears"]:
		position.add(0, DuelPosition.TABLE, n)
	for n in hand:
		position.add(0, DuelPosition.HAND, n)
	position.add(1, DuelPosition.TABLE, "Scathe Zombies")
	for n in ["Grizzly Bears", "Craw Wurm"]:
		position.add(0, DuelPosition.GRAVEYARD, n)
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.vs_ai_default(AiProfile.wizard()).for_test(position, 6060)
	screen.config.pace = 1000.0
	# Over the test runner's own panel, so a click here is the screen's.
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	var table := Control.new()
	table.size = Vector2(1280, 800)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(table)
	table.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(2)
	g = screen.game
	screen._refresh()
	await get_tree().process_frame


func _hand_of(count: int) -> Array:
	var out: Array = []
	for i in count:
		out.append(NAMES[i % NAMES.size()])
	return out


func _in_hand(card_name: String) -> CardInstance:
	for card in g.players[0].hand:
		if card.data.card_name == card_name:
			return card
	return null


## A typed list as a plain one, to compare with what the window lists.
func _plain(cards: Array) -> Array:
	var out: Array = []
	out.append_array(cards)
	return out


func _window() -> StackHand:
	return screen._hand_rows[1] as StackHand


## The cards the window lists, top to bottom.
func _listed(hand: StackHand) -> Array:
	var out: Array = []
	for card in _minis(hand._pile):
		out.append(card.instance)
	return out


func _minis(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is MiniCard and (child as MiniCard).is_visible_in_tree() \
				and not child.is_queued_for_deletion():
			out.append(child)
		out.append_array(_minis(child))
	out.sort_custom(func(a: MiniCard, b: MiniCard) -> bool:
		return a.get_global_rect().position.y < b.get_global_rect().position.y)
	return out


## The pointer comes to rest at [param at], as a mouse's does before it
## clicks or turns its wheel. In the screen's own coordinates (`true`): the
## test runner's window is not the game's 1280 x 800.
func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)


func _click(at: Vector2) -> void:
	_point(at)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		click.global_position = at
		get_viewport().push_input(click, true)
	await get_tree().process_frame


func _wheel(at: Vector2, down: bool) -> void:
	_point(at)
	var notch := InputEventMouseButton.new()
	notch.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	notch.pressed = true
	notch.position = at
	notch.global_position = at
	get_viewport().push_input(notch, true)
	await get_tree().process_frame


# ======================================================= the bar put away --

func test_the_bar_is_put_away_under_the_x_window_and_comes_back() -> void:
	await _open(["Fireball", "Healing Salve"])
	var bar: Control = screen._situation_bar
	assert_true(bar.visible, "control: the bar on its seat")
	var seat := bar.get_global_rect()
	screen._start_cast(_in_hand("Fireball"))
	await wait_process_frames(2)
	assert_not_null(screen._x_dialog, "control: the X window is up")
	assert_true(screen._x_dialog.get_global_rect().intersects(seat), "control: it stands on the bar's seat")
	assert_false(bar.visible, "the bar is put away")
	assert_false(screen._pass_button.is_visible_in_tree(), "nothing of it sticks out beside the window")
	assert_true(screen._table_notices.bar_is_away())
	screen._on_escape()
	await wait_process_frames(2)
	screen._on_escape()
	await wait_process_frames(2)
	assert_null(screen._x_dialog, "control: the window is gone")
	assert_true(bar.visible, "and the bar is back")
	assert_eq(bar.get_global_rect().position, seat.position, "on its seat")


func test_the_bar_is_put_away_under_the_mode_window_and_comes_back() -> void:
	await _open(["Fireball", "Healing Salve"])
	var bar: Control = screen._situation_bar
	screen._start_cast(_in_hand("Healing Salve"))
	await wait_process_frames(2)
	assert_not_null(screen._mode_overlay, "control: the \"You select\" window is up")
	assert_false(bar.visible, "the bar is put away")
	screen._on_escape()
	await wait_process_frames(2)
	screen._on_escape()
	await wait_process_frames(2)
	assert_null(screen._mode_overlay)
	assert_true(bar.visible, "and back")


func test_the_bar_stays_while_no_window_stands_on_it() -> void:
	await _open(["Fireball", "Lightning Bolt"])
	var bar: Control = screen._situation_bar
	screen._start_cast(_in_hand("Lightning Bolt"))   # an aim on the table: no window
	await wait_process_frames(2)
	assert_eq(screen.mode, DuelScreen.Mode.TARGETING, "control: aiming")
	assert_true(bar.visible, "the bar says what to aim at")
	screen._on_escape()
	await wait_process_frames(2)
	screen._open_duel_log()
	await wait_process_frames(2)
	assert_true(bar.visible, "the log ends above the bar")
	screen._close_duel_log()
	screen._open_screen_options()
	await wait_process_frames(2)
	assert_true(bar.visible, "the options window is no question of a cast: the bar is left alone")


func test_an_open_pile_keeps_its_own_rule() -> void:
	await _open(["Raise Dead"])
	var bar: Control = screen._situation_bar
	screen._open_graveyard(0)
	await wait_process_frames(2)
	assert_true(bar.visible, "issue #20: the pile lies over the bar, the bar is not put away")
	assert_lt(bar.z_index, GraveyardView.Z, "under the pile while it is looked at")
	screen._close_graveyard()
	await wait_process_frames(2)
	assert_true(bar.visible)
	assert_eq(bar.z_index, DuelScreen.BAR_Z)


func test_the_bar_is_put_away_at_a_larger_ui_scale_too() -> void:
	Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, 1.5)
	await _open(["Fireball"])
	var bar: Control = screen._situation_bar
	screen._start_cast(_in_hand("Fireball"))
	await wait_process_frames(2)
	assert_not_null(screen._x_dialog)
	assert_false(bar.visible)
	screen._on_escape()
	await wait_process_frames(2)
	screen._on_escape()
	await wait_process_frames(2)
	assert_true(bar.visible)


# ===================================================== the hand's scroll --

func test_fifteen_cards_fit_and_nothing_scrolls() -> void:
	await _open(_hand_of(15))
	var hand := _window()
	assert_false(hand.is_scrolling(), "15 cards fit above the foot of an 800-row screen")
	assert_eq(_listed(hand).size(), 15)
	assert_lte(hand.get_global_rect().end.y, 800.0)
	assert_eq(hand._title.text, "Your hand (15)")
	assert_null(hand.find_child("ScrollDown", true, false), "no scroll arrows for a pad to hop to")


func test_sixteen_cards_scroll() -> void:
	await _open(_hand_of(16))
	var hand := _window()
	assert_true(hand.is_scrolling(), "16 do not fit")
	var listed := _listed(hand)
	assert_eq(listed.size(), 15, "it lists what fits")
	assert_lte(hand.get_global_rect().end.y, 800.0, "and ends at the foot of the screen")
	assert_eq(hand._title.text, "Your hand (16)", "the title keeps the whole count")
	assert_eq(listed.back(), g.players[0].hand.back(), "at rest the last card of the hand is the one drawn whole")
	assert_eq(listed.front(), g.players[0].hand[1], "and the first card is the one left out")


func test_thirty_cards_scroll_and_every_card_can_be_reached() -> void:
	await _open(_hand_of(30))
	var hand := _window()
	assert_true(hand.is_scrolling())
	assert_eq(_listed(hand).size(), 15)
	assert_lte(hand.get_global_rect().end.y, 800.0)
	var seen := {}
	for turn in 30:
		var listed := _listed(hand)
		assert_eq(listed.size(), 15)
		seen[listed.back()] = true
		hand.turn(1)
		await get_tree().process_frame
	assert_eq(seen.size(), 30, "thirty turns bring every card to the last, whole place")
	assert_eq(_listed(hand).back(), g.players[0].hand.back(), "and the list is where it began")


func test_the_arrows_turn_the_list_round_the_hand() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	var cards: Array = g.players[0].hand
	var bar := hand._title_bg.get_global_rect()
	var down := Vector2(bar.end.x - 8.0, bar.get_center().y)
	var up := Vector2(bar.position.x + 8.0, bar.get_center().y)
	assert_eq(_listed(hand), _plain(cards.slice(3)), "at rest: the last fifteen")
	await _click(down)
	assert_eq(hand.turned(), 1, "the right arrow is a turn")
	assert_eq(_listed(hand), _plain(cards.slice(4)) + _plain(cards.slice(0, 1)), "the top card went to the bottom")
	await _click(down)
	await _click(down)
	assert_eq(_listed(hand).back(), cards[2])
	await _click(up)
	assert_eq(_listed(hand), _plain(cards.slice(5)) + _plain(cards.slice(0, 2)), "the left arrow brings the bottom card back")
	assert_false(hand.is_collapsed(), "the arrows of a full window do not fold it")
	assert_eq(hand.get_global_rect().position, Vector2(Settings.hand_stack_pos()), "nor move it")


func test_the_list_is_a_pure_turn_of_the_hand() -> void:
	var hand := [0, 1, 2, 3, 4, 5, 6]
	assert_eq(StackHand.listed_from(hand, 4, 0), [3, 4, 5, 6], "at rest it ends on the last card")
	assert_eq(StackHand.listed_from(hand, 4, 1), [4, 5, 6, 0], "a turn: the top card goes to the bottom")
	assert_eq(StackHand.listed_from(hand, 4, -1), [2, 3, 4, 5])
	assert_eq(StackHand.listed_from(hand, 4, 7), [3, 4, 5, 6], "all the way round")
	assert_eq(StackHand.listed_from(hand, 9, 2), hand, "never more than the hand")
	assert_eq(StackHand.listed_from([], 4, 1), [])


func test_the_wheel_over_the_window_turns_it() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	var middle := hand.get_global_rect().get_center()
	await _wheel(middle, true)
	assert_eq(hand.turned(), 1, "a notch down is the right arrow")
	await _wheel(middle, false)
	await _wheel(middle, false)
	assert_eq(hand.turned(), 17, "a notch up the left: one before the rest, going round")
	await _wheel(Vector2(600, 600), true)
	assert_eq(hand.turned(), 17, "the wheel elsewhere is not the hand's")


func test_the_wheel_is_left_alone_over_a_hand_that_fits() -> void:
	await _open(_hand_of(6))
	var hand := _window()
	await _wheel(hand.get_global_rect().get_center(), true)
	assert_eq(hand.turned(), 0)
	assert_false(hand.is_scrolling())


func test_a_card_drawn_brings_the_list_back_to_its_rest() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	hand.turn(5)
	await get_tree().process_frame
	assert_eq(hand.turned(), 5)
	g.draw_cards(0, 1)
	screen._refresh()
	await get_tree().process_frame
	assert_eq(hand.turned(), 0, "a card more: the list goes back to its rest")
	assert_eq(_listed(hand).back(), g.players[0].hand.back(), "so the card just drawn is the one drawn whole")
	hand.turn(2)
	await get_tree().process_frame
	# A card played leaves the turn where it was.
	g.players[0].hand.remove_at(0)
	screen._refresh()
	await get_tree().process_frame
	assert_eq(hand.turned(), 2)


func test_a_hand_that_shrinks_to_fit_stops_scrolling() -> void:
	await _open(_hand_of(16))
	var hand := _window()
	hand.turn(3)
	await get_tree().process_frame
	g.players[0].hand.remove_at(0)
	screen._refresh()
	await get_tree().process_frame
	assert_false(hand.is_scrolling(), "15 fit")
	assert_eq(_listed(hand), _plain(g.players[0].hand), "the whole hand, in its order")
	assert_eq(hand.turned(), 0)


func test_a_hand_that_fits_keeps_the_fold() -> void:
	await _open(_hand_of(6))
	var hand := _window()
	var bar := hand._title_bg.get_global_rect()
	await _click(Vector2(bar.position.x + 8.0, bar.get_center().y))
	assert_true(hand.is_collapsed(), "the left arrow folds a hand that fits, as before")
	await _click(Vector2(bar.end.x - 8.0, bar.get_center().y))
	assert_false(hand.is_collapsed(), "the right arrow unfolds it")
	assert_eq(hand.turned(), 0)


func test_a_full_window_still_folds_from_its_title() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	hand.toggle_collapsed()
	await get_tree().process_frame
	assert_true(hand.is_collapsed())
	assert_false(hand.is_scrolling(), "eighteen name bands fit")
	assert_lte(hand.get_global_rect().end.y, 800.0)
	hand.toggle_collapsed()
	await get_tree().process_frame
	assert_true(hand.is_scrolling())


func test_a_window_moved_up_lists_more() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	assert_eq(_listed(hand).size(), 15)
	hand.position.y -= 51.0
	hand._refit()
	await get_tree().process_frame
	assert_eq(_listed(hand).size(), 18, "three rows more room: the whole hand")
	assert_false(hand.is_scrolling())
	hand.position.y += 300.0
	hand._refit()
	await get_tree().process_frame
	assert_true(hand.is_scrolling())
	assert_gte(_listed(hand).size(), StackHand.LEAST_LISTED, "never fewer than three")


func test_the_arrows_are_the_pads_hop_targets() -> void:
	Settings.set_value(PadControls.KEY, PadControls.ON)
	layer.apply_settings()
	await _open(_hand_of(18))
	var hand := _window()
	var down := hand.find_child("ScrollDown", true, false) as Control
	var up := hand.find_child("ScrollUp", true, false) as Control
	assert_not_null(down, "a full window has its two arrows")
	assert_not_null(up)
	if down == null or up == null:
		return
	assert_true(down.has_meta(PadControls.TARGET_META), "marked for the pad's D-pad")
	assert_eq(StackHand.PAD_TARGET, PadControls.TARGET_META, "by the pad layer's own word")
	assert_true(layer.point_at(down), "the pointer goes to the arrow")
	layer.flush()
	assert_true(layer.is_on(down))
	for pressed in [true, false]:
		var a := InputEventJoypadButton.new()
		a.device = 0
		a.button_index = JOY_BUTTON_A
		a.pressed = pressed
		Input.parse_input_event(a)
		Input.flush_buffered_events()
		layer.flush()
	await get_tree().process_frame
	assert_eq(hand.turned(), 1, "A on the arrow turns the list")
	# The right stick is the wheel, at the pointer.
	assert_true(layer.point_at(hand._title_bg))
	layer.flush()
	var tilt := InputEventJoypadMotion.new()
	tilt.device = 0
	tilt.axis = JOY_AXIS_RIGHT_Y
	tilt.axis_value = 1.0
	Input.parse_input_event(tilt)
	Input.flush_buffered_events()
	layer.flush(0.1)
	tilt = InputEventJoypadMotion.new()
	tilt.device = 0
	tilt.axis = JOY_AXIS_RIGHT_Y
	tilt.axis_value = 0.0
	Input.parse_input_event(tilt)
	Input.flush_buffered_events()
	layer.flush()
	await get_tree().process_frame
	assert_gt(hand.turned(), 1, "the right stick down turns it on")
	# A hand that fits again has no targets to hop to.
	while g.players[0].hand.size() > 6:
		g.players[0].hand.remove_at(0)
	screen._refresh()
	await get_tree().process_frame
	assert_false(down.is_visible_in_tree())
	assert_false(down.has_meta(PadControls.TARGET_META))


# ===================================================== the options rows --

func test_the_options_window_has_the_two_rows_and_they_write_their_keys() -> void:
	await _open(_hand_of(3))
	screen._open_screen_options()
	await wait_process_frames(2)
	var dialog: OriginalDialog = screen._screen_options_dialog
	var burn := dialog.find_child("ManaBurnWindow", true, false) as OptionButton
	var coin := dialog.find_child("CardCoinFlips", true, false) as OptionButton
	assert_not_null(burn, "the Mana Burn! window's row")
	assert_not_null(coin, "the coin flips' row")
	if burn == null or coin == null:
		return
	var words := func(list: OptionButton) -> Array:
		var out: Array = []
		for i in list.item_count:
			out.append(list.get_item_text(i))
		return out
	assert_eq(words.call(burn), ["Off", "Window (1997)", "Short notice"])
	assert_eq(words.call(coin), ["Log only", "Window (1997)", "Short notice"])
	assert_eq(burn.selected, 0, "off unless chosen")
	assert_eq(coin.selected, 0, "log only unless chosen")
	var labels: Array = dialog.find_children("*", "Label", true, false).map(
		func(lab: Label) -> String: return lab.text)
	assert_true(labels.has("Mana Burn! window:"), str(labels))
	assert_true(labels.has("Coin flips from cards:"))
	assert_true(labels.has("Shown on the table:"))
	burn.select(1)
	burn.item_selected.emit(1)
	coin.select(2)
	coin.item_selected.emit(2)
	assert_eq(ManaBurnWindow.style(), ManaBurnWindow.STYLE_WINDOW)
	assert_eq(CoinFlipShow.stored_style(), CoinFlipShow.STYLE_NOTICE)
	assert_eq(Settings.get_value(ManaBurnWindow.STYLE_KEY, ""), "window")
	assert_eq(Settings.get_value(CoinFlipShow.STYLE_KEY, ""), "notice")
	# The window holds its rows and stands on the screen.
	var box := dialog.get_global_rect()
	assert_true(Rect2(Vector2.ZERO, Vector2(1280, 800)).encloses(box), "on the screen: %s" % str(box))
	for list: OptionButton in [burn, coin]:
		assert_true(box.grow(1.0).encloses(list.get_global_rect()), "%s inside the window" % list.name)
	var ok: Button = null
	for button in dialog.find_children("*", "Button", true, false):
		if (button as Button).text == "OK":
			ok = button
	assert_not_null(ok)
	assert_true(box.encloses(ok.get_global_rect()), "and OK under them, inside it")
	assert_lt(coin.get_global_rect().end.y, ok.get_global_rect().position.y, "the rows end above the buttons")
	dialog.dismiss()
	await wait_process_frames(2)
	# Reopened, it shows what was chosen.
	screen._open_screen_options()
	await wait_process_frames(2)
	dialog = screen._screen_options_dialog
	assert_eq((dialog.find_child("ManaBurnWindow", true, false) as OptionButton).selected, 1)
	assert_eq((dialog.find_child("CardCoinFlips", true, false) as OptionButton).selected, 2)


func test_the_options_window_fits_at_the_largest_ui_scale() -> void:
	Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, 1.5)
	await _open(_hand_of(3))
	screen._open_screen_options()
	await wait_process_frames(3)
	var dialog: OriginalDialog = screen._screen_options_dialog
	var across := dialog.get_global_transform()
	var box := Rect2(across.origin, dialog.size * across.get_scale())
	assert_true(Rect2(Vector2.ZERO, Vector2(1280, 800)).grow(0.5).encloses(box),
		"150%%: still on an 800-row screen (%s)" % str(box))

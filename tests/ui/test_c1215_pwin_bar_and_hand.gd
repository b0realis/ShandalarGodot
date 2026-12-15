extends GutTest
## THE SITUATION BAR UNDER A CENTRE WINDOW, THE HAND WINDOW'S SCROLL, AND
## THE TWO NEW ROWS OF THE DUEL SCREEN OPTIONS (the duel-screen campaign of
## 2026-12-15, and its follow-up round for the hand).
##
## The bar: while the X window or a "You select" window stands on its
## seat the bar is put away — nothing of it sticks out beside the window —
## and it is back when the window goes; an open pile keeps issue #20's
## rule.
##
## The hand: a window that holds more cards than fit between its title bar
## and the foot of the screen lists as many as fit, ending at the hand's
## last card. The list stops at its two ends (the owner's pick of
## 2026-12-15, "slim scrollbar, always"; 1997's went round): a slim
## scrollbar stands on the window's right border, its thumb the listed run
## of the hand; the two arrows, the mouse wheel, the thumb and a click on
## the track move the list; an arrow is lit only while cards lie off the
## list that way; and the arrows are a pad's hop targets. At 15 cards on
## 800 rows the whole hand fits; at 16 it scrolls. A hand that fits keeps
## the fold, has no bar and no lit arrow. The opponent's revealed hand and
## a hotseat seat's window are the same window. A folded window's title
## keeps clear of the down arrow.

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

## How many cards lie off the list above / below it (-1: the window cannot say).
func _above(hand: StackHand) -> int:
	return int(hand.call("hidden_above")) if hand.has_method("hidden_above") else -1


func _below(hand: StackHand) -> int:
	return int(hand.call("hidden_below")) if hand.has_method("hidden_below") else -1


## Which arrows are lit: x the up arrow, y the down arrow.
func _lit(hand: StackHand) -> Vector2i:
	return hand.call("lit_arrows") if hand.has_method("lit_arrows") else Vector2i(-1, -1)


func _bar(hand: StackHand) -> VScrollBar:
	return hand.find_child("ScrollBar", true, false) as VScrollBar


func _bar_shows(hand: StackHand) -> bool:
	var bar := _bar(hand)
	return bar != null and bar.is_visible_in_tree()


func _arrow_up(hand: StackHand) -> Vector2:
	var bar := hand._title_bg.get_global_rect()
	return Vector2(bar.position.x + 8.0, bar.get_center().y)


func _arrow_down(hand: StackHand) -> Vector2:
	var bar := hand._title_bg.get_global_rect()
	return Vector2(bar.end.x - 8.0, bar.get_center().y)


func test_fifteen_cards_fit_and_nothing_scrolls() -> void:
	await _open(_hand_of(15))
	var hand := _window()
	assert_false(hand.is_scrolling(), "15 cards fit above the foot of an 800-row screen")
	assert_eq(_listed(hand).size(), 15)
	assert_lte(hand.get_global_rect().end.y, 800.0)
	assert_eq(hand._title.text, "Your hand (15)")
	assert_null(hand.find_child("ScrollDown", true, false), "no scroll arrows for a pad to hop to")
	assert_false(_bar_shows(hand), "no scrollbar")
	assert_eq(_lit(hand), Vector2i.ZERO, "no lit arrow")


func test_sixteen_cards_scroll_under_a_slim_bar() -> void:
	await _open(_hand_of(16))
	var hand := _window()
	assert_true(hand.is_scrolling(), "16 do not fit")
	var listed := _listed(hand)
	assert_eq(listed.size(), 15, "it lists what fits")
	assert_lte(hand.get_global_rect().end.y, 800.0, "and ends at the foot of the screen")
	assert_eq(hand._title.text, "Your hand (16)", "the title keeps the whole count")
	assert_eq(listed.back(), g.players[0].hand.back(), "at rest the last card of the hand is the one drawn whole")
	assert_eq(listed.front(), g.players[0].hand[1], "and the first card is the one left out")
	var bar := _bar(hand)
	assert_not_null(bar, "a hand that does not fit has its scrollbar")
	if bar == null:
		return
	assert_true(bar.is_visible_in_tree())
	var box := bar.get_global_rect()
	var window := hand.get_global_rect()
	assert_almost_eq(box.size.x, 8.0, 0.5, "slim")
	assert_gte(box.position.x, window.end.x - StackHand.BORDER - 0.5, "on the frame's right border, clear of the cards")
	assert_lte(box.end.x, window.end.x, "inside the window")
	assert_gte(box.position.y, window.position.y + StackHand.TITLE_HEIGHT - 0.5, "under the title")
	assert_lte(box.end.y, window.end.y - StackHand.FOOT + 0.5, "above the foot")
	assert_eq([bar.max_value, bar.page, bar.value], [16.0, 15.0, 1.0], "the thumb is the listed run: the last 15 of 16")
	assert_eq(bar.focus_mode, Control.FOCUS_NONE, "Enter and Space stay the duel's")
	assert_eq(_lit(hand), Vector2i(1, 0), "the up arrow is lit: a card lies above; nothing lies below")
	assert_eq([_above(hand), _below(hand)], [1, 0])


func test_thirty_cards_scroll_and_every_card_can_be_reached() -> void:
	await _open(_hand_of(30))
	var hand := _window()
	assert_true(hand.is_scrolling())
	assert_eq(_listed(hand).size(), 15)
	assert_lte(hand.get_global_rect().end.y, 800.0)
	var cards: Array = g.players[0].hand
	var seen := {}
	var middle := hand.get_global_rect().get_center()
	for step in 20:
		for card in _listed(hand):
			seen[card] = true
		assert_eq(_listed(hand).size(), 15)
		await _wheel(middle, false)
	assert_eq(seen.size(), 30, "the wheel brings every card into the list")
	assert_eq(_listed(hand), _plain(cards.slice(0, 15)), "and it stops at the hand's first card: no going round")
	assert_eq([_above(hand), _below(hand)], [0, 15])
	assert_eq(_lit(hand), Vector2i(0, 1), "at the top only the down arrow is lit")
	for step in 20:
		await _wheel(middle, true)
	assert_eq(_listed(hand), _plain(cards.slice(15)), "and at the newest card going down")
	assert_eq(_lit(hand), Vector2i(1, 0))


func test_the_arrows_scroll_a_card_a_click_and_stop_at_the_ends() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	var cards: Array = g.players[0].hand
	assert_eq(_listed(hand), _plain(cards.slice(3)), "at rest: the last fifteen")
	await _click(_arrow_down(hand))
	assert_eq(_listed(hand), _plain(cards.slice(3)), "the down arrow at the end does nothing: the list does not go round")
	await _click(_arrow_up(hand))
	assert_eq(_listed(hand), _plain(cards.slice(2, 17)), "the up arrow: one card toward the first")
	assert_eq(_lit(hand), Vector2i(1, 1), "cards lie both ways: both arrows lit")
	await _click(_arrow_up(hand))
	await _click(_arrow_up(hand))
	assert_eq(_listed(hand), _plain(cards.slice(0, 15)), "the hand's first card on top")
	assert_eq(_lit(hand), Vector2i(0, 1))
	await _click(_arrow_up(hand))
	assert_eq(_listed(hand), _plain(cards.slice(0, 15)), "and there it stops")
	await _click(_arrow_down(hand))
	assert_eq(_listed(hand), _plain(cards.slice(1, 16)), "the down arrow: one card toward the newest")
	assert_false(hand.is_collapsed(), "the arrows of a full window do not fold it")
	assert_eq(hand.get_global_rect().position, Vector2(Settings.hand_stack_pos()), "nor move it")
	var bar := _bar(hand)
	assert_not_null(bar)
	if bar != null:
		assert_eq(bar.value, 1.0, "the thumb follows the arrows")
	var up := hand.find_child("ScrollUp", true, false) as Control
	var down := hand.find_child("ScrollDown", true, false) as Control
	assert_not_null(up)
	if up != null and down != null:
		assert_eq([up.tooltip_text, down.tooltip_text], ["Scroll up", "Scroll down"])


func test_the_list_is_a_plain_run_of_the_hand() -> void:
	var probe := StackHand.new()
	autofree(probe)
	assert_true(probe.has_method("listed_at"), "the window can say what it lists")
	if not probe.has_method("listed_at"):
		return
	var hand := [0, 1, 2, 3, 4, 5, 6]
	assert_eq(probe.call("listed_at", hand, 4, 3), [3, 4, 5, 6], "at rest it ends on the last card")
	assert_eq(probe.call("listed_at", hand, 4, 2), [2, 3, 4, 5], "a card further up")
	assert_eq(probe.call("listed_at", hand, 4, 0), [0, 1, 2, 3], "the top")
	assert_eq(probe.call("listed_at", hand, 4, -2), [0, 1, 2, 3], "never past the first card")
	assert_eq(probe.call("listed_at", hand, 4, 9), [3, 4, 5, 6], "nor past the last: no going round")
	assert_eq(probe.call("listed_at", hand, 9, 2), hand, "never more than the hand")
	assert_eq(probe.call("listed_at", [], 4, 1), [])


func test_the_wheel_over_the_window_scrolls_it() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	var middle := hand.get_global_rect().get_center()
	await _wheel(middle, true)
	assert_eq([_above(hand), _below(hand)], [3, 0], "a notch down at the end: nothing")
	await _wheel(middle, false)
	await _wheel(middle, false)
	assert_eq([_above(hand), _below(hand)], [1, 2], "two notches up: two cards toward the first")
	await _wheel(Vector2(600, 600), false)
	assert_eq([_above(hand), _below(hand)], [1, 2], "the wheel elsewhere is not the hand's")
	await _wheel(middle, true)
	assert_eq([_above(hand), _below(hand)], [2, 1], "a notch down: back toward the newest")


func test_the_wheel_is_left_alone_over_a_hand_that_fits() -> void:
	await _open(_hand_of(6))
	var hand := _window()
	await _wheel(hand.get_global_rect().get_center(), false)
	assert_false(hand.is_scrolling())
	assert_eq(_listed(hand), _plain(g.players[0].hand))


func test_the_thumb_drags_and_the_track_goes_a_page() -> void:
	await _open(_hand_of(30))
	var hand := _window()
	var cards: Array = g.players[0].hand
	var bar := _bar(hand)
	assert_not_null(bar, "control: the scrollbar")
	if bar == null:
		return
	var track := bar.get_global_rect()
	# A click on the track above the thumb: a window's worth toward the first card.
	await _click(Vector2(track.get_center().x, track.position.y + 4.0))
	assert_eq(_listed(hand), _plain(cards.slice(0, 15)), "a page up: the first fifteen")
	assert_eq(bar.value, 0.0)
	# A click on the track below the thumb: a page down.
	await _click(Vector2(track.get_center().x, track.end.y - 4.0))
	assert_eq(_listed(hand), _plain(cards.slice(15)), "a page down: the last fifteen")
	# The thumb, pressed and pulled up the track.
	var grip := Vector2(track.get_center().x, track.end.y - 40.0)
	_point(grip)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = grip
	press.global_position = grip
	get_viewport().push_input(press, true)
	await get_tree().process_frame
	for i in 5:
		var to := grip - Vector2(0, 16.0 * (i + 1))
		var pull := InputEventMouseMotion.new()
		pull.position = to
		pull.global_position = to
		pull.relative = Vector2(0, -16)
		pull.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(pull, true)
		await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = grip - Vector2(0, 80)
	release.global_position = release.position
	get_viewport().push_input(release, true)
	await get_tree().process_frame
	assert_gt(_below(hand), 0, "the thumb pulled up scrolls toward the first card")
	assert_lt(_above(hand), 15)
	assert_eq(_listed(hand), _plain(cards.slice(_above(hand), _above(hand) + 15)), "the list is the run the thumb names")
	assert_eq(bar.value, float(_above(hand)))


func test_a_card_drawn_brings_the_list_back_to_its_rest() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	var middle := hand.get_global_rect().get_center()
	for i in 3:
		await _wheel(middle, false)
	assert_eq(_below(hand), 3, "control: scrolled up")
	g.draw_cards(0, 1)
	screen._refresh()
	await get_tree().process_frame
	assert_eq(_below(hand), 0, "a card more: the list goes back to its rest")
	assert_eq(_listed(hand).back(), g.players[0].hand.back(), "so the card just drawn is the one drawn whole")
	for i in 2:
		await _wheel(middle, false)
	# A card played leaves the list where it was.
	g.players[0].hand.remove_at(0)
	screen._refresh()
	await get_tree().process_frame
	assert_eq(_below(hand), 2)


func test_a_hand_that_shrinks_to_fit_stops_scrolling() -> void:
	await _open(_hand_of(16))
	var hand := _window()
	await _wheel(hand.get_global_rect().get_center(), false)
	assert_true(_bar_shows(hand), "control: the bar is up")
	g.players[0].hand.remove_at(0)
	screen._refresh()
	await get_tree().process_frame
	assert_false(hand.is_scrolling(), "15 fit")
	assert_eq(_listed(hand), _plain(g.players[0].hand), "the whole hand, in its order")
	assert_false(_bar_shows(hand), "the bar is put away")
	assert_eq(_lit(hand), Vector2i.ZERO, "and no arrow is lit")


func test_a_hand_that_fits_keeps_the_fold() -> void:
	await _open(_hand_of(6))
	var hand := _window()
	var bar := hand._title_bg.get_global_rect()
	await _click(Vector2(bar.position.x + 8.0, bar.get_center().y))
	assert_true(hand.is_collapsed(), "the left arrow folds a hand that fits, as before")
	await _click(Vector2(bar.end.x - 8.0, bar.get_center().y))
	assert_false(hand.is_collapsed(), "the right arrow unfolds it")
	assert_false(_bar_shows(hand))


func test_a_full_window_still_folds_from_its_title() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	hand.toggle_collapsed()
	await get_tree().process_frame
	assert_true(hand.is_collapsed())
	assert_false(hand.is_scrolling(), "eighteen name bands fit")
	assert_false(_bar_shows(hand))
	assert_lte(hand.get_global_rect().end.y, 800.0)
	hand.toggle_collapsed()
	await get_tree().process_frame
	assert_true(hand.is_scrolling())


func test_a_folded_title_keeps_clear_of_the_down_arrow() -> void:
	# `Your hand (18) [+]` ran into the painted down arrow (x 135 of the
	# window's 154): the label reached to x 136 and the words are wider
	# than the room between the arrows.
	await _open(_hand_of(18))
	var hand := _window()
	hand.toggle_collapsed()
	await wait_process_frames(2)
	var words: String = hand._title.text
	assert_true(words.begins_with("Your hand (18)"), words)
	assert_true(words.contains("+"), "the fold's mark is still there: %s" % words)
	var font := hand._title.get_theme_font("font")
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1,
		hand._title.get_theme_font_size("font_size")).x
	var label := hand._title.get_global_rect()
	var arrow := hand.get_global_rect().position.x + 135.0
	assert_lte(label.position.x + wide, arrow - 1.0, "the words end short of the down arrow (%s, %d px)" % [words, wide])
	assert_lte(label.end.x, arrow - 1.0, "and the label itself does")
	hand.toggle_collapsed()
	# A short count keeps s30's mark whole.
	while g.players[0].hand.size() > 6:
		g.players[0].hand.remove_at(0)
	screen._refresh()
	await get_tree().process_frame
	hand.toggle_collapsed()
	await get_tree().process_frame
	assert_eq(hand._title.text, "Your hand (6) [+]")


func test_a_window_moved_up_lists_more() -> void:
	await _open(_hand_of(18))
	var hand := _window()
	assert_eq(_listed(hand).size(), 15)
	hand.position.y -= 51.0
	hand._refit()
	await get_tree().process_frame
	assert_eq(_listed(hand).size(), 18, "three rows more room: the whole hand")
	assert_false(hand.is_scrolling())
	assert_false(_bar_shows(hand))
	hand.position.y += 300.0
	hand._refit()
	await get_tree().process_frame
	assert_true(hand.is_scrolling())
	assert_gte(_listed(hand).size(), StackHand.LEAST_LISTED, "never fewer than three")
	assert_eq(_listed(hand).back(), g.players[0].hand.back(), "still ending at the newest card")
	assert_true(_bar_shows(hand))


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
	assert_true(up.has_meta(PadControls.TARGET_META))
	assert_eq(StackHand.PAD_TARGET, PadControls.TARGET_META, "by the pad layer's own word")
	assert_true(layer.point_at(up), "the pointer goes to the arrow")
	layer.flush()
	assert_true(layer.is_on(up))
	for pressed in [true, false]:
		var a := InputEventJoypadButton.new()
		a.device = 0
		a.button_index = JOY_BUTTON_A
		a.pressed = pressed
		Input.parse_input_event(a)
		Input.flush_buffered_events()
		layer.flush()
	await get_tree().process_frame
	assert_eq([_above(hand), _below(hand)], [2, 1], "A on the up arrow scrolls a card up")
	# The right stick is the wheel, at the pointer.
	assert_true(layer.point_at(hand._title_bg))
	layer.flush()
	var tilt := InputEventJoypadMotion.new()
	tilt.device = 0
	tilt.axis = JOY_AXIS_RIGHT_Y
	tilt.axis_value = -1.0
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
	assert_gt(_below(hand), 1, "the right stick up scrolls it on")
	# A hand that fits again has no targets to hop to.
	while g.players[0].hand.size() > 6:
		g.players[0].hand.remove_at(0)
	screen._refresh()
	await get_tree().process_frame
	assert_false(down.is_visible_in_tree())
	assert_false(down.has_meta(PadControls.TARGET_META))


func test_the_opponents_revealed_hand_is_the_same_window() -> void:
	await _open(_hand_of(3))
	var theirs := screen._hand_rows[0] as StackHand
	assert_not_null(theirs)
	for i in 24:
		var card := CardInstance.new(CardRegistry.get_card(NAMES[i % NAMES.size()]), 98000 + i, 1)
		g._instances[card.id] = card
		card.zone = Mtg.Zone.HAND
		g.players[1].hand.append(card)
	screen._refresh()
	await get_tree().process_frame
	assert_false(theirs.is_scrolling(), "hidden, it is its title bar: nothing to scroll")
	assert_false(_bar_shows(theirs))
	g.players[1].hand_revealed = true
	screen._refresh()
	await wait_process_frames(2)
	assert_true(theirs.is_scrolling(), "revealed, 24 cards do not fit under its bar")
	assert_lte(theirs.get_global_rect().end.y, 800.0, "it ends at the foot of the screen")
	assert_eq(theirs._title.text, "Opponent (24)")
	assert_true(_bar_shows(theirs), "with its scrollbar")
	assert_eq(_lit(theirs), Vector2i(1, 0))
	var shown := _listed(theirs)
	assert_eq(shown.back(), g.players[1].hand.back(), "ending at their newest card")
	await _wheel(theirs.get_global_rect().get_center(), false)
	assert_eq(_below(theirs), 1, "and the wheel scrolls it")
	g.players[1].hand_revealed = false
	screen._refresh()
	await get_tree().process_frame
	assert_false(_bar_shows(theirs), "hidden again: the bar goes with the list")


func test_a_hotseat_seats_window_is_the_same_window() -> void:
	var table := load("res://game/duel/duel_screen.tscn").instantiate() as DuelScreen
	table.config = DuelConfig.hotseat_default()
	table.config.hotseat_privacy = true
	table.config.rng_seed = 92000
	var stage := CanvasLayer.new()
	stage.layer = 200
	add_child_autofree(stage)
	# A seat's window is placed against the game's window, not the table:
	# the table is given the window's own size.
	var view := get_viewport().get_visible_rect().size
	var holder := Control.new()
	holder.size = view
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(holder)
	holder.add_child(table)
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(3)
	screen = table
	g = table.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	table._refresh()
	var seat := table._hand_rows[1] as HotseatHand
	assert_not_null(seat, "control: seat 0's own window")
	if seat == null:
		return
	seat.toggle_button.pressed.emit()   # Show hand
	await wait_process_frames(2)
	assert_true(seat.revealed, "control: the seat looks at its hand")
	var held := g.players[0].hand.size()
	for i in 12 - held:
		var card := CardInstance.new(CardRegistry.get_card(NAMES[i % NAMES.size()]), 98100 + i, 0)
		g._instances[card.id] = card
		card.zone = Mtg.Zone.HAND
		g.players[0].hand.append(card)
	table._refresh()
	await wait_process_frames(2)
	assert_true(seat.is_scrolling(), "twelve cards do not fit over the foot of the screen where the seat's window stands")
	assert_lte(seat.get_global_rect().end.y, view.y + 0.5, "it ends at the foot of the screen")
	var listed := _listed(seat)
	assert_lt(listed.size(), 12)
	assert_eq(listed.back(), g.players[0].hand.back())
	var bar := _bar(seat)
	assert_not_null(bar, "the seat's window has the scrollbar")
	if bar == null:
		return
	assert_true(bar.is_visible_in_tree())
	var frame_end := seat.global_position.x + StackHand.WIDTH
	assert_lte(bar.get_global_rect().end.x, frame_end, "on the frame's border")
	assert_lt(bar.get_global_rect().end.x, seat.toggle_button.get_global_rect().position.x, "left of the seat's button")
	assert_eq(_lit(seat), Vector2i(1, 0))
	await _wheel(seat.get_global_rect().position + Vector2(60, 80), false)
	assert_eq(_below(seat), 1, "the wheel scrolls it")
	seat.toggle_button.pressed.emit()   # Hide hand
	await wait_process_frames(2)
	assert_false(_bar_shows(seat), "hidden: no list, no bar")
	assert_eq(seat._title.text, "Player 1 (12)", "the count stays whole")
	assert_lte(seat.get_global_rect().end.y, view.y + 0.5, "and the stack of card backs ends at the foot of the screen too")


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

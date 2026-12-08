extends GutTest
## THE OPENING SHUFFLE, SEEN ([ShuffleFan], [method
## DuelOptions.shuffle_animation]; the owner, 2026-12-05: "keep it as a pure
## opt-in option with setting in options"). Off unless chosen; on, each
## library lays a row of card backs out — 1997's count (a third of the
## library, at least five, at most a hundred) and spacing (15% of a card) —
## and gathers it back from the right end, about a second, then frees
## itself. Never headless; the Options screen carries the switch.

const CARD := Vector2(40, 56)

var _saved: Variant = null
var _had := false


func before_each() -> void:
	_had = Settings.has_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	_saved = Settings.get_value(DuelOptions.SHUFFLE_ANIMATION_KEY, null)


func after_each() -> void:
	if _had:
		Settings.set_value(DuelOptions.SHUFFLE_ANIMATION_KEY, _saved, false)
	else:
		Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)


## A library stack as the duel draws it: sheets of card backs, the front
## one last, at [param at].
func _stack(at: Vector2, sheets := 3) -> Control:
	var stack := Control.new()
	stack.position = at
	stack.size = CARD + Vector2(10, 10)
	add_child_autofree(stack)
	for j in sheets:
		var sheet := TextureRect.new()
		sheet.size = CARD
		sheet.position = Vector2(2 * j, 2 * j)
		stack.add_child(sheet)
	return stack


## On unless switched off (the owner, 2026-12-08: "Card shuffle animations
## should be default on ;)"; it began opt-in on 2026-12-05).
func test_on_unless_switched_off() -> void:
	Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	assert_true(DuelOptions.shuffle_animation(), "on by default")
	DuelOptions.set_shuffle_animation(false)
	assert_false(DuelOptions.shuffle_animation(), "a player who switched it off keeps it off")
	DuelOptions.set_shuffle_animation(true)
	assert_true(DuelOptions.shuffle_animation())
	# A hand-edited settings.cfg reads as every switch does (Settings.coerce).
	Settings.set_value(DuelOptions.SHUFFLE_ANIMATION_KEY, "no", false)
	assert_false(DuelOptions.shuffle_animation(), "no is off")
	Settings.set_value(DuelOptions.SHUFFLE_ANIMATION_KEY, "perhaps", false)
	assert_true(DuelOptions.shuffle_animation(), "anything else is the default, on")
	Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)


func test_the_1997_count() -> void:
	assert_eq(ShuffleFan.cards_for(0), 0)
	assert_eq(ShuffleFan.cards_for(3), 3)
	assert_eq(ShuffleFan.cards_for(5), 5)
	assert_eq(ShuffleFan.cards_for(7), 5, "a third, but never fewer than five")
	assert_eq(ShuffleFan.cards_for(33), 11)
	assert_eq(ShuffleFan.cards_for(40), 13)
	assert_eq(ShuffleFan.cards_for(500), 33, "a hundred at most, then a third")


func test_about_a_second() -> void:
	assert_between(ShuffleFan.length(), 0.8, 1.2)


func test_piles_are_the_front_sheets_of_the_libraries_with_cards() -> void:
	var mine := _stack(Vector2(100, 400))
	var theirs := _stack(Vector2(100, 40))
	var empty := _stack(Vector2(300, 40), 0)
	await get_tree().process_frame
	var piles := ShuffleFan.piles_of([mine, theirs, empty], [33, 0, 20])
	assert_eq(piles.size(), 1, "an empty library and a stack with no sheet lay nothing")
	var front := mine.get_child(mine.get_child_count() - 1) as TextureRect
	assert_eq(piles[0]["rect"], front.get_global_rect(), "the top card")
	assert_eq(piles[0]["count"], 33)


func test_the_row_is_laid_out_and_gathered_from_the_right() -> void:
	var fan := ShuffleFan.new()
	add_child_autofree(fan)
	var origin := Vector2(100, 400)
	fan.build([{"rect": Rect2(origin, CARD), "count": 40}], null)
	var cards := fan.row_cards(0)
	assert_eq(cards.size(), 13)
	for card in cards:
		assert_false(card.visible, "hidden on the pile before the clock runs")
		assert_eq(card.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(fan.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the table is not blocked by the row")
	# All laid out: each card 15% of a card right of the one before.
	fan.advance(ShuffleFan.DEAL + ShuffleFan.SLIDE + 0.01)
	for i in cards.size():
		assert_true(cards[i].visible, "card %d out" % i)
		assert_almost_eq(cards[i].global_position.x, origin.x + ShuffleFan.STEP * CARD.x * i, 0.01)
		assert_almost_eq(cards[i].global_position.y, origin.y, 0.01)
	# The gathering takes the rightmost card first.
	fan.advance(ShuffleFan.HOLD + ShuffleFan.GATHER * 0.5)
	assert_lt(cards[12].global_position.x, origin.x + ShuffleFan.STEP * CARD.x * 12 - 0.01, "the last card is on its way back")
	assert_almost_eq(cards[0].global_position.x, origin.x, 0.01)
	assert_almost_eq(cards[1].global_position.x, origin.x + ShuffleFan.STEP * CARD.x, 0.01, "the second card still out")
	watch_signals(fan)
	fan.advance(ShuffleFan.length())
	assert_signal_emitted(fan, "finished")
	assert_true(fan.is_done())
	for card in cards:
		assert_false(card.visible, "every card back on its pile")


func test_two_libraries_at_once_and_a_small_one_whole() -> void:
	var fan := ShuffleFan.new()
	add_child_autofree(fan)
	fan.build([{"rect": Rect2(Vector2(10, 300), CARD), "count": 33},
		{"rect": Rect2(Vector2(10, 20), CARD), "count": 4}], null)
	assert_eq(fan.row_cards(0).size(), 11)
	assert_eq(fan.row_cards(1).size(), 4)
	fan.advance(ShuffleFan.DEAL + ShuffleFan.SLIDE + 0.01)
	assert_almost_eq(fan.row_cards(1)[3].global_position.x, 10.0 + ShuffleFan.STEP * CARD.x * 3, 0.01)


func test_nothing_to_lay_out_finishes_at_once() -> void:
	var fan := ShuffleFan.new()
	add_child(fan)
	watch_signals(fan)
	await fan.run([], null)
	assert_signal_emitted(fan, "finished")
	await get_tree().process_frame
	assert_false(is_instance_valid(fan), "it frees itself")


func test_a_whole_run_frees_itself() -> void:
	var fan := ShuffleFan.new()
	add_child(fan)
	watch_signals(fan)
	fan.build([{"rect": Rect2(Vector2(10, 300), CARD), "count": 6}], null)
	fan.advance(ShuffleFan.length() + 0.01)
	assert_signal_emitted(fan, "finished")
	await get_tree().process_frame
	assert_false(is_instance_valid(fan))


func test_never_headless() -> void:
	DuelOptions.set_shuffle_animation(true)
	var screen: DuelScreen = load("res://game/duel/duel_screen.gd").new()
	if DisplayServer.get_name() == "headless":
		assert_false(screen.shuffle_fan_wanted(), "no window, no row")
	else:
		assert_true(screen.shuffle_fan_wanted())
	screen.free()


func test_the_options_screen_switch() -> void:
	Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	var screen: Node = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var switch := screen.find_child("ShuffleAnimation", true, false) as CheckButton
	assert_not_null(switch)
	assert_true(switch.button_pressed, "on unless switched off")
	switch.button_pressed = false
	assert_false(DuelOptions.shuffle_animation())
	switch.button_pressed = true
	assert_true(DuelOptions.shuffle_animation())

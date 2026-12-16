extends GutTest
## NOTHING READS THE GAME WHILE THE COMPUTER THINKS (the bug campaign of
## 2026-12-16, hduel-3; [ThinkGate]: "THE GAME HAS ONE OWNER AT A TIME").
##
## The input is fenced and the screen's own redraw waits, but three readers
## ran on their own clock: the Showcase's hover pause ([CardPreview]) drew a
## card off the game the decision's search was moving, a resized window
## re-listed the hand window ([StackHand], every card's castable mark asked
## of the game), and a spell's flight ([SpellFlight]) built its card. Pinned
## here: each waits while the decision runs and does its work after it.

const PAUSE_KEY := DuelScreenOptions.HOVER_PAUSE_KEY

var _saved := {}


class SlowAi extends AiPlayer:
	var gate := Semaphore.new()
	func act(game: MtgGame) -> String:
		gate.wait()
		return super.act(game)


func before_each() -> void:
	for key in [ThinkGate.SETTING, PAUSE_KEY]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.set_value(ThinkGate.SETTING, true)


func after_each() -> void:
	ThinkGate.join()
	ThinkGate.drop()
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	await get_tree().process_frame


## A demo table whose computer to act thinks on its own thread, held open
## by a [SlowAi] until the test lets it go.
func _thinking_table() -> Array:
	var config := DuelConfig.demo_default()
	config.pace = 1000.0
	config.rng_seed = 20261216
	var t: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	t.config = config
	t.think_on_thread = true
	add_child_autofree(t)
	for i in 3:
		await get_tree().process_frame
	var pid := t._ai_seat_to_act()
	var slow := SlowAi.new(pid, AiProfile.wizard())
	t._ais[pid] = slow
	t.game.set_agent(pid, slow)
	return [t, slow]


func _let_go(t: DuelScreen, slow: SlowAi) -> void:
	slow.gate.post()
	while t.thinking():
		await get_tree().process_frame


# ------------------------------------------------- the hover pause --

func test_the_hover_pause_waits_for_the_decision() -> void:
	if not ThinkGate.available():
		pass_test("no threads here")
		return
	var made := await _thinking_table()
	var t: DuelScreen = made[0]
	var slow: SlowAi = made[1]
	var some: CardInstance = t.game.players[0].hand[0] if not t.game.players[0].hand.is_empty() \
		else t.game.players[0].library[0]
	var now := [1000]
	t._card_preview.hover_clock = func() -> int: return now[0]
	t._card_preview.hover_pause_ms = 500
	t._card_preview.show_back()
	t._card_preview.hover_card(some)
	t._ai_step()
	var started := t.thinking()
	now[0] = 2000   # the pointer has rested half a second
	await get_tree().process_frame
	await get_tree().process_frame
	var shown_while := t._card_preview._shown == some
	var waiting_while := t._card_preview.hover_is_waiting()
	await _let_go(t, slow)
	assert_true(started, "control: the decision ran on its own thread")
	assert_false(shown_while, "the Showcase read nothing off the game while the computer thought")
	assert_true(waiting_while, "the hover still waits")
	# Once the decision is over, the wait is counted again and shows the card.
	now[0] += 1000
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(t._card_preview._shown, some, "the card shows once the decision is over")
	assert_false(t._card_preview.hover_is_waiting())


func test_the_showcase_is_told_when_the_screen_thinks() -> void:
	var t: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(t)
	await get_tree().process_frame
	for reader: Object in [t._card_preview, t._flight, t._hand_rows[0], t._hand_rows[1]]:
		if not (reader is StackHand or reader is CardPreview or reader is SpellFlight):
			continue
		var blocked: Callable = reader.get("blocked")
		assert_true(blocked.is_valid(), "%s is told" % reader.get_class())
		t._thinking = true
		assert_true(bool(blocked.call()), "%s waits while the screen thinks" % reader.get_class())
		t._thinking = false
		assert_false(bool(blocked.call()))


# --------------------------------------------------- the hand window --

func test_a_resize_waits_for_the_decision_to_relist_the_hand() -> void:
	if not ThinkGate.available():
		pass_test("no threads here")
		return
	var made := await _thinking_table()
	var t: DuelScreen = made[0]
	var slow: SlowAi = made[1]
	var hand := t._hand_rows[1] as StackHand
	t._ai_step()
	var started := t.thinking()
	var before := hand._listed_fit
	# The player drags the game window smaller: the hand window now stands
	# near the foot of the screen and fits fewer cards.
	hand.position.y = get_viewport().get_visible_rect().size.y - StackHand.TITLE_HEIGHT - 60
	get_viewport().size_changed.emit()
	var listed_while := hand._listed_fit
	await _let_go(t, slow)
	assert_true(started, "control: the decision ran on its own thread")
	assert_gt(before, 0, "control: the hand window listed cards")
	assert_eq(listed_while, before, "the hand window did not re-list while the computer thought")
	var withheld := hand._hidden and hand.bar_only_when_hidden
	assert_eq(hand._listed_fit, hand.room_for(hand._listed_of, hand._hidden and not withheld),
		"once the decision is over the window lists what fits where it stands")


# --------------------------------------------------- the spell flight --

func test_a_spell_flight_waits_for_the_decision() -> void:
	var flight := SpellFlight.new()
	add_child_autofree(flight)
	var waiting := [true]
	flight.blocked = func() -> bool: return waiting[0]
	flight.fallback = func(_pid: int) -> Rect2: return Rect2(Vector2(300, 300), MiniCard.SIZE)
	var inst := CardInstance.new(CardRegistry.get_card("Grizzly Bears"), 7001, 0)
	flight._pending[inst.id] = {"from": Rect2(Vector2(10, 10), MiniCard.SIZE), "inst": inst, "wait": 0}
	flight._process(0.0)
	assert_eq(flight._pending.size(), 1, "no card is built off the game while the computer thinks")
	assert_false(flight._ghosts.has(inst.id), "no ghost card in the air")
	waiting[0] = false
	flight._process(0.0)
	assert_true(flight._pending.is_empty(), "after it, the flight goes")
	assert_true(flight._ghosts.has(inst.id), "its ghost card is in the air")

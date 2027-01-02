extends GameTest
## ONE PRESS OF SPACE IS ONE DONE (issue #79: "space always double click on
## this assign attacker phase?"). A Button the mouse has clicked keeps the
## keyboard, and the engine presses a focused Button as Space comes UP, without
## taking the key as it goes DOWN.

var screen: DuelScreen


func before_all() -> void:
	CardRegistry.ensure_loaded()


func after_each() -> void:
	screen = null
	g = null


## The computer's Bears attack, and the player holds the fast effects before
## the blocks: a Bolt in hand, a Mountain, and a Wall that can block.
func _attacked() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	g = screen.game
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Wall of Stone")
	give_hand(0, "Lightning Bolt")
	var bears := put_battlefield(1, "Grizzly Bears")
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	assert_ok(g.declare_attackers(1, [bears.id]))
	assert_ok(g.pass_priority(1))
	screen._refresh()
	await wait_process_frames(2)
	assert_eq(g.priority_player, 0, "control: the player's fast effects")
	assert_false(g.awaiting_blockers, "control: before the blocks")


func _key(code: int) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		get_viewport().push_input(key)
		await wait_process_frames(2)


## A click's own leaving: the keys on [param button], its ring not shown.
func _left_by_the_mouse(button: Button) -> void:
	button.grab_focus(true)
	assert_true(button.has_focus() and not button.has_focus(true), "control: held, and unseen")


func _blocks_are_asked(why: String) -> void:
	assert_true(g.awaiting_blockers, why)
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS, why)


func test_space_goes_to_the_blocks_and_waits_there() -> void:
	await _attacked()
	await _key(KEY_SPACE)
	_blocks_are_asked("one press, one step")


func test_space_is_one_press_after_a_click_on_done() -> void:
	await _attacked()
	_left_by_the_mouse(screen._pass_button)
	await _key(KEY_SPACE)
	_blocks_are_asked("Done holds the keyboard: still one press")


func test_return_is_one_press_after_a_click_on_done() -> void:
	await _attacked()
	_left_by_the_mouse(screen._pass_button)
	await _key(KEY_ENTER)
	_blocks_are_asked("Return the same")


func test_a_real_click_on_done_leaves_its_ring_unseen() -> void:
	await _attacked()
	var done := screen._pass_button
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = done.get_global_rect().get_center()
		click.global_position = click.position
		get_viewport().push_input(click, true)
		await wait_process_frames(2)
	_blocks_are_asked("the click is one Done")
	assert_true(done.has_focus(), "the click left the keys on Done")
	assert_false(done.has_focus(true), "no ring from a click")


func test_space_is_not_also_a_click_on_the_card_last_clicked() -> void:
	await _attacked()
	var cards := screen.find_children("*", "MiniCard", true, false).filter(func(card: MiniCard) -> bool:
		return card.is_visible_in_tree() and card.focus_mode == Control.FOCUS_ALL and not card.disabled)
	assert_false(cards.is_empty(), "control: a card that takes the keys")
	var clicks := [0]
	for card: MiniCard in cards:
		card.pressed.connect(func() -> void: clicks[0] += 1)
	_left_by_the_mouse(cards[0])
	await _key(KEY_SPACE)
	_blocks_are_asked("the table's Done")
	assert_eq(clicks[0], 0, "and no click on the card")


func test_a_button_walked_to_with_the_keys_keeps_space() -> void:
	await _attacked()
	screen._pass_button.grab_focus()      # its ring shows
	await _key(KEY_SPACE)
	_blocks_are_asked("the ring's Done, once")


func test_a_question_put_aside_comes_back_with_one_space() -> void:
	await _attacked()
	var choice := PlayerChoice.new(PlayerChoice.Kind.YES_NO, 0, "Pay {1}?")
	g.awaiting_choice = choice
	screen._build_choice_overlay(choice)
	await wait_process_frames(2)
	assert_not_null(screen._choice_overlay, "control: the question")
	screen._fold_question(true)
	await wait_process_frames(2)
	assert_true(screen.question_folded(), "control: put aside")
	_left_by_the_mouse(screen._pass_button)
	await _key(KEY_SPACE)
	assert_false(screen.question_folded(), "back, and not put aside again")
	g.awaiting_choice = null

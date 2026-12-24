extends GutTest
## X AND Y IN A DUEL (2026-12-24, [QoL]) - the owner, on a Steam Deck: *"Could
## we implement an X button that is always pass priority in duel (or done)
## regardless of mouse position and Y that is the second button in priority
## (like skip battle in combat phase)."*
##
## X was Done already ([Controls] `duel_done`) but for one place: a damage
## prevention window that waits for the player refused it. Y is a new action,
## `duel_second`: the button beside Done on the Situation Bar, Skip or Cancel
## ([method DuelScreen._press_second_button]); it was the hand, which moved to
## the left stick's press. Every press here is a pad button pushed into the
## viewport with the mouse resting somewhere else.

var screen: DuelScreen
var _saved_stops: Variant = null
var _next_id := 973000


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null
	Controls.reset()
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]   # seat 1 is the computer
	config.pace = 1000.0                         # its beat waits on the test
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame


func after_each() -> void:
	Controls.reset()
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)
	ThinkGate.join()
	ThinkGate.drop()


## The human's own [param step], priority theirs, both boards and hands
## empty, no Stop but the ones a test sets.
func _stand_at(step: Mtg.Step) -> MtgGame:
	var g := screen.game
	g._probing = true
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(step))
	g.awaiting_attackers = false
	g.awaiting_blockers = false
	g.priority_player = 0
	g._passes = 0
	g.stack.clear()
	for p in g.players:
		p.battlefield.clear()
		p.hand.clear()
		p.mana_pool.clear()
	g._probing = false
	screen.stops.clear_all()
	screen.stops.set_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, screen._phase_icon_slot(step), true)
	screen.mode = DuelScreen.Mode.NORMAL
	return g


func _card(card_name: String, seat: int, zone: Mtg.Zone) -> CardInstance:
	var g := screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), _next_id, seat)
	_next_id += 1
	g._probing = true
	g._instances[inst.id] = inst
	if zone == Mtg.Zone.HAND:
		inst.zone = zone
		g.players[seat].hand.append(inst)
	else:
		g._put_on_battlefield(inst, seat)
		inst.summoning_sick = false
	g.recalculate()
	g._probing = false
	return inst


## One press of a pad button, the mouse resting over the sidebar.
func _pad(button: JoyButton) -> void:
	var rest := InputEventMouseMotion.new()
	rest.position = Vector2(20, 20)
	rest.global_position = rest.position
	get_viewport().push_input(rest)
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		get_viewport().push_input(event)
	await get_tree().process_frame


# ------------------------------------------------------------- Y: Skip --

func test_y_is_skip_when_the_bar_asks_begin_or_skip() -> void:
	var g := _stand_at(Mtg.Step.COMBAT_BEGIN)
	_card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	screen._refresh()
	assert_true(screen._skip_button.visible, "control: Begin and Skip are on the bar")
	await _pad(JOY_BUTTON_Y)
	assert_eq(g.current_step(), Mtg.Step.MAIN2, "the second main phase, as the Skip button")
	assert_true(g.combat.attackers.is_empty())
	assert_false(screen.is_paused())


func test_x_is_begin_when_the_bar_asks_begin_or_skip() -> void:
	var g := _stand_at(Mtg.Step.COMBAT_BEGIN)
	_card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	screen._refresh()
	await _pad(JOY_BUTTON_X)
	for _i in 4:   # the computer's pass, by hand
		if g.current_step() != Mtg.Step.COMBAT_BEGIN:
			break
		g.pass_priority(g.priority_player)
		screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "on to the attackers")


# ----------------------------------------------------------- Y: Cancel --

func test_y_is_cancel_while_cancel_stands_on_the_bar() -> void:
	_stand_at(Mtg.Step.MAIN1)
	_card("Mountain", 0, Mtg.Zone.BATTLEFIELD)
	var bolt := _card("Lightning Bolt", 0, Mtg.Zone.HAND)
	screen._refresh()
	screen._click_hand_card(bolt)
	screen._refresh()
	assert_true(screen._cancel_button.visible, "control: the Bolt asks for its target")
	await _pad(JOY_BUTTON_Y)
	assert_null(screen._pending_card, "the cast is taken back")
	assert_eq(bolt.zone, Mtg.Zone.HAND)
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)


func test_y_takes_the_attackers_back_and_x_sends_them() -> void:
	var g := _stand_at(Mtg.Step.COMBAT_BEGIN)
	var bear := _card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	g._probing = true
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g._probing = false
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "control")
	await _pad(JOY_BUTTON_Y)
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "nobody chosen: Done alone, and Y is nothing")
	assert_false(screen.is_paused(), "nor the Pause window")
	screen._selected_attackers.append(bear.id)
	screen._refresh()
	await _pad(JOY_BUTTON_Y)
	assert_true(screen._selected_attackers.is_empty(), "Cancel")
	screen._selected_attackers.append(bear.id)
	screen._refresh()
	await _pad(JOY_BUTTON_X)
	assert_true(g.combat.attackers.has(bear.id), "Done sends the Bears")


# ---------------------------------------------------------- Y: nothing --

func test_y_is_nothing_with_done_alone_on_the_bar() -> void:
	var g := _stand_at(Mtg.Step.MAIN1)
	screen._refresh()
	assert_false(screen._cancel_button.visible)
	assert_false(screen._skip_button.visible)
	var before: Array = [g.turn_number, g.priority_player, g.current_step()]
	await _pad(JOY_BUTTON_Y)
	assert_eq([g.turn_number, g.priority_player, g.current_step()], before, "the duel stands")
	assert_false(screen.is_paused(), "B opens the Pause window here, Y does not")


func test_y_does_not_press_the_end_of_duel_window() -> void:
	_stand_at(Mtg.Step.MAIN1)
	screen._death_counting = true
	await _pad(JOY_BUTTON_Y)
	assert_false(screen._death_count_hurried)
	await _pad(JOY_BUTTON_X)
	assert_true(screen._death_count_hurried, "X does, as Return")
	screen._death_counting = false


# ------------------------------------------- X: the prevention window --

## The computer's Bolt waits in the fifth edition's damage prevention window,
## and the human's Circle of Protection could still take it.
func _bolted_in_the_window() -> MtgGame:
	var g := _stand_at(Mtg.Step.MAIN1)
	g.rules.set_edition("fifth")
	_card("Circle of Protection: Red", 0, Mtg.Zone.BATTLEFIELD)
	_card("Plains", 0, Mtg.Zone.BATTLEFIELD)
	var bolt := _card("Lightning Bolt", 1, Mtg.Zone.HAND)
	g.players[1].mana_pool.add(Mtg.ManaColor.R, 1)
	screen._advancing = true
	g.priority_player = 1
	assert_eq(g.cast_spell(1, bolt, [TargetRef.player(0)]), "")
	for _i in 6:
		if g.awaiting_damage_prevention or g.stack.is_empty():
			break
		g.pass_priority(g.priority_player)
	screen._advancing = false
	assert_true(g.awaiting_damage_prevention, "control: the window is open")
	g.priority_player = 0
	screen._refresh()
	assert_true(g.awaiting_damage_prevention, "control: it waits for the player")
	return g


func test_x_leaves_a_damage_prevention_window_that_waits() -> void:
	var g := _bolted_in_the_window()
	var life := g.players[0].life
	await _pad(JOY_BUTTON_X)
	if g.awaiting_damage_prevention and g.priority_player == 1:
		g.pass_priority(1)   # the computer's own pass
	assert_false(g.awaiting_damage_prevention, "end damage prevention, as the Done button")
	assert_eq(g.players[0].life, life - 3, "and the Bolt's damage is dealt")
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "one pass, no standing order")


# --------------------------------------------------------- the hand, L3 --

func test_the_hand_folds_on_the_left_sticks_press_and_not_on_y() -> void:
	_stand_at(Mtg.Step.MAIN1)
	_card("Forest", 0, Mtg.Zone.HAND)
	screen._refresh()
	var hand := screen._hand_rows[1] as StackHand
	assert_not_null(hand, "control: the stacked hand")
	if hand == null:
		return
	var was: bool = hand._pile.collapsed
	await _pad(JOY_BUTTON_Y)
	assert_eq(hand._pile.collapsed, was, "Y is the second button now")
	await _pad(JOY_BUTTON_LEFT_STICK)
	assert_eq(hand._pile.collapsed, not was, "L3 folds it")
	await _pad(JOY_BUTTON_LEFT_STICK)
	assert_eq(hand._pile.collapsed, was, "and unfolds it")

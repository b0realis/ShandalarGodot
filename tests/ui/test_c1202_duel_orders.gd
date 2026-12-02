extends GutTest
## THE DUEL SCREEN'S STANDING ORDERS (campaign 2026-12-02, fixer "duel";
## findings duelui F1, F2, F4, F5, F6):
## - F1 an order given while the computer holds priority over its new spell
##   (Return or the pad's X cutting the reading pause short, a Run to
##   clicked then) has not seen that spell: the player still gets the
##   window to answer it;
## - F2 a Done that stops for the computer's spell leaves the reading
##   pause's own line on the bar, with no "Paused" flash over it;
## - F4 at a private hotseat Return with the hands folded is the Done
##   button's one pass, and no order waits for the hand to be shown;
## - F5 at an open hotseat one seat's Return does not pass the other seat's
##   answer to the spell it has just cast;
## - F6 Return with mana floating and an instant it pays for passes, as the
##   Done button and Space do; a Done that TRAVELS there still stops.

## Stands in for the computer: it only passes, and counts its turns to act.
class PassingSeat:
	extends RefCounted
	var acted := 0
	func act(game: MtgGame) -> String:
		acted += 1
		return game.pass_priority(1)

var screen: DuelScreen
var pilot: PassingSeat
var g: MtgGame
var _saved_stops: Variant


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null)
	screen = null
	pilot = null


func after_each() -> void:
	get_viewport().gui_release_focus()
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)


## A table on [param config], seat 0 holding priority in its own first main
## phase with nothing anywhere; a computer seat 1 is a [PassingSeat].
func _table(config: DuelConfig) -> void:
	config.pace = 1000.0   # the setup's own timer never fires in a test
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	get_viewport().gui_release_focus()
	if config.is_ai(1):
		pilot = PassingSeat.new()
		screen._ais[1] = pilot
	screen._ai_pending = true
	screen.stops.from_masks(PhaseStops.default_masks())
	g = screen.game
	g._probing = true
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	g._passes = 0
	g.stack.clear()
	for player in g.players:
		player.hand.clear()
		player.battlefield.clear()
		player.mana_pool.clear()
	g.recalculate()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._reset_pacing()


func _card(card_name: String, pid: int, zone: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = zone
	match zone:
		Mtg.Zone.HAND: g.players[pid].hand.append(inst)
		Mtg.Zone.BATTLEFIELD:
			g._put_on_battlefield(inst, pid)
			inst.summoning_sick = false
	return inst


func _press(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		get_viewport().push_input(key)
	await get_tree().process_frame


## The computer's Swords to Plowshares at the player's Bears on its own
## turn, behind the two-second reading pause; the player holds Counterspell
## with two Islands open (none when [param counter] is false).
func _their_swords(counter := true) -> Dictionary:
	var bear := _card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	if counter:
		_card("Island", 0, Mtg.Zone.BATTLEFIELD)
		_card("Island", 0, Mtg.Zone.BATTLEFIELD)
		_card("Counterspell", 0, Mtg.Zone.HAND)
	var swords := _card("Swords to Plowshares", 1, Mtg.Zone.HAND)
	g.active_player = 1
	g.priority_player = 1
	g.players[1].mana_pool.add(Mtg.ManaColor.W, 1)
	g.recalculate()
	screen.config.pace = 0.35
	screen._reset_pacing()
	assert_eq(g.cast_spell(1, swords, [TargetRef.card(bear)]), "")
	screen._ai_pending = false
	screen._refresh()
	assert_true(screen._ai_pending, "control: the computer's next act is armed")
	assert_gt(screen._ai_timer.time_left, 1.5, "control: behind the reading pause")
	return {"bear": bear, "swords": swords}


func _assert_the_window_is_held(board: Dictionary) -> void:
	assert_eq(pilot.acted, 1, "the computer passed after the hurried pause")
	assert_eq(g.priority_player, 0, "the player holds priority")
	assert_eq((board["swords"] as CardInstance).zone, Mtg.Zone.STACK,
		"the Swords wait for the Counterspell")
	assert_eq((board["bear"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "no order stands")


# ------------------------------------------------ F1: the order has not seen it --

func test_return_cutting_the_reading_pause_short_keeps_the_window() -> void:
	await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var board := _their_swords()
	await _press(KEY_ENTER)
	assert_eq(screen._opponent_action_wait(), 0.0, "the pause is over")
	await get_tree().create_timer(0.7).timeout
	_assert_the_window_is_held(board)


func test_the_pads_done_button_keeps_the_window_too() -> void:
	await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var board := _their_swords()
	for pressed in [true, false]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_X     # the pad's Done ([Controls] duel_done)
		pad.pressed = pressed
		get_viewport().push_input(pad)
	await get_tree().process_frame
	await get_tree().create_timer(0.7).timeout
	_assert_the_window_is_held(board)


func test_a_run_to_clicked_over_their_new_spell_stops_for_it() -> void:
	await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var board := _their_swords()
	# Run to the player's own next upkeep, ordered under the Swords.
	screen._order_run_to(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE,
		screen._phase_icon_slot(Mtg.Step.UPKEEP))
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE,
		"the run stops at once: the player has not held priority over the Swords")
	assert_true(screen._hurry_opponent_action(), "control: the pause is cut short (Space)")
	await get_tree().create_timer(0.7).timeout
	_assert_the_window_is_held(board)


func test_a_chain_the_player_held_priority_over_is_seen() -> void:
	await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	_card("Forest", 0, Mtg.Zone.BATTLEFIELD)
	var growth := _card("Giant Growth", 0, Mtg.Zone.HAND)
	var board := _their_swords(false)
	var swords: CardInstance = board["swords"]
	var item: StackItem = g.stack.back()
	assert_eq(screen._chain_seen_by(0).size(), 0,
		"the computer holds priority over its new spell: the player has seen none of it")
	assert_eq(g.pass_priority(1), "")
	screen._refresh()
	assert_eq(g.priority_player, 0, "control: the Giant Growth holds the window")
	assert_true(screen._chain_seen_by(0).has(item), "the player's own priority sees the whole chain")
	# The player answers with the Growth and passes: the computer holds
	# priority over both, and the Swords are still seen.
	g.players[0].mana_pool.add(Mtg.ManaColor.G, 1)
	assert_eq(g.cast_spell(0, growth, [TargetRef.card(board["bear"])]), "")
	screen._refresh()
	if g.priority_player == 0:
		assert_eq(g.pass_priority(0), "")
	assert_eq(g.priority_player, 1, "control: the computer holds priority over both")
	assert_eq(g.stack.size(), 2)
	var seen := screen._chain_seen_by(0)
	assert_true(seen.has(item), "the Swords were held priority over")
	assert_true(seen.has(g.stack.back()), "and so was the Growth, cast by the player")
	screen._order_done_advance()
	assert_true(screen._advance_seen.has(item), "a Done given now has seen them")
	screen._cancel_advance()
	assert_eq(swords.zone, Mtg.Zone.STACK)


# -------------------------------------------- F2: the reading pause's own line --

func test_a_done_that_stops_for_their_spell_leaves_its_line_on_the_bar() -> void:
	await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var bear := _card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	_card("Island", 0, Mtg.Zone.BATTLEFIELD)
	_card("Island", 0, Mtg.Zone.BATTLEFIELD)
	_card("Counterspell", 0, Mtg.Zone.HAND)
	var swords := _card("Swords to Plowshares", 1, Mtg.Zone.HAND)
	g.active_player = 1
	g.priority_player = 1
	g.players[1].mana_pool.add(Mtg.ManaColor.W, 1)
	g.recalculate()
	screen.config.pace = 0.35
	screen._reset_pacing()
	# A Done given on the player's own turn and since travelled here.
	screen._advance_mode = DuelScreen.Advance.DONE
	screen._advance_from = [PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, 0]
	screen._advance_moved = true
	screen._advance_seen = []
	assert_eq(g.cast_spell(1, swords, [TargetRef.card(bear)]), "")
	screen._ai_pending = false
	screen._refresh()
	await get_tree().process_frame
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "control: the order stopped for it")
	assert_string_contains(screen._prompt_label.text, "Swords to Plowshares",
		"the bar names the computer's spell through its reading pause")
	assert_false(screen._prompt_label.text.begins_with("Paused"), screen._prompt_label.text)
	await get_tree().create_timer(1.0).timeout
	screen._refresh()
	assert_string_contains(screen._prompt_label.text, "Swords to Plowshares", "and a second later")


# ---------------------------------------------- F4: Return with the hands folded --

func test_return_with_the_hands_folded_is_the_done_buttons_pass() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = true
	await _table(config)
	g.turn_number = maxi(g.turn_number, 1)
	screen._refresh()
	assert_false(screen._hotseat_revealed, "control: the hands are folded")
	screen._on_pass_turn()     # Return
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "no order is left standing")
	var after := g.current_step()
	assert_ne(after, Mtg.Step.MAIN1, "the main phase was passed, as the Done button passes it")
	screen._toggle_hotseat_hand(screen._hotseat_seat)   # Show hand
	await get_tree().process_frame
	assert_eq(g.current_step(), after, "showing the hand fires nothing")


func test_a_run_to_given_with_the_hands_folded_is_not_kept() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = true
	await _table(config)
	g.turn_number = maxi(g.turn_number, 1)
	screen._refresh()
	assert_false(screen._hotseat_revealed)
	screen._order_run_to(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE,
		screen._phase_icon_slot(Mtg.Step.MAIN2))
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "the order is not kept unseen")
	screen._toggle_hotseat_hand(0)
	await get_tree().process_frame
	assert_eq(g.current_step(), Mtg.Step.MAIN1, "the main phase the hand was shown in stays")
	assert_eq(g.priority_player, 0)


# --------------------------------------------------- F5: the other human's answer --

func test_one_seats_return_leaves_the_other_seat_its_answer() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = false
	await _table(config)
	assert_false(config.private_hotseat(), "control: an open hotseat")
	var bears := _card("Grizzly Bears", 1, Mtg.Zone.BATTLEFIELD)
	_card("Forest", 1, Mtg.Zone.BATTLEFIELD)
	var growth := _card("Giant Growth", 1, Mtg.Zone.HAND)
	var bolt := _card("Lightning Bolt", 0, Mtg.Zone.HAND)
	g.players[0].mana_pool.add(Mtg.ManaColor.R, 1)
	g.recalculate()
	assert_eq(g.cast_spell(0, bolt, [TargetRef.card(bears)]), "")
	screen._refresh()
	assert_eq(g.priority_player, 0, "control: seat 0 holds priority over its Bolt")
	assert_true(screen._could_respond(1), "control: seat 1 could answer with Giant Growth")
	screen._on_pass_turn()      # seat 0's Return
	await get_tree().process_frame
	assert_eq(g.priority_player, 1, "seat 1 holds priority")
	assert_eq(bolt.zone, Mtg.Zone.STACK, "the Bolt waits for seat 1's answer")
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(growth.zone, Mtg.Zone.HAND)
	# Seat 1's own Return passes it, as Done over a seen spell does.
	screen._on_pass_turn()
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD, "seat 1 let it resolve")


func test_with_nothing_to_answer_the_order_walks_on() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = false
	await _table(config)
	var bears := _card("Grizzly Bears", 1, Mtg.Zone.BATTLEFIELD)
	var bolt := _card("Lightning Bolt", 0, Mtg.Zone.HAND)
	g.players[0].mana_pool.add(Mtg.ManaColor.R, 1)
	g.recalculate()
	assert_eq(g.cast_spell(0, bolt, [TargetRef.card(bears)]), "")
	screen._refresh()
	assert_false(screen._could_respond(1), "control: seat 1 holds nothing")
	screen._on_pass_turn()
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD, "the Bolt resolved without a stop")
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


# ------------------------------------------------- F6: Return with mana floating --

func test_return_with_mana_floating_and_an_instant_passes() -> void:
	await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	_card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	_card("Giant Growth", 0, Mtg.Zone.HAND)
	g.players[0].mana_pool.add(Mtg.ManaColor.G, 1)   # a Forest tapped by hand
	screen._refresh()
	assert_true(screen._has_affordable_fast_effect(0), "control: the floating G pays Giant Growth")
	assert_eq(g.priority_player, 0)
	await _press(KEY_ENTER)
	assert_eq(g.priority_player, 1, "Return passed, as the Done button would")


func test_a_done_that_travels_into_it_still_stops_there() -> void:
	await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	_card("Grizzly Bears", 0, Mtg.Zone.BATTLEFIELD)
	_card("Giant Growth", 0, Mtg.Zone.HAND)
	g.players[0].mana_pool.add(Mtg.ManaColor.G, 1)
	screen.stops.clear_all()
	screen._advance_mode = DuelScreen.Advance.DONE
	screen._advance_from = [PhaseStops.Half.OPPONENTS, PhaseStops.Bar.PHASE, 0]
	screen._advance_moved = true
	assert_eq(screen._advance_stop_reason(), "a fast effect is available",
		"manual p.112's third condition, where the order arrives")
	screen._advance_moved = false
	assert_eq(screen._advance_stop_reason(), "",
		"and not where it was given: Done pressed there is the pass out of it")
	screen._cancel_advance()

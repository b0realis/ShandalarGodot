extends GutTest
## ISSUE #19 (2026-12-02): *"sometimes I'm given the option to respond to
## spells with Mana Drain and other times I am not even when I had the
## appropriate mana available."* Two roads past the window, both closed:
##
## 1. A DONE ORDER (the Done button, Return — how a turn is usually ended)
##    stood through the computer's whole turn and stopped for its spells
##    only when mana was already FLOATING; with no order, or a Run to, the
##    same spell held the window. Done and Go to now stop for an
##    opponent's new chain item the player could answer
##    ([method DuelScreen._advance_stop_reason]), and leave no rest mark.
## 2. LANDS MARKED `Don't auto tap` were left out of the response test,
##    though the player may still tap them by hand
##    ([method DuelScreen._payable_by_hand]).

var screen: DuelScreen
var _saved_stops: Variant = null
var _next_id := 952000


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]   # seat 1 is the computer
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()


func after_each() -> void:
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)


# ---------------------------------------------------------------- fixture --

func _window(active: int, step: int) -> MtgGame:
	var g: MtgGame = screen.game
	g._probing = true
	g.active_player = active
	g._enter_step(Mtg.STEP_ORDER.find(step))
	g.awaiting_attackers = false
	g.awaiting_blockers = false
	g.priority_player = active
	g._passes = 0
	g.stack.clear()
	for p in g.players:
		p.battlefield.clear()
		p.hand.clear()
		p.mana_pool.clear()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._ai_pending = true    # the computer's beat waits on the test
	return g


func _summon(card_name: String, seat: int) -> CardInstance:
	var g: MtgGame = screen.game
	var data := CardRegistry.get_card(card_name)
	assert_not_null(data, "%s is in the pool" % card_name)
	var inst := CardInstance.new(data, _next_id, seat)
	_next_id += 1
	g._probing = true
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, seat)
	inst.summoning_sick = false
	g.recalculate()
	g._probing = false
	return inst


func _hold(card_name: String, seat := 0) -> CardInstance:
	var g: MtgGame = screen.game
	var data := CardRegistry.get_card(card_name)
	assert_not_null(data, "%s is in the pool" % card_name)
	var inst := CardInstance.new(data, _next_id, seat)
	_next_id += 1
	inst.zone = Mtg.Zone.HAND
	g._instances[inst.id] = inst
	g.players[seat].hand.append(inst)
	return inst


## The computer's first main phase: seat 0 holds Mana Drain with two Islands
## open (unless [param drain] is false), the computer casts Grizzly Bears
## and passes, and seat 0 holds priority with the Bears on the chain.
func _computer_casts_bears(drain := true) -> MtgGame:
	var g := _window(1, Mtg.Step.MAIN1)
	_summon("Island", 0)
	_summon("Island", 0)
	if drain:
		_hold("Mana Drain", 0)
	var f1 := _summon("Forest", 1)
	var f2 := _summon("Forest", 1)
	var bears := _hold("Grizzly Bears", 1)
	g.priority_player = 1
	assert_eq(g.tap_for_mana(1, f1, 0), "")
	assert_eq(g.tap_for_mana(1, f2, 0), "")
	assert_eq(g.cast_spell(1, bears), "")
	assert_eq(g.pass_priority(1), "")
	assert_eq(g.priority_player, 0, "seat 0 holds priority over the Bears")
	return g


## A standing order of [param kind] given on seat 0's own turn and since
## travelled here, the chain it saw then being empty.
func _order_from_my_turn(kind: int) -> void:
	screen._advance_mode = kind
	screen._advance_from = [PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, 0]
	screen._advance_moved = true
	screen._advance_seen = []


# ============================================================ 1. the order --

func test_the_window_without_an_order_was_always_there() -> void:
	_computer_casts_bears()
	assert_false(screen._has_affordable_fast_effect(0), "nothing is floating")
	assert_true(screen._could_respond(0))
	assert_false(screen._auto_pass_applies(), "no order: the duel waits for Mana Drain")


func test_a_done_order_stops_for_a_spell_mana_drain_can_answer() -> void:
	_computer_casts_bears()
	_order_from_my_turn(DuelScreen.Advance.DONE)
	assert_string_contains(screen._advance_stop_reason(), "Grizzly Bears",
		"the Done that ended the turn stops for the Bears")
	screen._cancel_advance()


func test_go_to_next_phase_stops_for_it_too() -> void:
	_computer_casts_bears()
	_order_from_my_turn(DuelScreen.Advance.NEXT_PHASE)
	assert_string_contains(screen._advance_stop_reason(), "Grizzly Bears")
	screen._cancel_advance()


func test_the_drive_leaves_the_bears_on_the_chain_and_no_rest_mark() -> void:
	var g := _computer_casts_bears()
	_order_from_my_turn(DuelScreen.Advance.DONE)
	screen._ai_pending = false
	screen._drive_advance()
	assert_eq(g.stack.size(), 1, "the Bears wait for an answer")
	assert_eq(g.priority_player, 0)
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "the order is spent")
	assert_eq(screen._rested_at, [],
		"once the chain is empty the computer's main phase runs itself again")


func test_a_done_order_walks_past_a_spell_nothing_answers() -> void:
	var g := _computer_casts_bears(false)
	_order_from_my_turn(DuelScreen.Advance.DONE)
	assert_eq(screen._advance_stop_reason(), "", "an empty hand permits no response")
	screen._ai_pending = false
	screen._drive_advance()
	assert_eq(g.stack.size(), 0, "the Bears resolved without a stop")
	screen._cancel_advance()


func test_a_spell_already_on_the_chain_when_done_was_pressed_is_passed() -> void:
	var g := _computer_casts_bears()
	_order_from_my_turn(DuelScreen.Advance.DONE)
	screen._advance_seen = g.stack.duplicate()
	assert_eq(screen._advance_stop_reason(), "",
		"Done pressed over the Bears is the pass out of the window")
	screen._cancel_advance()


func test_a_stop_arrival_after_an_answer_stop_still_rests() -> void:
	var g := _computer_casts_bears()
	_order_from_my_turn(DuelScreen.Advance.DONE)
	assert_ne(screen._advance_stop_reason(), "")
	assert_true(screen._answer_stop)
	g.stack.clear()
	var here: Array = screen._phase_key()
	screen.stops.set_marked(here[0], here[1], here[2], true)
	assert_eq(screen._advance_stop_reason(), "Stop")
	assert_false(screen._answer_stop, "a Stop is an arrival: the rest mark is kept")
	screen.stops.clear_all()
	screen._cancel_advance()


# ========================================================= 2. marked lands --

func test_islands_marked_dont_auto_tap_still_answer() -> void:
	var g := _computer_casts_bears()
	var drain: CardInstance = g.players[0].hand[0]
	for inst in g.players[0].battlefield:
		screen._no_auto_tap[inst.id] = true
	screen._verdicts.clear()
	assert_true(screen._could_respond(0), "a marked land may still be tapped by hand")
	assert_false(screen._auto_pass_applies(), "so the window holds")
	assert_false(screen._payable_now(0, drain),
		"the auto-cast's own promise still leaves the marked lands out")
	_order_from_my_turn(DuelScreen.Advance.DONE)
	assert_ne(screen._advance_stop_reason(), "", "and a Done stops for it too")
	screen._cancel_advance()
	screen._no_auto_tap.clear()


func test_marks_change_nothing_when_no_land_is_open() -> void:
	var g := _computer_casts_bears()
	for inst in g.players[0].battlefield:
		inst.tapped = true
		screen._no_auto_tap[inst.id] = true
	screen._verdicts.clear()
	assert_false(screen._could_respond(0), "tapped Islands answer nothing")
	assert_true(screen._auto_pass_applies())
	screen._no_auto_tap.clear()

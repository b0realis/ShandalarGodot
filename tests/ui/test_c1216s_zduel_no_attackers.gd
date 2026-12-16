extends GutTest
## BEGIN WITH NOTHING ABLE TO ATTACK DECLARES THE EMPTY ATTACK (the
## smoothness campaign of 2026-12-16, sduel-5). The default Stop on your own
## combat asks `Begin Combat or skip?`; Begin with no creature that could
## attack (none yet, only summoning-sick ones, Walls, all tapped, a
## Festival) still went on to `Combat phase: Choose attackers.` and waited
## for a Done over an empty lineup — a press with no decision, the one the
## defending side has not paid since w5-9 (`No creature can block.`). Now
## the empty attack declares itself and the bar says `No creature can
## attack.` — at a table against the computer and at a hotseat alike
## (a LAN seat: tests/ui/test_c1216s_zduel_no_attackers_lan.gd). A creature
## that could attack, or must, and a Stop on the Combat Bar's attackers
## icon still ask, as before.

var screen: DuelScreen
var _saved_stops: Variant = null
var _next_id := 961000


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null


func after_each() -> void:
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)
	ThinkGate.join()
	ThinkGate.drop()


func _open(hotseat := false) -> MtgGame:
	var config := DuelConfig.hotseat_default()
	if not hotseat:
		config.pilots = [null, AiProfile.wizard()]   # seat 1 is the computer
	config.pace = 1000.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	var g := screen.game
	g._probing = true
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.COMBAT_BEGIN))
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
	# The default Stop on your own combat: the bar asks Begin or skip.
	screen.stops.set_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE,
		screen._phase_icon_slot(Mtg.Step.COMBAT_BEGIN), true)
	screen.mode = DuelScreen.Mode.NORMAL
	screen._ai_pending = true    # the computer's beat waits on the test
	return g


func _summon(card_name: String, seat: int, sick := false) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), _next_id, seat)
	_next_id += 1
	g._probing = true
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, seat)
	inst.summoning_sick = sick
	g.recalculate()
	g._probing = false
	return inst


## The bar offers Begin; Begin is pressed (Done, Space, Return, a pad's A),
## and the other seat passes too — the computer acting as its timer would,
## a hotseat's other player by hand — until the duel has left the
## beginning of combat.
func _begin() -> void:
	screen._refresh()
	assert_eq(screen._pass_button.text, "Begin", "control: the bar offers Begin")
	screen._on_done()
	var g := screen.game
	for _i in 6:
		if g.current_step() != Mtg.Step.COMBAT_BEGIN or g.game_over:
			break
		var acting := screen._ai_seat_to_act()
		if acting != -1:
			screen._ais[acting].act(g)
		else:
			g.pass_priority(g.priority_player)
		screen._refresh()
	assert_ne(g.current_step(), Mtg.Step.COMBAT_BEGIN, "control: Begin went on")


func test_begin_with_nothing_to_attack_declares_none() -> void:
	var g := await _open()
	_summon("Forest", 0)
	_summon("Grizzly Bears", 0, true)    # summoning sick
	_summon("Wall of Stone", 0)          # a Wall
	var tapped := _summon("Hill Giant", 0)
	tapped.tapped = true
	_summon("Grizzly Bears", 1)
	_begin()
	assert_false(g.awaiting_attackers, "the empty attack was declared for the player")
	assert_true(g.combat.attackers.is_empty(), "nobody attacks")
	assert_ne(screen.mode, DuelScreen.Mode.ATTACKERS, "no lineup is asked for")
	assert_eq(screen._prompt_label.text, DuelScreen.NO_ATTACKERS_NOTE)
	assert_eq(DuelScreen.NO_ATTACKERS_NOTE, "No creature can attack.")
	assert_gt(screen._flash_until_ms, Time.get_ticks_msec(), "said for a moment, as a notice")


func test_an_empty_board_declares_none() -> void:
	var g := await _open()
	_summon("Forest", 0)
	_begin()
	assert_false(g.awaiting_attackers)
	assert_ne(screen.mode, DuelScreen.Mode.ATTACKERS)


func test_a_creature_that_can_attack_still_asks() -> void:
	var g := await _open()
	_summon("Grizzly Bears", 0)
	_begin()
	assert_true(g.awaiting_attackers, "a real choice is the player's")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)
	assert_eq(screen._prompt_label.text, "Combat phase: Choose attackers.")


func test_a_creature_that_must_attack_still_asks() -> void:
	var g := await _open()
	_summon("Juggernaut", 0)
	_begin()
	assert_true(g.awaiting_attackers, "a forced attacker is a legal one: the player adds it")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)


func test_a_stop_on_the_attackers_icon_still_asks() -> void:
	var g := await _open()
	screen.stops.set_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.COMBAT,
		CombatBar.Slot.DECLARE_ATTACKERS, true)
	_summon("Forest", 0)
	_begin()
	assert_true(g.awaiting_attackers, "a Stop means it cannot pass automatically")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)


func test_at_a_hotseat_too() -> void:
	var g := await _open(true)
	_summon("Forest", 0)
	_summon("Grizzly Bears", 0, true)
	_begin()
	assert_false(g.awaiting_attackers, "the hotseat's active seat is asked nothing either")
	assert_ne(screen.mode, DuelScreen.Mode.ATTACKERS)


func test_the_skip_declares_its_own_empty_attack_and_says_nothing() -> void:
	# Skip pressed — and the Stop-off combat that skips itself — walk the
	# whole combat in one frame and declare the empty attack themselves, as
	# before: no `No creature can attack.` over the second main phase.
	var g := await _open()
	_summon("Forest", 0)
	screen._refresh()
	assert_true(screen._skip_button == null or screen._skip_button.visible, "control: Skip is offered")
	screen._order_skip_combat()
	assert_eq(g.current_step(), Mtg.Step.MAIN2, "the combat is left out")
	assert_ne(screen._prompt_label.text, DuelScreen.NO_ATTACKERS_NOTE)


func test_a_combat_with_no_stop_skips_itself_and_says_nothing() -> void:
	var g := await _open()
	screen.stops.clear_all()
	_summon("Forest", 0)
	screen._refresh()
	assert_eq(g.current_step(), Mtg.Step.MAIN2, "the combat went by itself, as before")
	assert_ne(screen._prompt_label.text, DuelScreen.NO_ATTACKERS_NOTE)

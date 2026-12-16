extends GameTest
## BEGIN WITH NOTHING ABLE TO ATTACK, AT A LAN SEAT (the smoothness campaign
## of 2026-12-16, sduel-5; the local table and the hotseat:
## tests/ui/test_c1216s_zduel_no_attackers.gd). The seat's screen reads the
## referee's legal attackers; with none it sends the empty attack ONCE, says
## `No creature can attack.`, and stands as it is — not in the lineup's
## mode — until the referee answers. A creature that could attack is the
## seat's to declare, as before.

var referee: SgPracticeMatch
var revision := 1
var sent: Array = []


func after_each() -> void:
	referee = null
	sent.clear()
	g = null
	await get_tree().process_frame


func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Attack table", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _act(action: Dictionary, view: SgDuelView, seat: int) -> void:
	sent.append(action.duplicate(true))
	var error := referee.act(seat, action)
	if not error.is_empty():
		view.show_notice(error)
	else:
		revision += 1
	view.present.call_deferred(_room(seat), true, false)


## Seat 0's own declare-attackers step at the referee, and seat 0's screen
## on it (the default Stops: none on the Combat Bar).
func _net_screen() -> SgDuelView:
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_true(g.awaiting_attackers, "control: the referee waits for seat 0's attackers")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PhaseStops.default_masks())
	viewport.add_child(view)
	view.action_requested.connect(_act.bind(view, 0))
	view.present(_room(0), true, false)
	return view


func _attacks_sent() -> int:
	var n := 0
	for action in sent:
		if String(action.get("op", "")) == "attack_bands":
			n += 1
	return n


func test_nothing_able_to_attack_sends_the_empty_attack_once() -> void:
	put_battlefield(0, "Forest")
	put_battlefield(0, "Grizzly Bears", true)   # summoning sick
	put_battlefield(1, "Grizzly Bears")
	var view := _net_screen()
	var asked := false
	for i in 8:
		asked = asked or view.mode == DuelScreen.Mode.ATTACKERS \
			or view._prompt_label.text == "Combat phase: Choose attackers."
		await get_tree().process_frame
	assert_false(asked, "the lineup was never asked for")
	assert_eq(view._prompt_label.text, DuelScreen.NO_ATTACKERS_NOTE, "the bar says why")
	assert_eq(_attacks_sent(), 1, "the empty attack, sent once")
	assert_false(g.awaiting_attackers, "the referee took it")
	assert_true(g.combat.attackers.is_empty(), "nobody attacks")


func test_a_creature_able_to_attack_is_the_seats_to_declare() -> void:
	put_battlefield(0, "Grizzly Bears")
	var view := _net_screen()
	for i in 4:
		await get_tree().process_frame
	assert_eq(_attacks_sent(), 0, "nothing sent for the seat")
	assert_true(g.awaiting_attackers)
	assert_eq(view.mode, DuelScreen.Mode.ATTACKERS, "the lineup is asked for, as before")

extends GameTest
## THE PHASE-OUT LOOK-BACK (CR 603.10a; campaign 2026-12-10, freplace R1 —
## the ROADMAP row "Phase-out look-back is per permanent", lifted).
##
## "Whenever a permanent phases out" looks back in time: the abilities that
## hear one phasing event's phase-outs are the ones that existed IMMEDIATELY
## BEFORE it. So in one simultaneous phasing event
## ([method MtgGame.phase_simultaneously]):
## - two permanents that phase out together hear each other;
## - one that phases IN in the same event hears none of the phase-outs (it
##   was not on the battlefield before);
## - one that stays hears them all (as before);
## - one that a state-based action takes between the phasing and the events
##   (it lost an anthem that phased out) still hears them, with the
##   abilities it had.
## Nothing in the pool listens for ANOTHER permanent phasing out, so the
## listeners here are test-only; Teferi's Imp and Ertai's Familiar, which
## hear only themselves, are pinned unchanged.

## [listener name, phased name] for every phase-out heard.
var heard: Array = []


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardRegistry.ensure_loaded()
	super.before_each()
	heard = []
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled("pack-8", false)


func _listener_data(card_name: String, toughness := 2) -> CardData:
	var c := CardData.new(card_name, "{1}{U}", Mtg.CardType.CREATURE).pt(1, toughness)
	c.triggered(TriggeredAbility.new(Mtg.EventType.PHASED_OUT,
		func(_game: MtgGame, source: CardInstance, event: GameEvent) -> void:
			var gone: CardInstance = event.data.get("instance")
			heard.append([source.data.card_name, gone.data.card_name]),
		"Whenever another permanent phases out, note it.",
		func(_game: MtgGame, source: CardInstance, event: GameEvent) -> bool:
			return event.data.get("instance") != source))
	return c


func _listener(pid: int, card_name: String) -> CardInstance:
	return put_synthetic(pid, _listener_data(card_name))


func _bear(pid: int, card_name: String) -> CardInstance:
	return put_synthetic(pid, CardData.new(card_name, "{1}{G}", Mtg.CardType.CREATURE).pt(2, 2))


func _batch_empty() -> bool:
	var batch: Variant = g.get("_phase_out_batch")
	return batch is Dictionary and (batch as Dictionary).is_empty()


func _heard_by(card_name: String) -> Array:
	var out: Array = []
	for row in heard:
		if row[0] == card_name:
			out.append(row[1])
	out.sort()
	return out


func test_two_that_phase_out_together_hear_each_other() -> void:
	var left := _listener(0, "Left Ear")
	var right := _listener(1, "Right Ear")
	var bear := _bear(0, "Plain Bear")
	g.phase_simultaneously([left, right, bear], [])
	assert_true(left.phased_out and right.phased_out and bear.phased_out)
	resolve_stack()
	assert_eq(_heard_by("Left Ear"), ["Plain Bear", "Right Ear"],
		"it was on the battlefield before the event: it hears both (CR 603.10a)")
	assert_eq(_heard_by("Right Ear"), ["Left Ear", "Plain Bear"], "and so does the other seat's")


func test_one_that_phases_in_in_the_same_event_hears_none() -> void:
	var back := _listener(0, "Returning Ear")
	assert_true(g.phase_out(back))
	resolve_stack()
	heard = []
	var bear := _bear(0, "Plain Bear")
	var done := g.phase_simultaneously([bear], [back])
	assert_eq((done["in"] as Array).size(), 1)
	assert_false(back.phased_out)
	assert_true(bear.phased_out)
	resolve_stack()
	assert_eq(_heard_by("Returning Ear"), [], "it was not there before the event")


func test_one_that_stays_hears_every_phase_out() -> void:
	_listener(0, "Staying Ear")
	var bear := _bear(0, "Plain Bear")
	var other := _bear(1, "Their Bear")
	var back := _bear(1, "Back Bear")
	assert_true(g.phase_out(back))
	resolve_stack()
	heard = []
	g.phase_simultaneously([bear, other], [back])
	resolve_stack()
	assert_eq(_heard_by("Staying Ear"), ["Plain Bear", "Their Bear"])


## The anthem phases out, the 1/0 it held up dies in the state-based check
## that comes before the events — and it still hears the anthem go: it was
## there, with that ability, immediately before the event.
func test_one_a_state_based_action_took_still_hears_it() -> void:
	var anthem := put_battlefield(0, "Crusade")   # white creatures get +1/+1
	var frail := put_synthetic(0, _listener_data("Frail Ear", 0).with_colors(Mtg.ManaColor.W))
	assert_eq(frail.cur_toughness, 1)
	g.phase_simultaneously([anthem], [])
	assert_eq(frail.zone, Mtg.Zone.GRAVEYARD, "0 toughness without the anthem")
	resolve_stack()
	assert_eq(_heard_by("Frail Ear"), ["Crusade"], "looked back: it heard the anthem phase out")


func test_the_look_back_is_gone_once_the_events_are_out() -> void:
	var left := _listener(0, "Left Ear")
	var mark := g.make_mark()
	g.phase_simultaneously([left, _bear(0, "Plain Bear")], [])
	assert_true(_batch_empty(), "nothing stays live after the event")
	assert_eq(g.stack.size(), 1, "the one trigger, heard by the departed listener")
	g.unmake_to(mark)
	g.end_search()
	assert_false(left.phased_out)
	assert_true(g.stack.is_empty())
	assert_true(_batch_empty())


# --------------------------------------------- the self-listeners, unchanged --

func test_teferis_imp_and_ertais_familiar_hear_only_themselves() -> void:
	var imps := [put_battlefield(0, "Teferi's Imp"), put_battlefield(0, "Teferi's Imp")]
	var familiar := put_battlefield(0, "Ertai's Familiar")
	for n in 4:
		give_hand(0, "Grizzly Bears")
	var library := g.players[0].library.size()
	g.phase_simultaneously([imps[0], imps[1], familiar], [])
	resolve_stack()
	assert_eq(g.players[0].hand.size(), 2, "each Imp discards once, for its own phase-out")
	assert_eq(g.players[0].library.size(), library - 3, "the Familiar mills three, once")

extends GameTest
## A SHIELD'S RIDER ONCE PER EVENT (CR 615.5; campaign 2026-12-10, freplace
## R3 — the ROADMAP row "A shield's rider runs per packet", lifted).
##
## *"Some prevention effects also include an additional effect, which may
## refer to the amount of damage that was prevented. The prevention takes
## place at the time the original event would have happened; the rest of
## the effect takes place immediately afterward."* Shadowbane's "you gain
## that much life" is ONE additional effect after the whole prevented
## event, so a Pestilence against a player and their creatures gains the
## full amount once — not one gain per damage packet, as it did. The rider
## is queued per (shield, event) and run as the event ends: the end of a
## stack object's resolution, of a simultaneous bracket, of a lone damage
## event, and of the 1997 damage prevention step's landing.

var calls: Array = []


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardRegistry.ensure_loaded()
	super()
	calls = []
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled("pack-8", false)


class Namer extends DecisionAgent:
	var pick := ""
	var window := false
	func wants_damage_prevention_window() -> bool:
		return window
	func answer_card(_g: MtgGame, _p: int, candidates: Array[CardInstance],
			_prompt: String) -> CardInstance:
		for c in candidates:
			if c.data.card_name == pick:
				return c
		return null if candidates.is_empty() else candidates[0]


func _riders_empty() -> bool:
	var riders: Variant = g.get("_shield_riders")
	return riders is Array and (riders as Array).is_empty()


func _gain_lines(pid: int) -> Array:
	var out: Array = []
	var head := "%s gains " % g.players[pid].player_name
	for line in g.log_lines:
		if line.begins_with(head):
			out.append(line)
	return out


func _pestilence_pending(pest: CardInstance) -> void:
	add_mana(0, Mtg.ManaColor.B)
	assert_ok(g.activate_ability(0, pest, 0))


func _shadowbane(pid: int) -> void:
	var bane := give_hand(pid, "Shadowbane")
	add_mana(pid, Mtg.ManaColor.W)
	add_mana(pid, Mtg.ManaColor.C, 1)
	assert_ok(g.cast_spell(pid, bane, []))


func test_shadowbane_pays_one_pestilence_back_once_with_the_whole_amount() -> void:
	var p1 := Namer.new()
	p1.pick = "Pestilence"
	g.set_agent(1, p1)
	var pest := put_battlefield(0, "Pestilence")
	put_battlefield(0, "Hill Giant")
	var bears := [put_battlefield(1, "Grizzly Bears"), put_battlefield(1, "Grizzly Bears")]
	_pestilence_pending(pest)
	assert_ok(g.pass_priority(0))
	_shadowbane(1)
	var before := _gain_lines(1).size()
	resolve_stack()
	assert_eq(g.players[1].life, 23, "the player and two creatures: 3 black damage prevented")
	for bear in bears:
		assert_eq(bear.damage, 0)
	var gains := _gain_lines(1).slice(before)
	assert_eq(gains.size(), 1, "ONE life gain for the one event (CR 615.5): %s" % [gains])
	if gains.size() == 1:
		assert_true(String(gains[0]).contains("gains 3 life"), String(gains[0]))


## The engine half, with a counting rider: one shield over a player and a
## creature, one simultaneous event outside any resolution — the rider runs
## once, after the event, with the total; the next event finds the shield
## spent.
func test_the_rider_runs_once_after_a_bracket_with_the_total() -> void:
	var source := put_battlefield(0, "Hill Giant")
	var bear := put_battlefield(1, "Grizzly Bears")
	g.shield_next_damage(1, "Test Shield", source, [TargetRef.player(1), bear], -1,
		func(_game: MtgGame, packet: DamagePacket, amount: int) -> void:
			calls.append([packet.source.data.card_name, amount, g.players[1].life, bear.damage]))
	g.begin_simultaneous()
	g.deal_damage(source, TargetRef.player(1), 2)
	g.deal_damage(source, TargetRef.card(bear), 1)
	assert_eq(calls, [], "nothing runs while the event is still being dealt")
	g.end_simultaneous()
	assert_eq(calls, [["Hill Giant", 3, 20, 0]], "once, with the event's whole 3")
	g.deal_damage(source, TargetRef.player(1), 2)
	assert_eq(calls.size(), 1, "a one-shot shield: the next event is not prevented")
	assert_eq(g.players[1].life, 18)


func test_a_lone_damage_event_runs_its_rider_at_once() -> void:
	var source := put_battlefield(0, "Hill Giant")
	g.shield_next_damage(1, "Test Shield", source, [TargetRef.player(1)], -1,
		func(_game: MtgGame, _packet: DamagePacket, amount: int) -> void:
			calls.append(amount))
	g.deal_damage(source, TargetRef.player(1), 4)
	assert_eq(calls, [4])
	assert_true(_riders_empty())


func test_the_queue_round_trips_under_the_journal() -> void:
	var source := put_battlefield(0, "Hill Giant")
	var bear := put_battlefield(1, "Grizzly Bears")
	g.shield_next_damage(1, "Test Shield", source, [TargetRef.player(1), bear], -1,
		func(game: MtgGame, _packet: DamagePacket, amount: int) -> void:
			game.adjust_life(1, amount))
	var mark := g.make_mark()
	g.begin_simultaneous()
	g.deal_damage(source, TargetRef.player(1), 2)
	g.deal_damage(source, TargetRef.card(bear), 1)
	g.end_simultaneous()
	assert_eq(g.players[1].life, 23)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(g.players[1].life, 20)
	assert_true(_riders_empty())
	assert_eq(g.damage_effects.size(), 1, "the shield is back, unspent")


## The 1997 damage prevention step: a Pestilence's damage waits, Shadowbane
## is cast in the step, and the waiting packets land as one event — one
## gain of the whole amount, before the regeneration step.
func test_1997_window_shadowbane_pays_the_landing_back_once() -> void:
	g.rules.damage_prevention_window = true
	var p1 := Namer.new()
	p1.pick = "Pestilence"
	p1.window = true
	g.set_agent(1, p1)
	var pest := put_battlefield(0, "Pestilence")
	put_battlefield(0, "Hill Giant")
	put_battlefield(1, "Grizzly Bears")
	put_battlefield(1, "Grizzly Bears")
	var bane := give_hand(1, "Shadowbane")   # in hand: the step is worth opening
	_pestilence_pending(pest)
	resolve_stack()
	assert_true(g.awaiting_damage_prevention, "the 1997 damage prevention step is open")
	assert_eq(g.players[1].life, 20, "the damage waits")
	if g.priority_player != 1:
		assert_ok(g.pass_priority(g.priority_player))
	var before := _gain_lines(1).size()
	add_mana(1, Mtg.ManaColor.W)
	add_mana(1, Mtg.ManaColor.C, 1)
	assert_ok(g.cast_spell(1, bane, []))
	var guard := 0
	while (g.awaiting_damage_prevention or g.awaiting_regeneration or not g.stack.is_empty()) \
			and guard < 20:
		if g.stack.is_empty():
			assert_ok(g.end_damage_prevention(g.priority_player))
		else:
			assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_eq(g.players[1].life, 23)
	var gains := _gain_lines(1).slice(before)
	assert_eq(gains.size(), 1, "one gain as the packets land: %s" % [gains])

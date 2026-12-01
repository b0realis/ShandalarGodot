extends GameTest
## Campaign 2026-12-01, fixer "rules" — the card findings:
##  F1 a face-down (Illusionary Mask) creature has no name and no
##     supertypes (CR 708.2): Karakas, Willow Satyr, Arena of the Ancients
##     and Rohgahh of Kher Keep see a 2/2 with nothing on it;
##  F2 Rasputin Dreamweaver's seven-counter cap belongs to the counters:
##     a Tawnos's Coffin release cannot put him past seven;
##  F3 a Rasputin that ENTERED tapped did not start the next turn untapped;
##  F5 a stolen permanent's own dies / leaves trigger serves the player who
##     controlled it as it left (CR 603.3a, 608.2h), not its owner;
##  F6 Veteran Bodyguard takes ALL damage unblocked creatures would deal,
##     not only combat damage — Kjeldoran Royal Guard stays combat-only;
##  ai-2 Demonic Consultation's name hint never names a card whose finding
##     would likely deck the caster (a 1-of in a deep library).

const MORE := preload("res://cards/sets/ice/_more.gd")


## Pays and says yes to everything; picks named cards.
class Yes extends DecisionAgent:
	var asked: Array = []
	func answer_yes_no(_game: MtgGame, pid: int, prompt: String, _hint: bool) -> bool:
		asked.append([pid, prompt])
		return true


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _face_down(pid: int, card_name: String) -> CardInstance:
	var inst := give_hand(pid, card_name)
	g.put_from_hand_face_down(inst, pid)
	assert_true(inst.face_down)
	return inst


# ---------------------------------------------------------- F1 face-down --

func test_karakas_cannot_bounce_a_face_down_legend() -> void:
	var masked := _face_down(1, "Barktooth Warbeard")
	var kar := put_battlefield(0, "Karakas")
	assert_eq(masked.cur_supertypes, 0)
	assert_ne(g.activate_ability(0, kar, 0, [TargetRef.card(masked)]), "",
		"a face-down 2/2 is not legendary")
	var open := put_battlefield(1, "Barktooth Warbeard")
	assert_ok(g.activate_ability(0, kar, 0, [TargetRef.card(open)]))


func test_willow_satyr_cannot_take_a_face_down_legend() -> void:
	var masked := _face_down(1, "Barktooth Warbeard")
	var satyr := put_battlefield(0, "Willow Satyr")
	assert_ne(g.activate_ability(0, satyr, 0, [TargetRef.card(masked)]), "")


func test_arena_of_the_ancients_leaves_a_face_down_legend_alone() -> void:
	var masked := _face_down(1, "Barktooth Warbeard")
	var open := put_battlefield(1, "Sir Shandlar of Eberyn")
	var arena := give_hand(0, "Arena of the Ancients")
	add_mana(0, Mtg.ManaColor.C, 3)
	assert_ok(g.cast_spell(0, arena, []))
	resolve_stack()
	resolve_stack()
	assert_false(masked.tapped, "not legendary: not tapped")
	assert_true(masked.face_down, "so not turned face up either")
	assert_true(open.tapped, "a face-up legend is tapped")
	assert_false(masked.cur_skips_untap)
	assert_true(open.cur_skips_untap)


func test_rohgahh_does_not_pump_a_face_down_kobolds() -> void:
	put_battlefield(0, "Rohgahh of Kher Keep")
	var masked := _face_down(0, "Kobolds of Kher Keep")
	var open := put_battlefield(0, "Kobolds of Kher Keep")
	g.recalculate()
	assert_eq([masked.cur_power, masked.cur_toughness], [2, 2], "no name, no +2/+2")
	assert_eq([open.cur_power, open.cur_toughness], [2, 3], "0/1 named Kobolds: +2/+2")


# ---------------------------------------------------------- F2/F3 Rasputin --

func test_rasputin_returned_by_tawnos_coffin_keeps_at_most_seven() -> void:
	var rasp := put_battlefield(0, "Rasputin Dreamweaver")
	assert_eq(int(rasp.counters.get("dream", 0)), 7)
	g.remove_counters(rasp, "dream", 2)
	var coffin := put_battlefield(0, "Tawnos's Coffin")
	add_mana(0, Mtg.ManaColor.C, 3)
	assert_ok(g.activate_ability(0, coffin, 0, [TargetRef.card(rasp)]))
	resolve_stack()
	assert_eq(rasp.zone, Mtg.Zone.EXILE)
	g.untap_permanent(coffin)
	resolve_stack()
	assert_eq(rasp.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(int(rasp.counters.get("dream", 0)), 7, "seven, not 7 + the 5 noted")
	assert_true(rasp.tapped, "returned tapped")
	# He came back tapped, so he did not start P0's next turn untapped.
	g.remove_counters(rasp, "dream", 1)
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_eq(int(rasp.counters.get("dream", 0)), 6, "entered tapped: no counter")


func test_add_counters_honours_the_cap() -> void:
	var rasp := put_battlefield(0, "Rasputin Dreamweaver")
	g.add_counters(rasp, "dream", 3)
	assert_eq(int(rasp.counters.get("dream", 0)), 7)
	g.remove_counters(rasp, "dream", 4)
	g.add_counters(rasp, "dream", 9)
	assert_eq(int(rasp.counters.get("dream", 0)), 7)
	g.add_counters(rasp, "+1/+1", 2)
	assert_eq(int(rasp.counters.get("+1/+1", 0)), 2, "only dream counters are capped")


func test_rasputin_that_entered_tapped_gets_no_counter() -> void:
	put_battlefield(1, "Kismet")
	var rasp := give_hand(0, "Rasputin Dreamweaver")
	add_mana(0, Mtg.ManaColor.W, 1)
	add_mana(0, Mtg.ManaColor.U, 1)
	add_mana(0, Mtg.ManaColor.C, 4)
	assert_ok(g.cast_spell(0, rasp, []))
	resolve_stack()
	assert_true(rasp.tapped, "Kismet")
	g.remove_counters(rasp, "dream", 1)
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(int(rasp.counters.get("dream", 0)), 6, "he started this turn tapped")
	# He did start the turn after that untapped.
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(int(rasp.counters.get("dream", 0)), 7)


# ------------------------------------------------ F5 stolen, then gone --

func _steal_and_kill(card_name: String) -> CardInstance:
	var c := put_battlefield(1, card_name)
	resolve_stack()
	g.change_control(c, 0)
	assert_eq(c.controller_id, 0)
	g.destroy(c)
	resolve_stack()
	assert_eq(c.zone, Mtg.Zone.GRAVEYARD)
	return c


func test_stolen_tarpan_feeds_the_player_who_controlled_it() -> void:
	var l0 := g.players[0].life
	var l1 := g.players[1].life
	_steal_and_kill("Tarpan")
	assert_eq(g.players[0].life, l0 + 1)
	assert_eq(g.players[1].life, l1)


func test_stolen_war_beast_costs_the_player_who_controlled_it() -> void:
	var land0 := put_battlefield(0, "Forest")
	var land1 := put_battlefield(1, "Forest")
	var l0 := g.players[0].life
	var l1 := g.players[1].life
	_steal_and_kill("Phyrexian War Beast")
	assert_eq(g.players[0].life, l0 - 1)
	assert_eq(g.players[1].life, l1)
	assert_eq(land0.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(land1.zone, Mtg.Zone.BATTLEFIELD)


func test_stolen_noxious_toad_makes_the_other_seat_discard() -> void:
	give_hand(0, "Grizzly Bears")
	give_hand(1, "Grizzly Bears")
	_steal_and_kill("Noxious Toad")
	assert_eq(g.players[1].hand.size(), 0, "the controller's opponent discards")
	assert_eq(g.players[0].hand.size(), 1)


func test_stolen_bookworms_ask_and_aim_for_the_player_who_controlled_them() -> void:
	var seat := Yes.new()
	g.set_agent(0, seat)
	var other := Yes.new()
	g.set_agent(1, other)
	give_hand(0, "Grizzly Bears")
	give_hand(1, "Grizzly Bears")
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Swamp")
	g.players[0].mana_pool.add(Mtg.ManaColor.B, 2)
	var worms := put_battlefield(1, "Insidious Bookworms")
	g.change_control(worms, 0)
	g.destroy(worms)
	var item: StackItem = g.stack.back()
	assert_eq(item.controller, 0)
	assert_eq(item.targets[0].player_id, 1, "aimed at the other seat")
	resolve_stack()
	assert_eq(seat.asked.size(), 1, "P0 was asked to pay")
	assert_eq(other.asked.size(), 0)
	assert_eq(g.players[1].hand.size(), 0)
	assert_eq(g.players[0].hand.size(), 1)


func test_stolen_lich_costs_its_controller_the_game() -> void:
	var lich := put_battlefield(1, "Lich")
	g.players[1].life = 20   # setup: its price paid, the owner healthy again
	g.change_control(lich, 0)
	g.destroy(lich)
	resolve_stack()
	assert_true(g.game_over)
	assert_true(g.players[0].has_lost, "the Lich's controller as it left loses")
	assert_false(g.players[1].has_lost)


func test_stolen_tablet_of_epityr_leaving_with_another_artifact_pays_its_controller() -> void:
	var seat := Yes.new()
	g.set_agent(0, seat)
	g.set_agent(1, Yes.new())
	var tablet := put_battlefield(1, "Tablet of Epityr")
	g.change_control(tablet, 0)
	var ornithopter := put_battlefield(0, "Ornithopter")
	var l0 := g.players[0].life
	var l1 := g.players[1].life
	g.players[0].mana_pool.add(Mtg.ManaColor.C, 2)
	g.players[1].mana_pool.add(Mtg.ManaColor.C, 2)
	g.depart_together([tablet, ornithopter], func(c: CardInstance) -> void: g.destroy(c))
	resolve_stack()
	assert_eq(ornithopter.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[0].life, l0 + 2, "two artifacts P0 controlled: two lives")
	assert_eq(g.players[1].life, l1)


# ---------------------------------------------------- F6 Veteran Bodyguard --

## A 1/1 attacker with "{0}: this creature deals 1 damage to target player".
func _pinger() -> CardData:
	var ping := DamageEffect.new(1).target_player()
	return CardData.new("Test Pinger", "{1}", Mtg.CardType.CREATURE).pt(1, 1) \
		.activated(ActivatedAbility.new("", false, [ping], "{0}: 1 damage to target player."))


func _attack_unblocked(attacker: CardInstance) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {}))
	if g.priority_player != 0: assert_ok(g.pass_priority(g.priority_player))


func test_veteran_bodyguard_takes_an_unblocked_creatures_ability_damage() -> void:
	var guard := put_battlefield(1, "Veteran Bodyguard")
	var pinger := put_synthetic(0, _pinger())
	_attack_unblocked(pinger)
	var life := g.players[1].life
	assert_ok(g.activate_ability(0, pinger, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, life, "all damage, not only combat damage")
	assert_eq(guard.damage, 1)


func test_veteran_bodyguard_does_not_take_damage_before_blockers() -> void:
	var guard := put_battlefield(1, "Veteran Bodyguard")
	var pinger := put_synthetic(0, _pinger())
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [pinger.id]))
	if g.priority_player != 0: assert_ok(g.pass_priority(g.priority_player))
	var life := g.players[1].life
	assert_ok(g.activate_ability(0, pinger, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, life - 1, "no creature is unblocked yet (CR 509.1h)")
	assert_eq(guard.damage, 0)


func test_kjeldoran_royal_guard_stays_combat_only() -> void:
	var royal := put_battlefield(1, "Kjeldoran Royal Guard")
	var pinger := put_synthetic(0, _pinger())
	g.priority_player = 1
	assert_ok(g.activate_ability(1, royal, 0, []))
	resolve_stack()
	assert_eq(g.players[1].combat_damage_redirect, royal.id)
	assert_false(g.players[1].unblocked_redirect_all_damage)
	_attack_unblocked(pinger)
	var life := g.players[1].life
	assert_ok(g.activate_ability(0, pinger, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, life - 1, "all COMBAT damage only")
	assert_eq(royal.damage, 0)


# ------------------------------------------ ai-2 Demonic Consultation --

func test_consultation_hint_prefers_a_safe_name_to_a_dear_one_of() -> void:
	var names: Array[String] = ["Swamp", "Hypnotic Specter", "Juzám Djinn"]
	var left := {"Swamp": 30, "Hypnotic Specter": 4, "Juzám Djinn": 1}
	assert_eq(names[MORE._consult_hint(names, left, 46)], "Hypnotic Specter",
		"a 4-of nonland, never the 1-of that may sit at the bottom")
	var only_one: Array[String] = ["Swamp", "Juzám Djinn"]
	assert_eq(only_one[MORE._consult_hint(only_one, {"Swamp": 45, "Juzám Djinn": 1}, 46)], "Swamp",
		"no safe spell: a Swamp rather than the library")
	assert_gt(MORE._consult_risk(46, 1, MORE._consult_keep(46)), MORE.CONSULT_RISK)
	assert_lt(MORE._consult_risk(46, 2, MORE._consult_keep(46)), MORE.CONSULT_RISK)
	assert_lt(MORE._consult_risk(13, 4, MORE._consult_keep(13)), MORE.CONSULT_RISK,
		"the w2-9 shape: four copies in thirteen cards are still a fair gamble")


func test_the_computer_does_not_consult_itself_out_of_its_library() -> void:
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	var deck: Array[String] = []
	var lib: Array = []         # top first
	for n in 36: lib.append("Swamp")
	for at in [8, 18, 28]: lib.insert(at, "Hypnotic Specter")
	lib.append("Juzám Djinn")   # the dearest card, a 1-of, at the bottom
	lib.reverse()               # the back of the array is the top
	g.players[0].library.clear()
	for card_name in lib:
		var inst := _make_instance(0, card_name)
		inst.zone = Mtg.Zone.LIBRARY
		g.players[0].library.append(inst)
		deck.append(card_name)
	deck.append("Demonic Consultation")
	g.players[0].deck_names = deck
	var dc := give_hand(0, "Demonic Consultation")
	add_mana(0, Mtg.ManaColor.B)
	assert_ok(g.cast_spell(0, dc, []))
	resolve_stack()
	var named := ""
	for line in g.log_lines:
		if String(line).begins_with("Demonic Consultation names "):
			named = String(line).trim_prefix("Demonic Consultation names ")
	assert_ne(named, "Juzám Djinn", "the 1-of would have exiled the whole library")
	assert_gt(g.players[0].library.size(), 5, "the library is still the clock")

extends GameTest
## EVERY ILLEGAL AURA GOES AT ONCE (CR 704.3, 704.5m; campaign 2026-12-10,
## freplace R4 — the 2026-10-21 hunt's "Two 'other Auras' bans on one host
## shed one Aura per state-based check; both should go at once").
##
## Two Auras that each say "can't be enchanted by other Auras" (Anti-Magic
## Aura, Consecrate Land) on one host bar each other: at the state-based
## check BOTH are illegal, and CR 704.3 performs every applicable
## state-based action simultaneously. The check used to shed one, recompute
## — the survivor's only ban was now its own — and keep the other. Reachable
## by attaching an Aura from anywhere (the second can't be cast at the
## host). One illegal Aura alone still goes as before.


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func test_two_anti_magic_auras_on_one_creature_both_go() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var first := give_hand(0, "Anti-Magic Aura")
	var second := give_hand(1, "Anti-Magic Aura")
	g.attach_aura_from_anywhere(first, bear, 0)
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD, "control: alone, it is legal")
	g.attach_aura_from_anywhere(second, bear, 1)
	assert_eq(first.zone, Mtg.Zone.GRAVEYARD, "barred by the other")
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD, "and the other by it — at the same check")
	assert_true(bear.attachments.is_empty())
	assert_false(bear.cur_cant_be_spell_target, "nothing shields the Bears any more")


func test_consecrate_land_and_anti_magic_aura_on_an_animated_land() -> void:
	var factory := put_battlefield(0, "Mishra's Factory")
	add_mana(0, Mtg.ManaColor.C)
	assert_ok(g.activate_ability(0, factory, 0, []))
	resolve_stack()
	assert_true(factory.is_creature(), "control: a land creature until end of turn")
	var consecrate := give_hand(0, "Consecrate Land")
	var anti := give_hand(1, "Anti-Magic Aura")
	g.attach_aura_from_anywhere(consecrate, factory, 0)
	g.attach_aura_from_anywhere(anti, factory, 1)
	assert_eq(consecrate.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(anti.zone, Mtg.Zone.GRAVEYARD)


func test_one_illegal_aura_still_goes_alone() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var weakness := give_hand(1, "Weakness")
	var anti := give_hand(0, "Anti-Magic Aura")
	g.attach_aura_from_anywhere(weakness, bear, 1)
	g.attach_aura_from_anywhere(anti, bear, 0)
	assert_eq(weakness.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(anti.zone, Mtg.Zone.BATTLEFIELD, "the ban's own Aura stays")


func test_the_shared_shed_round_trips_under_the_journal() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var first := give_hand(0, "Anti-Magic Aura")
	var second := give_hand(1, "Anti-Magic Aura")
	g.attach_aura_from_anywhere(first, bear, 0)
	var mark := g.make_mark()
	g.attach_aura_from_anywhere(second, bear, 1)
	assert_eq(first.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.HAND)
	assert_eq(bear.attachments, [first.id])
	assert_true(g._departure_batch.is_empty())

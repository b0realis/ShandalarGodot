extends GameTest
## "LOSES ALL ABILITIES" (Humble, Humility), one kind of ability a test —
## the owner's play note of 2026-11-27: "Humble didn't remove Cockatrice's
## ability. Though it did transform her to 0/1 and Cockatrice died. Thus my
## attacking creature died as well."
##
## THE RULE. Cockatrice's "whenever this creature blocks or becomes blocked
## by a non-Wall creature, destroy that creature at end of combat" triggers
## as blockers are declared. A Cockatrice humbled BEFORE that has no such
## ability and nothing is destroyed. Humbled AFTER it has blocked — in
## answer to the trigger, or once it has resolved — the ability has already
## triggered: it exists apart from its source (CR 113.7a), and the
## destruction it sets up for the end of combat is a delayed effect that
## happens whatever becomes of the Cockatrice (CR 603.7).


## Keeps the prompts it is put; answers the default.
class Listener extends DecisionAgent:
	var asked: Array[String] = []
	func answer_yes_no(game: MtgGame, pid: int, prompt: String, hint: bool) -> bool:
		asked.append(prompt)
		return super.answer_yes_no(game, pid, prompt, hint)
	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		asked.append(prompt)
		return super.answer_option(game, pid, prompt, options, hint)


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _humble(pid: int, target: CardInstance) -> void:
	var humble := give_hand(pid, "Humble")
	add_mana(pid, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(pid, humble, [TargetRef.card(target)]))


func _gaze_on_stack() -> bool:
	for item in g.stack:
		if item.kind == Mtg.StackKind.TRIGGER and item.card != null \
				and item.card.data.card_name == "Cockatrice":
			return true
	return false


# ------------------------------------------------- the owner's Cockatrice --

func test_a_cockatrice_humbled_before_blocks_destroys_nothing() -> void:
	var cockatrice := put_battlefield(1, "Cockatrice")
	var mammoth := put_battlefield(0, "War Mammoth")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [mammoth.id]))
	_humble(0, cockatrice)
	resolve_stack()
	assert_eq([cockatrice.cur_power, cockatrice.cur_toughness], [0, 1])
	assert_true(cockatrice.cur_abilities_silenced)
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {cockatrice.id: mammoth.id}))
	assert_false(_gaze_on_stack(), "a humbled Cockatrice has no ability to trigger")
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(cockatrice.zone, Mtg.Zone.GRAVEYARD, "a 0/1 in front of a 3/3")
	assert_eq(mammoth.zone, Mtg.Zone.BATTLEFIELD, "and the attacker lives")


func test_a_cockatrice_humbled_in_answer_to_its_trigger_still_destroys() -> void:
	var cockatrice := put_battlefield(1, "Cockatrice")
	var mammoth := put_battlefield(0, "War Mammoth")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [mammoth.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {cockatrice.id: mammoth.id}))
	assert_true(_gaze_on_stack(), "it blocked with its ability: the trigger is on the stack")
	_humble(0, cockatrice)
	resolve_stack()
	assert_true(cockatrice.cur_abilities_silenced)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(cockatrice.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(mammoth.zone, Mtg.Zone.GRAVEYARD,
		"the ability had triggered: it no longer needs its source (CR 113.7a, 603.7)")


func test_a_cockatrice_humbled_after_its_trigger_resolved_still_destroys() -> void:
	var cockatrice := put_battlefield(1, "Cockatrice")
	var mammoth := put_battlefield(0, "War Mammoth")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [mammoth.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {cockatrice.id: mammoth.id}))
	resolve_stack()
	assert_eq(g.current_step(), Mtg.Step.DECLARE_BLOCKERS)
	_humble(0, cockatrice)
	resolve_stack()
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(mammoth.zone, Mtg.Zone.GRAVEYARD)


func test_a_humbled_attacking_cockatrice_spares_its_blocker() -> void:
	var cockatrice := put_battlefield(0, "Cockatrice")
	var mammoth := put_battlefield(1, "War Mammoth")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [cockatrice.id]))
	assert_ok(g.pass_priority(0))
	_humble(1, cockatrice)
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {mammoth.id: cockatrice.id}))
	assert_false(_gaze_on_stack())
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(mammoth.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(cockatrice.zone, Mtg.Zone.GRAVEYARD)


func test_a_humbled_thicket_basilisk_destroys_nothing() -> void:
	var basilisk := put_battlefield(1, "Thicket Basilisk")
	var mammoth := put_battlefield(0, "War Mammoth")
	advance_to_step(Mtg.Step.MAIN1)
	_humble(0, basilisk)
	resolve_stack()
	run_combat([mammoth.id], {basilisk.id: mammoth.id})
	assert_eq(mammoth.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(basilisk.zone, Mtg.Zone.GRAVEYARD)


# ------------------------------------------------- every kind of ability --

func test_a_humbled_lord_gives_nothing() -> void:
	var lord := put_battlefield(1, "Lord of Atlantis")
	var merfolk := put_battlefield(1, "Merfolk of the Pearl Trident")
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq([merfolk.cur_power, merfolk.cur_toughness], [2, 2])
	_humble(0, lord)
	resolve_stack()
	assert_eq([merfolk.cur_power, merfolk.cur_toughness], [1, 1], "its static ability is gone")
	assert_true(merfolk.cur_landwalk.is_empty(), "and the islandwalk it gave")


func test_a_humbled_landwalker_can_be_blocked() -> void:
	var wraith := put_battlefield(0, "Bog Wraith")
	put_battlefield(1, "Swamp")
	var bears := put_battlefield(1, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [wraith.id]))
	assert_ne(CombatState.block_illegality(g, bears, wraith, 1), "", "swampwalk")
	assert_ok(g.pass_priority(0))
	_humble(1, wraith)
	resolve_stack()
	assert_eq(CombatState.block_illegality(g, bears, wraith, 1), "")


func test_a_humbled_knight_has_no_protection_or_first_strike() -> void:
	var knight := put_battlefield(1, "White Knight")
	advance_to_step(Mtg.Step.MAIN1)
	var terror := give_hand(0, "Terror")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_refused(g.cast_spell(0, terror, [TargetRef.card(knight)]))
	_humble(0, knight)
	resolve_stack()
	assert_eq(knight.cur_protection, 0)
	assert_false(knight.has_keyword(Mtg.Keyword.FIRST_STRIKE))
	assert_ok(g.cast_spell(0, terror, [TargetRef.card(knight)]))
	resolve_stack()
	assert_eq(knight.zone, Mtg.Zone.GRAVEYARD)


func test_a_humbled_sorcerer_cannot_ping_nor_a_humbled_elf_make_mana() -> void:
	var sorcerer := put_battlefield(1, "Prodigal Sorcerer")
	var elves := put_battlefield(1, "Llanowar Elves")
	advance_to_step(Mtg.Step.MAIN1)
	_humble(0, sorcerer)
	resolve_stack()
	_humble(0, elves)
	resolve_stack()
	assert_ok(g.pass_priority(0))
	assert_refused(g.activate_ability(1, sorcerer, 0, [TargetRef.player(0)]))
	assert_refused(g.tap_for_mana(1, elves, 0))
	assert_eq(g.players[1].mana_pool.total(), 0)


func test_a_humbled_creature_dies_without_its_dies_trigger() -> void:
	var egg := put_battlefield(1, "Rukh Egg")
	advance_to_step(Mtg.Step.MAIN1)
	_humble(0, egg)
	resolve_stack()
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.cast_spell(0, bolt, [TargetRef.card(egg)]))
	resolve_stack()
	assert_eq(egg.zone, Mtg.Zone.GRAVEYARD)
	advance_to_step(Mtg.Step.END)
	resolve_stack()
	advance_to_next_turn()
	for inst in g.players[1].battlefield:
		assert_ne(inst.data.card_name, "Rukh", "no bird: it died with no ability (CR 603.10a)")


func test_humility_takes_the_upkeep_trigger_and_the_untap_choice() -> void:
	var listener := Listener.new()
	g.set_agent(1, listener)
	put_battlefield(0, "Humility")
	put_battlefield(1, "Juzám Djinn")
	var old_man := put_battlefield(1, "Old Man of the Sea")
	old_man.tapped = true
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	assert_eq(g.players[1].life, 20, "no upkeep damage from a Djinn with no abilities")
	assert_false(old_man.tapped, "it untapped, unasked")
	for prompt in listener.asked:
		assert_false(prompt.contains("Old Man"), prompt)


func test_a_humbled_enchantment_creature_replaces_no_draw() -> void:
	var listener := Listener.new()
	g.set_agent(0, listener)
	put_battlefield(0, "Opalescence")
	var abundance := put_battlefield(0, "Abundance")
	advance_to_step(Mtg.Step.MAIN1)
	assert_true(abundance.is_creature())
	g.draw_cards(0, 1)
	assert_eq(listener.asked.size(), 1, "Abundance offers its replacement")
	_humble(0, abundance)
	resolve_stack()
	assert_true(abundance.cur_abilities_silenced)
	g.draw_cards(0, 1)
	assert_eq(listener.asked.size(), 1, "with no abilities it replaces nothing (CR 614.1)")


## Glyph of Delusion's two abilities are GRANTED as it resolves: a
## "loses all abilities" after it takes them (CR 613.7), one before it
## does not. Seat 0's Bears attack into seat 1's Wall; seat 1 glyphs them.
func _glyphed_bears(humility_first: bool) -> CardInstance:
	var bears := put_battlefield(0, "Grizzly Bears")
	var wall := put_battlefield(1, "Wall of Stone")
	if humility_first:
		put_battlefield(1, "Humility")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {wall.id: bears.id}))
	resolve_stack()
	assert_ok(g.pass_priority(0))
	var glyph := give_hand(1, "Glyph of Delusion")
	add_mana(1, Mtg.ManaColor.U, 1)
	assert_ok(g.cast_spell(1, glyph, [TargetRef.card(bears), TargetRef.card(wall)]))
	resolve_stack()
	assert_gt(int(bears.counters.get("glyph", 0)), 0)
	if humility_first:
		# Under Humility the Wall is a 1/1 too: a Giant Growth keeps the
		# Bears alive through the damage (it applies over the 1/1).
		var growth := give_hand(0, "Giant Growth")
		add_mana(0, Mtg.ManaColor.G, 1)
		assert_ok(g.cast_spell(0, growth, [TargetRef.card(bears)]))
		resolve_stack()
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	if not humility_first:
		put_battlefield(1, "Humility")
	return bears


func test_humility_after_a_glyph_lets_the_creature_untap() -> void:
	var bears := _glyphed_bears(false)
	var glyphs := int(bears.counters.get("glyph", 0))
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_false(bears.tapped, "the granted lock went with its abilities")
	assert_eq(int(bears.counters.get("glyph", 0)), glyphs, "and so did the upkeep tick")


func test_a_glyph_after_humility_still_holds_the_creature() -> void:
	var bears := _glyphed_bears(true)
	var glyphs := int(bears.counters.get("glyph", 0))
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_true(bears.tapped, "granted after the removal: it works (CR 613.7)")
	assert_eq(int(bears.counters.get("glyph", 0)), glyphs - 1)
